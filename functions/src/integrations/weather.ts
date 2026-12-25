import { Timestamp } from "firebase-admin/firestore";
import { getDb } from "./firestore";
import { withinTimeout } from "../utils/timeout";

export type WeatherBucket =
  | "clear_warm"
  | "clear_mild"
  | "clear_cold"
  | "cloudy"
  | "rain"
  | "snow"
  | "storm"
  | "windy"
  | "fog";

export interface WeatherSnapshot {
  temperatureC: number;
  weatherCode: number;
  isDay: boolean;
  windSpeedKmh: number;
  bucket: WeatherBucket;
  summary: string;
}

/**
 * Swappable weather interface — starts on Open-Meteo for dev and can swap to
 * Apple WeatherKit without touching callers.
 */
export interface WeatherProvider {
  fetchCurrent(
    latitude: number,
    longitude: number,
  ): Promise<WeatherSnapshot | null>;
}

const WEATHER_CACHE_COLLECTION = "weather_cache";
const L1_TTL_MS = 5 * 60 * 1000;
const L2_TTL_MS = 30 * 60 * 1000;
const L1_MAX_ENTRIES = 500;
const FETCH_TIMEOUT_MS = 1500;
const FIRESTORE_CACHE_TIMEOUT_MS = 800;

interface CacheEntry {
  snapshot: WeatherSnapshot;
  fetchedAtMs: number;
}

const l1Cache = new Map<string, CacheEntry>();

/** Quantize to a ~11 km 0.1° grid cell; normalizes -0.0 to 0.0. */
export function quantizeCoord(value: number): number {
  const rounded = Math.round(value * 10) / 10;
  return Object.is(rounded, -0) ? 0 : rounded;
}

export function weatherCellKey(latitude: number, longitude: number): string {
  const lat = quantizeCoord(latitude).toFixed(1);
  const lng = quantizeCoord(longitude).toFixed(1);
  return `${lat}_${lng}`;
}

/** Classify WMO weather code + temperature + 10m wind speed into an outing bucket. */
export function classifyWeatherBucket(
  temperatureC: number,
  weatherCode: number,
  windSpeedKmh: number,
): WeatherBucket {
  if (weatherCode === 95 || weatherCode === 96 || weatherCode === 99) {
    return "storm";
  }
  if (
    (weatherCode >= 71 && weatherCode <= 77) ||
    weatherCode === 85 ||
    weatherCode === 86
  ) {
    return "snow";
  }
  if (
    (weatherCode >= 51 && weatherCode <= 67) ||
    (weatherCode >= 80 && weatherCode <= 82)
  ) {
    return "rain";
  }
  if (weatherCode === 45 || weatherCode === 48) {
    return "fog";
  }
  if (windSpeedKmh >= 35) {
    return "windy";
  }
  if (weatherCode === 2 || weatherCode === 3) {
    return "cloudy";
  }
  if (weatherCode === 0 || weatherCode === 1) {
    if (temperatureC >= 24) return "clear_warm";
    if (temperatureC >= 12) return "clear_mild";
    return "clear_cold";
  }
  return "cloudy";
}

function buildSummary(
  temperatureC: number,
  bucket: WeatherBucket,
  isDay: boolean,
  windSpeedKmh: number,
): string {
  const tempFeel =
    temperatureC < 2
      ? "freezing"
      : temperatureC < 11
        ? "chilly"
        : temperatureC < 17
          ? "cool"
          : temperatureC < 24
            ? "mild"
            : temperatureC < 30
              ? "warm"
              : "hot";
  const label: Record<WeatherBucket, string> = {
    clear_warm: "Clear & warm",
    clear_mild: "Clear & mild",
    clear_cold: "Clear & chilly",
    cloudy: `Cloudy, ${tempFeel}`,
    rain: `Rainy, ${tempFeel}`,
    snow: `Snowy, ${tempFeel}`,
    storm: `Stormy, ${tempFeel}`,
    windy: `Very windy, ${tempFeel}`,
    fog: `Foggy, ${tempFeel}`,
  };
  const windNote = windSpeedKmh >= 35 ? ", gusty winds" : "";
  const daylight = isDay ? "daytime" : "after dark";
  return `${label[bucket]}${windNote}, ${daylight}`;
}

interface OpenMeteoCurrentPayload {
  current?: {
    temperature_2m?: unknown;
    weather_code?: unknown;
    is_day?: unknown;
    wind_speed_10m?: unknown;
  };
}

/** Parse and validate an Open-Meteo `current` response. */
export function parseOpenMeteoResponse(
  payload: unknown,
): WeatherSnapshot | null {
  const current = (payload as OpenMeteoCurrentPayload | null)?.current;
  if (!current || typeof current !== "object") return null;

  const temperatureC = current.temperature_2m;
  const weatherCode = current.weather_code;
  const isDayRaw = current.is_day;
  const windSpeedKmh = current.wind_speed_10m;

  if (
    typeof temperatureC !== "number" ||
    !Number.isFinite(temperatureC) ||
    typeof weatherCode !== "number" ||
    !Number.isFinite(weatherCode) ||
    typeof windSpeedKmh !== "number" ||
    !Number.isFinite(windSpeedKmh) ||
    (isDayRaw !== 0 && isDayRaw !== 1 && typeof isDayRaw !== "boolean")
  ) {
    return null;
  }

  const isDay = Boolean(isDayRaw);
  const bucket = classifyWeatherBucket(temperatureC, weatherCode, windSpeedKmh);
  return {
    temperatureC,
    weatherCode,
    isDay,
    windSpeedKmh,
    bucket,
    summary: buildSummary(temperatureC, bucket, isDay, windSpeedKmh),
  };
}

export const openMeteoProvider: WeatherProvider = {
  async fetchCurrent(latitude: number, longitude: number): Promise<WeatherSnapshot | null> {
    const qLat = quantizeCoord(latitude);
    const qLng = quantizeCoord(longitude);
    const url =
      `https://api.open-meteo.com/v1/forecast?latitude=${qLat}&longitude=${qLng}` +
      `&current=temperature_2m,weather_code,is_day,wind_speed_10m`;

    try {
      const response = await fetch(url, {
        method: "GET",
        headers: { Accept: "application/json" },
        signal: AbortSignal.timeout(FETCH_TIMEOUT_MS),
      });
      if (!response.ok) return null;
      const body = await response.json();
      return parseOpenMeteoResponse(body);
    } catch {
      return null;
    }
  },
};

function setL1(key: string, entry: CacheEntry): void {
  if (l1Cache.size >= L1_MAX_ENTRIES && !l1Cache.has(key)) {
    const oldestKey = l1Cache.keys().next().value;
    if (oldestKey !== undefined) l1Cache.delete(oldestKey);
  }
  l1Cache.set(key, entry);
}

async function readL2(key: string, nowMs: number): Promise<CacheEntry | null> {
  try {
    const snap = await withinTimeout(
      getDb().collection(WEATHER_CACHE_COLLECTION).doc(key).get(),
      FIRESTORE_CACHE_TIMEOUT_MS,
    );
    if (!snap.exists) return null;
    const data = snap.data() as Partial<CacheEntry> | undefined;
    if (
      !data?.snapshot ||
      typeof data.fetchedAtMs !== "number" ||
      nowMs - data.fetchedAtMs >= L2_TTL_MS
    ) {
      return null;
    }
    return { snapshot: data.snapshot, fetchedAtMs: data.fetchedAtMs };
  } catch {
    return null;
  }
}

async function writeL2(key: string, entry: CacheEntry): Promise<void> {
  try {
    await withinTimeout(
      getDb()
        .collection(WEATHER_CACHE_COLLECTION)
        .doc(key)
        .set({
          snapshot: entry.snapshot,
          fetchedAtMs: entry.fetchedAtMs,
          expireAt: Timestamp.fromMillis(entry.fetchedAtMs + L2_TTL_MS),
        }),
      FIRESTORE_CACHE_TIMEOUT_MS,
    );
  } catch {
    // Best-effort cache write; ignore Firestore blips.
  }
}

/**
 * Fetch current weather for a quantized 0.1° cell using a 2-tier cache
 * (5-min in-memory L1 + 30-min Firestore L2). Always resolves gracefully to
 * `null` on timeout or upstream failure so Live Drops never break.
 */
export async function getWeather(
  latitude: number,
  longitude: number,
  provider: WeatherProvider = openMeteoProvider,
  nowMs: number = Date.now(),
): Promise<WeatherSnapshot | null> {
  if (!Number.isFinite(latitude) || !Number.isFinite(longitude)) return null;

  const key = weatherCellKey(latitude, longitude);

  const l1 = l1Cache.get(key);
  if (l1 && nowMs - l1.fetchedAtMs < L1_TTL_MS) {
    return l1.snapshot;
  }

  const l2 = await readL2(key, nowMs);
  if (l2) {
    setL1(key, l2);
    return l2.snapshot;
  }

  const fresh = await provider.fetchCurrent(latitude, longitude);
  if (!fresh) return null;

  const entry: CacheEntry = { snapshot: fresh, fetchedAtMs: nowMs };
  setL1(key, entry);
  await writeL2(key, entry);
  return fresh;
}

export function resetWeatherCacheForTesting(): void {
  l1Cache.clear();
}
