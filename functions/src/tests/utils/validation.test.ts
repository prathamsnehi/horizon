import { validateGenerateQuestsRequest } from "../../utils/validation";
import { CandidatePlace } from "../../types";

const basePreferences = {
  interests: ["coffee", "parks"],
  budget: ["free", "cheap"] as const,
  transportation: ["walking", "publicTransport"] as const,
};

const baseBoldness = { baseline: 2, effective: 2.8 };
const baseLocalContext = { localHour: 14, dayOfWeek: 6 };

function makeCandidate(pid: string, overrides: Partial<CandidatePlace> = {}): CandidatePlace {
  return {
    pid,
    name: `Spot ${pid}`,
    category: "cafe",
    distanceMeters: 420,
    isExploredArea: false,
    isIconicCandidate: false,
    densityTier: "urbanCore",
    localDensityRadiusMeters: 180,
    domain: "spot.example",
    ...overrides,
  };
}

describe("validateGenerateQuestsRequest", () => {
  it("accepts valid planArchetypes requests", () => {
    const res = validateGenerateQuestsRequest({
      mode: "planArchetypes",
      preferences: basePreferences,
      boldness: baseBoldness,
      localContext: baseLocalContext,
      count: 4,
      recentArchetypes: ["coffee roaster"],
    });
    expect(res.ok).toBe(true);
  });

  it("rejects out-of-range planArchetypes count", () => {
    const res = validateGenerateQuestsRequest({
      mode: "planArchetypes",
      preferences: basePreferences,
      boldness: baseBoldness,
      localContext: baseLocalContext,
      count: 7,
    });
    expect(res.ok).toBe(false);
  });

  it("bounds one-off quick picks and discovery scopes to known values", () => {
    const area = {
      mode: "area", preferences: basePreferences, boldness: baseBoldness,
      localContext: baseLocalContext, candidates: [makeCandidate("p0")],
    };
    for (const quickPick of ["coffee", "outdoors", "hiddenGems", "mustSees", "food", "arts", "surprise"]) {
      const result = validateGenerateQuestsRequest({ ...area, scope: "nearby", quickPick });
      expect(result.ok).toBe(true);
    }
    expect(validateGenerateQuestsRequest({ ...area, quickPick: "free text" }).ok).toBe(false);
    expect(validateGenerateQuestsRequest({ ...area, scope: "world" }).ok).toBe(false);
  });

  it("accepts valid area request up to 30 candidates and rejects 31", () => {
    const thirty = Array.from({ length: 30 }, (_, i) => makeCandidate(`p${i}`));
    const okRes = validateGenerateQuestsRequest({
      mode: "area",
      areaName: "West Loop",
      preferences: basePreferences,
      boldness: baseBoldness,
      localContext: baseLocalContext,
      tasteSummary: {
        topCategories: ["cafe", "park"],
        preferredTravelMeters: 1500,
        avgPerceivedBoldness: 2.1,
      },
      candidates: thirty,
    });
    expect(okRes.ok).toBe(true);

    const thirtyOne = Array.from({ length: 31 }, (_, i) => makeCandidate(`p${i}`));
    const failRes = validateGenerateQuestsRequest({
      mode: "area",
      preferences: basePreferences,
      boldness: baseBoldness,
      localContext: baseLocalContext,
      candidates: thirtyOne,
    });
    expect(failRes.ok).toBe(false);
  });

  it("rejects duplicate candidate pids and malformed pids", () => {
    const dupRes = validateGenerateQuestsRequest({
      mode: "spot",
      preferences: basePreferences,
      boldness: baseBoldness,
      localContext: baseLocalContext,
      candidates: [makeCandidate("p0"), makeCandidate("p0")],
    });
    expect(dupRes.ok).toBe(false);
    if (!dupRes.ok) expect(dupRes.error).toContain("Duplicate candidate pid");

    const badPid = validateGenerateQuestsRequest({
      mode: "spot",
      preferences: basePreferences,
      boldness: baseBoldness,
      localContext: baseLocalContext,
      candidates: [makeCandidate("p0|inject")],
    });
    expect(badPid.ok).toBe(false);
  });

  it("enforces spot candidate limit (1..15)", () => {
    const emptyRes = validateGenerateQuestsRequest({
      mode: "spot",
      preferences: basePreferences,
      boldness: baseBoldness,
      localContext: baseLocalContext,
      candidates: [],
    });
    expect(emptyRes.ok).toBe(false);

    const sixteen = Array.from({ length: 16 }, (_, i) => makeCandidate(`p${i}`));
    const tooMany = validateGenerateQuestsRequest({
      mode: "spot",
      preferences: basePreferences,
      boldness: baseBoldness,
      localContext: baseLocalContext,
      candidates: sixteen,
    });
    expect(tooMany.ok).toBe(false);
  });

  it("validates liveDrop coordinates and rejects out-of-bounds values", () => {
    const okRes = validateGenerateQuestsRequest({
      mode: "liveDrop",
      latitude: 41.88,
      longitude: -87.63,
      preferences: basePreferences,
      boldness: baseBoldness,
      localContext: baseLocalContext,
      candidates: [makeCandidate("p0")],
    });
    expect(okRes.ok).toBe(true);

    const badLat = validateGenerateQuestsRequest({
      mode: "liveDrop",
      latitude: 95,
      longitude: -87.63,
      preferences: basePreferences,
      boldness: baseBoldness,
      localContext: baseLocalContext,
      candidates: [makeCandidate("p0")],
    });
    expect(badLat.ok).toBe(false);
  });

  it("rejects unknown mode, bad localHour, and bad dayOfWeek", () => {
    expect(validateGenerateQuestsRequest({ mode: "legacy" }).ok).toBe(false);
    expect(
      validateGenerateQuestsRequest({
        mode: "planArchetypes",
        preferences: basePreferences,
        boldness: baseBoldness,
        localContext: { localHour: 24, dayOfWeek: 3 },
      }).ok,
    ).toBe(false);
    expect(
      validateGenerateQuestsRequest({
        mode: "planArchetypes",
        preferences: basePreferences,
        boldness: baseBoldness,
        localContext: { localHour: 12, dayOfWeek: 0 },
      }).ok,
    ).toBe(false);
  });
});
