const mockGenerateStructured = jest.fn();

jest.mock("../../llm", () => ({
  ...jest.requireActual("../../llm/schemas"),
  generateStructured: (...args: unknown[]) => mockGenerateStructured(...args),
}));

jest.mock("../../integrations/firestore", () => ({
  getDb: () => ({
    collection: () => ({
      doc: () => ({
        get: async () => ({ exists: false }),
        set: async () => undefined,
      }),
    }),
  }),
  saveGenerationSample: jest.fn(async () => undefined),
}));

import {
  clampTtlHours,
  curateArea,
  curateLiveDrop,
  curateSpot,
  planArchetypes,
  sanitizeArchetypeQuery,
} from "../../services/questService";
import { CandidatePlace } from "../../types";
import {
  resetWeatherCacheForTesting,
  WeatherProvider,
} from "../../integrations/weather";

const basePrefs = {
  interests: ["coffee", "music"],
  budget: ["cheap" as const],
  transportation: ["walking" as const],
};

const candidates: CandidatePlace[] = [
  {
    pid: "p0",
    name: "Art Institute",
    category: "museum",
    distanceMeters: 900,
    isExploredArea: false,
    isIconicCandidate: true,
    densityTier: "urbanCore",
    localDensityRadiusMeters: 200,
    domain: "artic.edu",
  },
  {
    pid: "p1",
    name: "Metric Coffee",
    category: "cafe",
    distanceMeters: 350,
    isExploredArea: false,
    isIconicCandidate: false,
    densityTier: "urbanCore",
    localDensityRadiusMeters: 200,
    domain: "metriccoffee.com",
  },
  {
    pid: "p2",
    name: "Green Mill Jazz",
    category: "nightlife",
    distanceMeters: 2400,
    isExploredArea: false,
    isIconicCandidate: false,
    densityTier: "midUrban",
    localDensityRadiusMeters: 300,
    domain: "greenmilljazz.com",
  },
];

function wrapRouting<T>(object: T) {
  return {
    object,
    providerUsed: "tokenrouter",
    modelUsed: "openai/gpt-6-luna",
    attempts: 1,
    latencyMs: 320,
    attemptLog: [{ provider: "tokenrouter", model: "openai/gpt-6-luna", ok: true, latencyMs: 320 }],
  };
}

describe("questService", () => {
  beforeEach(() => {
    mockGenerateStructured.mockReset();
    resetWeatherCacheForTesting();
  });

  it("sanitizes Mini-Scout archetypes by stripping banned adjectives and rejecting >3 words", async () => {
    expect(sanitizeArchetypeQuery("cozy coffee roaster")).toBe("coffee roaster");
    expect(sanitizeArchetypeQuery("hidden quiet bookstore")).toBe("bookstore");
    expect(sanitizeArchetypeQuery("best place to get great sushi downtown")).toBeNull();

    mockGenerateStructured.mockResolvedValueOnce(
      wrapRouting({
        archetypes: [
          { query: "cozy coffee roaster", targetTier: "chill" },
          { query: "Coffee Roaster", targetTier: "chill" }, // dup
          { query: "very long rambling mapkit breaking query", targetTier: "spontaneous" },
          { query: "vinyl records", targetTier: "spontaneous" },
          { query: "jazz club", targetTier: "adventurous" },
        ],
      }),
    );

    const res = await planArchetypes({
      mode: "planArchetypes",
      preferences: basePrefs,
      boldness: { baseline: 2, effective: 3.0 },
      localContext: { localHour: 15, dayOfWeek: 6 },
      count: 4,
    });

    expect(res.archetypes).toEqual([
      { query: "coffee roaster", targetTier: "chill" },
      { query: "vinyl records", targetTier: "spontaneous" },
      { query: "jazz club", targetTier: "adventurous" },
    ]);
  });

  it("tolerates partial success in area mode, drops bad/duplicate pids, prevents fake iconic tags, and computes unlockRadiusMeters", async () => {
    mockGenerateStructured.mockResolvedValueOnce(
      wrapRouting({
        sidequests: [
          {
            pid: "p0",
            title: "Sketch a favorite room at the Art Institute",
            actionDescription: "Pick one wing you have never walked and spend 20 minutes studying three pieces up close.",
            whyHere: "Landmark collection right on your route.",
            boldnessTier: "chill",
            boldnessScore: 4, // should clamp down to 2 for chill
            discoveryKind: "iconic",
            unlockScale: "landmark",
            estimatedActivityMinutes: 90,
            categories: ["Museum", "Art"],
          },
          {
            pid: "p_hallucinated", // invalid pid -> dropped!
            title: "Phantom Cafe",
            actionDescription: "Order coffee.",
            whyHere: "Fake.",
            boldnessTier: "chill",
            boldnessScore: 1,
            discoveryKind: "personal",
            unlockScale: "micro",
            estimatedActivityMinutes: 30,
            categories: ["cafe"],
          },
          {
            pid: "p1",
            title: "Grab a single-origin pour-over at Metric",
            actionDescription: "Order a pour-over at the counter and ask the barista which roast is newest.",
            whyHere: "Local roaster in an unexplored block.",
            boldnessTier: "spontaneous",
            boldnessScore: 5, // clamps to 3 for spontaneous
            discoveryKind: "iconic", // candidate p1 is NOT iconic -> forced to personal!
            unlockScale: "micro",
            estimatedActivityMinutes: 35,
            categories: ["cafe"],
          },
          {
            pid: "p1", // duplicate pid -> dropped!
            title: "Duplicate Metric",
            actionDescription: "Drink coffee again.",
            whyHere: "Duplicate.",
            boldnessTier: "chill",
            boldnessScore: 1,
            discoveryKind: "personal",
            unlockScale: "micro",
            estimatedActivityMinutes: 20,
            categories: ["cafe"],
          },
          {
            pid: "p2",
            title: "Catch a late set at the Green Mill",
            actionDescription: "Claim a booth near the bandstand and stay through a full live jazz set.",
            whyHere: "Electric live-music institution.",
            boldnessTier: "adventurous",
            boldnessScore: 2, // clamps up to 4 for adventurous
            discoveryKind: "personal",
            unlockScale: "landmark",
            estimatedActivityMinutes: 110,
            categories: ["jazz", "nightlife"],
          },
        ],
      }),
    );

    const res = await curateArea({
      mode: "area",
      preferences: basePrefs,
      boldness: { baseline: 2, effective: 3.4 },
      localContext: { localHour: 19, dayOfWeek: 6 },
      candidates,
    });

    expect(res.sidequests).toHaveLength(3);
    expect(res.sidequests[0]).toMatchObject({
      pid: "p0",
      discoveryKind: "iconic",
      boldnessTier: "chill",
      boldnessScore: 2,
      unlockRadiusMeters: 270, // 200 * 1.35 * 1.0
      categories: ["museum", "art"],
    });
    expect(res.sidequests[1]).toMatchObject({
      pid: "p1",
      discoveryKind: "personal", // downgraded from fake iconic
      boldnessTier: "spontaneous",
      boldnessScore: 3,
      unlockRadiusMeters: 150, // 200 * 0.75 * 1.0
    });
    expect(res.sidequests[2]).toMatchObject({
      pid: "p2",
      discoveryKind: "personal",
      boldnessTier: "adventurous",
      boldnessScore: 4,
      unlockRadiusMeters: 490, // 300 * 1.35 * 1.2 = 486 -> 490
    });
  });

  it("curates 1-2 spot sidequests and throws when zero valid survive", async () => {
    mockGenerateStructured.mockResolvedValueOnce(
      wrapRouting({
        sidequests: [
          {
            pid: "p999",
            title: "Bad",
            actionDescription: "Bad",
            whyHere: "Bad",
            boldnessTier: "chill",
            boldnessScore: 1,
            discoveryKind: "personal",
            unlockScale: "micro",
            estimatedActivityMinutes: 30,
            categories: ["cafe"],
          },
        ],
      }),
    );

    await expect(
      curateSpot({
        mode: "spot",
        preferences: basePrefs,
        boldness: { baseline: 2, effective: 2.0 },
        localContext: { localHour: 11, dayOfWeek: 2 },
        candidates: [candidates[1]!],
      }),
    ).rejects.toThrow("no_valid_sidequests");
  });

  it("curates Live Drops with weatherBucket, clamped ttlHours (3..24), and expiresAtMs", async () => {
    expect(clampTtlHours(1)).toBe(3);
    expect(clampTtlHours(48)).toBe(24);
    expect(clampTtlHours(6)).toBe(6);

    const weatherProvider: WeatherProvider = {
      fetchCurrent: async () => ({
        temperatureC: 19,
        weatherCode: 0,
        isDay: true,
        windSpeedKmh: 10,
        bucket: "clear_mild",
        summary: "Clear & mild, 19°C (66°F), daytime",
      }),
    };

    mockGenerateStructured.mockResolvedValueOnce(
      wrapRouting({
        sidequests: [
          {
            pid: "p0",
            title: "Walk the sunlit museum steps",
            actionDescription: "Walk the front terrace and check out two galleries before dusk.",
            whyHere: "Ideal light and calm afternoon energy.",
            boldnessTier: "chill",
            boldnessScore: 2,
            unlockScale: "landmark",
            estimatedActivityMinutes: 60,
            categories: ["museum"],
            liveReason: "Clear mild light before sunset.",
            ttlHours: 1, // clamped to 3!
          },
          {
            pid: "p2",
            title: "Drop into an evening jazz set",
            actionDescription: "Grab a seat near the stage for the opening set.",
            whyHere: "Friday night energy.",
            boldnessTier: "adventurous",
            boldnessScore: 4,
            unlockScale: "neighborhood",
            estimatedActivityMinutes: 90,
            categories: ["jazz"],
            liveReason: "Crisp Friday night out.",
            ttlHours: 99, // clamped to 24!
          },
        ],
      }),
    );

    const nowMs = 1_700_000_000_000;
    const res = await curateLiveDrop(
      {
        mode: "liveDrop",
        latitude: 41.88,
        longitude: -87.63,
        preferences: basePrefs,
        boldness: { baseline: 3, effective: 3.2 },
        localContext: { localHour: 17, dayOfWeek: 6 },
        candidates,
      },
      { weatherProvider, nowMs },
    );

    expect(res.weatherBucket).toBe("clear_mild");
    expect(res.sidequests).toHaveLength(2);
    expect(res.sidequests[0]).toMatchObject({
      pid: "p0",
      discoveryKind: "liveDrop",
      ttlHours: 3,
      expiresAtMs: nowMs + 3 * 3_600_000,
      liveReason: "Clear mild light before sunset.",
    });
    expect(res.sidequests[1]).toMatchObject({
      pid: "p2",
      discoveryKind: "liveDrop",
      ttlHours: 24,
      expiresAtMs: nowMs + 24 * 3_600_000,
    });
  });

  it("still succeeds in liveDrop mode when weather provider returns null", async () => {
    const nullWeather: WeatherProvider = { fetchCurrent: async () => null };
    mockGenerateStructured.mockResolvedValueOnce(
      wrapRouting({
        sidequests: [
          {
            pid: "p1",
            title: "Afternoon espresso stop",
            actionDescription: "Try a single-origin espresso at the bar.",
            whyHere: "Mid-afternoon pick-me-up.",
            boldnessTier: "chill",
            boldnessScore: 1,
            unlockScale: "micro",
            estimatedActivityMinutes: 25,
            categories: ["cafe"],
            liveReason: "Mid-afternoon coffee window.",
            ttlHours: 5,
          },
        ],
      }),
    );

    const res = await curateLiveDrop(
      {
        mode: "liveDrop",
        latitude: 41.88,
        longitude: -87.63,
        preferences: basePrefs,
        boldness: { baseline: 2, effective: 2.0 },
        localContext: { localHour: 15, dayOfWeek: 3 },
        candidates: [candidates[1]!],
      },
      { weatherProvider: nullWeather, nowMs: 1_700_000_000_000 },
    );

    expect(res.weatherBucket).toBeUndefined();
    expect(res.sidequests).toHaveLength(1);
    expect(res.sidequests[0]?.discoveryKind).toBe("liveDrop");
  });
});
