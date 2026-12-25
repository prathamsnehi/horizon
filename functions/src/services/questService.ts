import {
  AreaQuestsRequest,
  BoldnessTier,
  CandidatePlace,
  GeneratedSidequest,
  LiveDropRequest,
  PlanArchetypesRequest,
  PlanArchetypesResponse,
  PlannedArchetype,
  SidequestsResponse,
  SpotQuestsRequest,
  UnlockScale,
} from "../types";
import { getWeather, WeatherProvider, openMeteoProvider } from "../integrations/weather";
import {
  curatedSidequestsOutputSchema,
  generateStructured,
  liveDropOutputSchema,
  planArchetypesOutputSchema,
  RoutingResult,
} from "../llm";
import { recordSpan, span } from "../observability/tracer";
import {
  buildAreaPrompt,
  buildLiveDropPrompt,
  buildPlanArchetypesPrompt,
  buildSpotPrompt,
} from "../utils/prompts";
import { computeUnlockRadiusMeters } from "./unlockRadius";

const AREA_MAX_SIDEQUESTS = 6;
const SPOT_MAX_SIDEQUESTS = 2;
const LIVE_DROP_MAX_SIDEQUESTS = 2;
const MIN_TTL_HOURS = 3;
const MAX_TTL_HOURS = 24;
const HOUR_MS = 60 * 60 * 1000;

const BANNED_ARCHETYPE_ADJECTIVES = new Set([
  "cozy",
  "quiet",
  "hidden",
  "cool",
  "local",
  "best",
  "secret",
  "authentic",
  "aesthetic",
  "nice",
  "fun",
  "great",
  "unique",
  "charming",
  "vibrant",
  "quaint",
  "amazing",
  "awesome",
  "top",
  "favorite",
]);

/**
 * Clean a Mini-Scout MapKit search archetype:
 * strips punctuation & fluff adjectives, and enforces 1-3 words so Apple
 * MapKit `MKLocalSearch` never chokes on descriptive prose.
 */
export function sanitizeArchetypeQuery(raw: string): string | null {
  const cleaned = raw
    .replace(/["'`.,!?;:()[\]{}]/g, " ")
    .replace(/\s+/g, " ")
    .trim();
  if (!cleaned) return null;

  const words = cleaned.split(" ").filter(Boolean);
  while (words.length > 0 && BANNED_ARCHETYPE_ADJECTIVES.has(words[0]!.toLowerCase())) {
    words.shift();
  }
  if (words.length < 1 || words.length > 3) return null;

  return words.join(" ");
}

function clampBoldnessScore(score: number, tier: BoldnessTier): number {
  const rounded = Number.isFinite(score) ? Math.round(score) : 3;
  if (tier === "chill") return Math.min(2, Math.max(1, rounded));
  if (tier === "spontaneous") return 3;
  return Math.min(5, Math.max(4, rounded));
}

function clampActivityMinutes(minutes: number): number {
  if (!Number.isFinite(minutes)) return 45;
  return Math.min(240, Math.max(15, Math.round(minutes)));
}

export function clampTtlHours(hours: number): number {
  if (!Number.isFinite(hours)) return 8;
  return Math.min(MAX_TTL_HOURS, Math.max(MIN_TTL_HOURS, Math.round(hours)));
}

function cleanCategories(raw: string[], fallbackCategory: string): string[] {
  const seen = new Set<string>();
  const out: string[] = [];
  for (const item of raw) {
    const clean = item.trim().toLowerCase();
    if (!clean || seen.has(clean)) continue;
    seen.add(clean);
    out.push(clean.slice(0, 32));
    if (out.length >= 4) break;
  }
  if (out.length === 0) {
    const fallback = fallbackCategory.trim().toLowerCase().slice(0, 32);
    if (fallback) out.push(fallback);
  }
  return out;
}

function routingTelemetryMeta(
  result: RoutingResult<unknown>,
  extra: Record<string, unknown>,
): Record<string, unknown> {
  return {
    provider: result.providerUsed,
    model: result.modelUsed,
    attempts: result.attempts,
    attemptLog: result.attemptLog,
    fallbackReason: result.fallbackReason,
    ...extra,
  };
}

interface RawSidequestBase {
  pid: string;
  title: string;
  actionDescription: string;
  whyHere: string;
  boldnessTier: BoldnessTier;
  boldnessScore: number;
  unlockScale: UnlockScale;
  estimatedActivityMinutes: number;
  categories: string[];
}

interface AssemblyStats {
  sidequests: GeneratedSidequest[];
  droppedInvalidPidCount: number;
  droppedTotalCount: number;
}

function assembleSidequests<T extends RawSidequestBase>(
  rawItems: T[],
  candidates: CandidatePlace[],
  maxItems: number,
  buildExtra: (
    item: T,
    candidate: CandidatePlace,
  ) => Pick<
    GeneratedSidequest,
    "discoveryKind" | "liveReason" | "ttlHours" | "expiresAtMs"
  >,
): AssemblyStats {
  const candidateByPid = new Map(candidates.map((c) => [c.pid, c]));
  const usedPids = new Set<string>();
  const sidequests: GeneratedSidequest[] = [];
  let droppedInvalidPidCount = 0;
  let droppedTotalCount = 0;

  for (const item of rawItems) {
    if (sidequests.length >= maxItems) break;

    const pid = item.pid.trim();
    const candidate = candidateByPid.get(pid);
    if (!candidate) {
      droppedInvalidPidCount++;
      droppedTotalCount++;
      continue;
    }
    if (usedPids.has(pid)) {
      droppedTotalCount++;
      continue;
    }

    const title = item.title.trim();
    const actionDescription = item.actionDescription.trim();
    const whyHere = item.whyHere.trim();
    if (!title || !actionDescription) {
      droppedTotalCount++;
      continue;
    }

    usedPids.add(pid);
    const extra = buildExtra(item, candidate);

    sidequests.push({
      pid,
      title,
      actionDescription,
      whyHere: whyHere || "Matches your current outing vibe.",
      boldnessTier: item.boldnessTier,
      boldnessScore: clampBoldnessScore(item.boldnessScore, item.boldnessTier),
      unlockScale: item.unlockScale,
      unlockRadiusMeters: computeUnlockRadiusMeters(
        candidate.localDensityRadiusMeters,
        item.unlockScale,
        item.boldnessTier,
      ),
      estimatedActivityMinutes: clampActivityMinutes(
        item.estimatedActivityMinutes,
      ),
      categories: cleanCategories(item.categories, candidate.category),
      ...extra,
    });
  }

  return { sidequests, droppedInvalidPidCount, droppedTotalCount };
}

/** Live Mini-Scout: generate 2-6 fresh 1-3 word MapKit-safe place archetypes. */
export async function planArchetypes(
  req: PlanArchetypesRequest,
): Promise<PlanArchetypesResponse> {
  const targetCount = req.count ?? 4;
  const result = await generateStructured("planArchetypes", {
    schema: planArchetypesOutputSchema,
    prompt: buildPlanArchetypesPrompt(req),
    maxOutputTokens: 320,
  });

  const seen = new Set<string>();
  const archetypes: PlannedArchetype[] = [];
  let droppedCount = 0;

  for (const item of result.object.archetypes) {
    if (archetypes.length >= targetCount) break;
    const query = sanitizeArchetypeQuery(item.query);
    if (!query) {
      droppedCount++;
      continue;
    }
    const key = query.toLowerCase();
    if (seen.has(key)) {
      droppedCount++;
      continue;
    }
    seen.add(key);
    archetypes.push({ query, targetTier: item.targetTier });
  }

  recordSpan("llm.planArchetypes", {
    latencyMs: result.latencyMs,
    meta: routingTelemetryMeta(result, {
      mode: "planArchetypes",
      returnedCount: archetypes.length,
      droppedCount,
    }),
  });

  if (archetypes.length === 0) {
    throw new Error("no_valid_archetypes");
  }

  return { archetypes };
}

/** 6-card Area Taste-Curator (~2 Must-See + ~4 Personal when icons exist). */
export async function curateArea(
  req: AreaQuestsRequest,
): Promise<SidequestsResponse> {
  const result = await generateStructured("area", {
    schema: curatedSidequestsOutputSchema,
    prompt: buildAreaPrompt(req),
    maxOutputTokens: 1600,
  });

  const assembled = assembleSidequests(
    result.object.sidequests,
    req.candidates,
    AREA_MAX_SIDEQUESTS,
    (item, candidate) => ({
      discoveryKind:
        item.discoveryKind === "iconic" && candidate.isIconicCandidate
          ? "iconic"
          : "personal",
    }),
  );

  recordSpan("llm.area", {
    latencyMs: result.latencyMs,
    meta: routingTelemetryMeta(result, {
      mode: "area",
      candidateCount: req.candidates.length,
      returnedCount: assembled.sidequests.length,
      iconicReturnedCount: assembled.sidequests.filter(
        (s) => s.discoveryKind === "iconic",
      ).length,
      droppedInvalidPidCount: assembled.droppedInvalidPidCount,
      droppedTotalCount: assembled.droppedTotalCount,
    }),
  });

  if (assembled.sidequests.length === 0) {
    throw new Error("no_valid_sidequests");
  }

  return { sidequests: assembled.sidequests };
}

/** Tap-in-Fog Spot Curator (1-2 targeted Sidequests right at the tapped spot). */
export async function curateSpot(
  req: SpotQuestsRequest,
): Promise<SidequestsResponse> {
  const result = await generateStructured("spot", {
    schema: curatedSidequestsOutputSchema,
    prompt: buildSpotPrompt(req),
    maxOutputTokens: 800,
  });

  const assembled = assembleSidequests(
    result.object.sidequests,
    req.candidates,
    SPOT_MAX_SIDEQUESTS,
    (item, candidate) => ({
      discoveryKind:
        item.discoveryKind === "iconic" && candidate.isIconicCandidate
          ? "iconic"
          : "personal",
    }),
  );

  recordSpan("llm.spot", {
    latencyMs: result.latencyMs,
    meta: routingTelemetryMeta(result, {
      mode: "spot",
      candidateCount: req.candidates.length,
      returnedCount: assembled.sidequests.length,
      droppedInvalidPidCount: assembled.droppedInvalidPidCount,
      droppedTotalCount: assembled.droppedTotalCount,
    }),
  });

  if (assembled.sidequests.length === 0) {
    throw new Error("no_valid_sidequests");
  }

  return { sidequests: assembled.sidequests };
}

/** Daily Timed Live Drop Curator (1-2 weather/time/mood Sidequests, 3-24h TTL). */
export async function curateLiveDrop(
  req: LiveDropRequest,
  deps: { weatherProvider?: WeatherProvider; nowMs?: number } = {},
): Promise<SidequestsResponse> {
  const nowMs = deps.nowMs ?? Date.now();
  const weather = await span(
    "weather.fetch",
    () =>
      getWeather(
        req.latitude,
        req.longitude,
        deps.weatherProvider ?? openMeteoProvider,
        nowMs,
      ),
    {
      onResult: (snapshot) => ({
        available: Boolean(snapshot),
        weatherBucket: snapshot?.bucket ?? null,
      }),
    },
  );

  const result = await generateStructured("liveDrop", {
    schema: liveDropOutputSchema,
    prompt: buildLiveDropPrompt(req, weather),
    maxOutputTokens: 900,
  });

  const assembled = assembleSidequests(
    result.object.sidequests,
    req.candidates,
    LIVE_DROP_MAX_SIDEQUESTS,
    (item) => {
      const ttlHours = clampTtlHours(item.ttlHours);
      const liveReason =
        item.liveReason.trim() ||
        (weather
          ? `Timed for ${weather.bucket.replace("_", " ")} conditions right now.`
          : "Timed for the local energy right now.");
      return {
        discoveryKind: "liveDrop",
        liveReason,
        ttlHours,
        expiresAtMs: nowMs + ttlHours * HOUR_MS,
      };
    },
  );

  recordSpan("llm.liveDrop", {
    latencyMs: result.latencyMs,
    meta: routingTelemetryMeta(result, {
      mode: "liveDrop",
      candidateCount: req.candidates.length,
      returnedCount: assembled.sidequests.length,
      weatherBucket: weather?.bucket ?? null,
      droppedInvalidPidCount: assembled.droppedInvalidPidCount,
      droppedTotalCount: assembled.droppedTotalCount,
    }),
  });

  if (assembled.sidequests.length === 0) {
    throw new Error("no_valid_sidequests");
  }

  return {
    sidequests: assembled.sidequests,
    ...(weather ? { weatherBucket: weather.bucket } : {}),
  };
}
