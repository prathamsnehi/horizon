import { memoryFirestore } from "../helpers/memoryFirestore";

let mockDb = memoryFirestore();

jest.mock("../../integrations/firestore", () => ({
  getDb: () => mockDb,
}));

import {
  classifyWeatherBucket,
  getWeather,
  openMeteoProvider,
  parseOpenMeteoResponse,
  quantizeCoord,
  resetWeatherCacheForTesting,
  weatherCellKey,
  WeatherProvider,
} from "../../integrations/weather";

describe("weather integration", () => {
  beforeEach(() => {
    mockDb = memoryFirestore();
    resetWeatherCacheForTesting();
    jest.restoreAllMocks();
  });

  it("quantizes coordinates to 0.1 degree cells and normalizes -0.0", () => {
    expect(quantizeCoord(-0.02)).toBe(0);
    expect(Object.is(quantizeCoord(-0.02), -0)).toBe(false);
    expect(weatherCellKey(41.885, -87.647)).toBe("41.9_-87.6");
  });

  it("classifies WMO weather codes and high wind_speed_10m accurately", () => {
    expect(classifyWeatherBucket(27, 0, 8)).toBe("clear_warm");
    expect(classifyWeatherBucket(18, 1, 10)).toBe("clear_mild");
    expect(classifyWeatherBucket(5, 0, 12)).toBe("clear_cold");
    expect(classifyWeatherBucket(16, 3, 15)).toBe("cloudy");
    expect(classifyWeatherBucket(14, 61, 18)).toBe("rain");
    expect(classifyWeatherBucket(-2, 73, 12)).toBe("snow");
    expect(classifyWeatherBucket(22, 95, 25)).toBe("storm");
    expect(classifyWeatherBucket(10, 45, 5)).toBe("fog");
    // Clear sky with 42 km/h wind -> windy override
    expect(classifyWeatherBucket(19, 0, 42)).toBe("windy");
    // Storm still takes precedence over wind
    expect(classifyWeatherBucket(19, 95, 60)).toBe("storm");
  });

  it("parses valid Open-Meteo payloads and rejects malformed ones", () => {
    const parsed = parseOpenMeteoResponse({
      current: {
        temperature_2m: 21.4,
        weather_code: 1,
        is_day: 1,
        wind_speed_10m: 11.2,
      },
    });
    expect(parsed).toMatchObject({
      temperatureC: 21.4,
      weatherCode: 1,
      isDay: true,
      windSpeedKmh: 11.2,
      bucket: "clear_mild",
    });
    expect(parsed?.summary).not.toMatch(/°[CF]|km\/h/i);
    expect(parseOpenMeteoResponse({ current: { temperature_2m: "hot" } })).toBeNull();
    expect(parseOpenMeteoResponse(null)).toBeNull();
  });

  it("uses L1 (5-min) then L2 Firestore (30-min) cache before fetching upstream", async () => {
    const provider: WeatherProvider = {
      fetchCurrent: jest.fn(async () => ({
        temperatureC: 20,
        weatherCode: 0,
        isDay: true,
        windSpeedKmh: 8,
        bucket: "clear_mild" as const,
        summary: "Clear & mild, daytime",
      })),
    };

    const t0 = 1_700_000_000_000;
    const first = await getWeather(41.88, -87.63, provider, t0);
    expect(first?.bucket).toBe("clear_mild");
    expect(provider.fetchCurrent).toHaveBeenCalledTimes(1);

    // Within 5 min: L1 hit (zero upstream calls)
    const second = await getWeather(41.89, -87.64, provider, t0 + 4 * 60_000);
    expect(second?.bucket).toBe("clear_mild");
    expect(provider.fetchCurrent).toHaveBeenCalledTimes(1);

    // Clear L1 only -> 15 min later should hit L2 Firestore cache
    resetWeatherCacheForTesting();
    const third = await getWeather(41.88, -87.63, provider, t0 + 15 * 60_000);
    expect(third?.bucket).toBe("clear_mild");
    expect(provider.fetchCurrent).toHaveBeenCalledTimes(1);

    // After 31 min -> L2 expired, refreshes upstream
    resetWeatherCacheForTesting();
    await getWeather(41.88, -87.63, provider, t0 + 31 * 60_000);
    expect(provider.fetchCurrent).toHaveBeenCalledTimes(2);
  });

  it("returns null gracefully when Open-Meteo times out or fails", async () => {
    const timeoutErr = Object.assign(new Error("aborted"), { name: "TimeoutError" });
    const fetchSpy = jest.spyOn(global, "fetch").mockRejectedValue(timeoutErr);

    const res = await openMeteoProvider.fetchCurrent(41.88, -87.63);
    expect(res).toBeNull();
    expect(fetchSpy).toHaveBeenCalledTimes(1);
    expect(String(fetchSpy.mock.calls[0]?.[0])).toContain("wind_speed_10m");
  });

  it("returns null gracefully on non-200 HTTP response", async () => {
    jest.spyOn(global, "fetch").mockResolvedValue({
      ok: false,
      status: 503,
      json: async () => ({}),
    } as Response);

    const res = await openMeteoProvider.fetchCurrent(41.88, -87.63);
    expect(res).toBeNull();
  });
});
