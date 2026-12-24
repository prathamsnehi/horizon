const mockSafetyLimit = jest.fn();
const mockPlanArchetypes = jest.fn();
const mockCurateArea = jest.fn();
const mockCurateSpot = jest.fn();
const mockCurateLiveDrop = jest.fn();
const mockSaveSample = jest.fn(async (_doc: unknown) => undefined);

jest.mock("../../integrations/safetyLimits", () => ({
  checkAndConsumeSafetyLimit: (...args: unknown[]) => mockSafetyLimit(...args),
}));

jest.mock("../../integrations/firestore", () => ({
  saveGenerationSample: (doc: unknown) => mockSaveSample(doc),
  recordSiteEvent: jest.fn(async () => undefined),
}));

jest.mock("../../services/questService", () => ({
  planArchetypes: (...args: unknown[]) => mockPlanArchetypes(...args),
  curateArea: (...args: unknown[]) => mockCurateArea(...args),
  curateSpot: (...args: unknown[]) => mockCurateSpot(...args),
  curateLiveDrop: (...args: unknown[]) => mockCurateLiveDrop(...args),
}));

jest.mock("../../llm", () => {
  class GenerationUnavailable extends Error {
    constructor(
      public readonly reason: string,
      public readonly retryAtMs = Date.now() + 30_000,
    ) {
      super("Generation is temporarily unavailable. Please try again shortly.");
      this.name = "GenerationUnavailable";
    }
  }
  return { GenerationUnavailable };
});

import { generateQuests } from "../../controllers/quests";
import * as rootExports from "../../index";
import { GenerationUnavailable } from "../../llm";

// Helper to invoke a Gen 2 onCall function handler directly in unit tests.
const invokeGenerateQuests = (req: { auth?: { uid: string }; data: unknown }) =>
  (generateQuests as unknown as { run: (r: unknown) => Promise<unknown> }).run(req);

const validPreferences = {
  interests: ["coffee"],
  budget: ["cheap"],
  transportation: ["walking"],
};
const validBoldness = { baseline: 2, effective: 2.5 };
const validLocal = { localHour: 14, dayOfWeek: 5 };
const validCandidate = {
  pid: "p0",
  name: "Metric Coffee",
  category: "cafe",
  distanceMeters: 420,
  isExploredArea: false,
  isIconicCandidate: false,
  densityTier: "urbanCore",
  localDensityRadiusMeters: 180,
};

describe("generateQuests callable controller", () => {
  beforeEach(() => {
    mockSafetyLimit.mockReset();
    mockPlanArchetypes.mockReset();
    mockCurateArea.mockReset();
    mockCurateSpot.mockReset();
    mockCurateLiveDrop.mockReset();
    mockSaveSample.mockClear();
  });

  it("exports both generateQuests and intact trackEvent from src/index.ts", () => {
    expect(rootExports.generateQuests).toBeDefined();
    expect(rootExports.trackEvent).toBeDefined();
    expect("generateCuratedQuests" in rootExports).toBe(false);
    expect("generateUserDescribedQuest" in rootExports).toBe(false);
    expect("pregenerateCuratedBatch" in rootExports).toBe(false);
  });

  it("rejects unauthenticated callers before validation or safety limits", async () => {
    await expect(
      invokeGenerateQuests({ data: { mode: "planArchetypes" } }),
    ).rejects.toMatchObject({ code: "unauthenticated" });
    expect(mockSafetyLimit).not.toHaveBeenCalled();
  });

  it("validates payload BEFORE touching safety limits or LLM", async () => {
    await expect(
      invokeGenerateQuests({
        auth: { uid: "u1" },
        data: { mode: "area", candidates: [] },
      }),
    ).rejects.toMatchObject({ code: "invalid-argument" });
    expect(mockSafetyLimit).not.toHaveBeenCalled();
    expect(mockCurateArea).not.toHaveBeenCalled();
  });

  it("maps daily safety limit to resource-exhausted and burst limit to unavailable", async () => {
    mockSafetyLimit.mockResolvedValueOnce({
      allowed: false,
      scope: "generations",
      reason: "daily_safety_limit",
      retryAt: "2026-06-16T00:00:00.000Z",
    });

    await expect(
      invokeGenerateQuests({
        auth: { uid: "u1" },
        data: {
          mode: "area",
          preferences: validPreferences,
          boldness: validBoldness,
          localContext: validLocal,
          candidates: [validCandidate],
        },
      }),
    ).rejects.toMatchObject({
      code: "resource-exhausted",
      details: {
        reason: "daily_safety_limit",
        scope: "generations",
        retryAt: "2026-06-16T00:00:00.000Z",
      },
    });

    mockSafetyLimit.mockResolvedValueOnce({
      allowed: false,
      scope: "archetypes",
      reason: "burst_limit",
      retryAt: "2026-06-15T12:00:10.000Z",
    });

    await expect(
      invokeGenerateQuests({
        auth: { uid: "u1" },
        data: {
          mode: "planArchetypes",
          preferences: validPreferences,
          boldness: validBoldness,
          localContext: validLocal,
        },
      }),
    ).rejects.toMatchObject({
      code: "unavailable",
      details: { reason: "burst_limit" },
    });
  });

  it("dispatches all 4 modes cleanly", async () => {
    mockSafetyLimit.mockResolvedValue({ allowed: true, scope: "generations" });
    mockPlanArchetypes.mockResolvedValueOnce({
      archetypes: [{ query: "coffee roaster", targetTier: "chill" }],
    });
    mockCurateArea.mockResolvedValueOnce({ sidequests: [{ pid: "p0" }] });
    mockCurateSpot.mockResolvedValueOnce({ sidequests: [{ pid: "p0" }] });
    mockCurateLiveDrop.mockResolvedValueOnce({
      sidequests: [{ pid: "p0", discoveryKind: "liveDrop" }],
      weatherBucket: "clear_mild",
    });

    const auth = { uid: "u_dispatch" };

    expect(
      await invokeGenerateQuests({
        auth,
        data: {
          mode: "planArchetypes",
          preferences: validPreferences,
          boldness: validBoldness,
          localContext: validLocal,
        },
      }),
    ).toEqual({ archetypes: [{ query: "coffee roaster", targetTier: "chill" }] });

    expect(
      await invokeGenerateQuests({
        auth,
        data: {
          mode: "area",
          preferences: validPreferences,
          boldness: validBoldness,
          localContext: validLocal,
          candidates: [validCandidate],
        },
      }),
    ).toEqual({ sidequests: [{ pid: "p0" }] });

    expect(
      await invokeGenerateQuests({
        auth,
        data: {
          mode: "spot",
          preferences: validPreferences,
          boldness: validBoldness,
          localContext: validLocal,
          candidates: [validCandidate],
        },
      }),
    ).toEqual({ sidequests: [{ pid: "p0" }] });

    expect(
      await invokeGenerateQuests({
        auth,
        data: {
          mode: "liveDrop",
          latitude: 41.88,
          longitude: -87.63,
          preferences: validPreferences,
          boldness: validBoldness,
          localContext: validLocal,
          candidates: [validCandidate],
        },
      }),
    ).toEqual({
      sidequests: [{ pid: "p0", discoveryKind: "liveDrop" }],
      weatherBucket: "clear_mild",
    });
  });

  it("maps GenerationUnavailable to unavailable and sanitizes unexpected internal errors", async () => {
    mockSafetyLimit.mockResolvedValue({ allowed: true, scope: "generations" });
    mockCurateArea.mockRejectedValueOnce(
      new GenerationUnavailable("provider_http_429", 1_700_000_030_000),
    );

    await expect(
      invokeGenerateQuests({
        auth: { uid: "u1" },
        data: {
          mode: "area",
          preferences: validPreferences,
          boldness: validBoldness,
          localContext: validLocal,
          candidates: [validCandidate],
        },
      }),
    ).rejects.toMatchObject({
      code: "unavailable",
      details: {
        reason: "provider_http_429",
        retryAt: new Date(1_700_000_030_000).toISOString(),
      },
    });

    mockCurateSpot.mockRejectedValueOnce(
      new Error("upstream secret sk-live-do-not-leak"),
    );

    await expect(
      invokeGenerateQuests({
        auth: { uid: "u1" },
        data: {
          mode: "spot",
          preferences: validPreferences,
          boldness: validBoldness,
          localContext: validLocal,
          candidates: [validCandidate],
        },
      }),
    ).rejects.toMatchObject({
      code: "internal",
      message: "Generation failed. Please try again.",
    });
  });
});
