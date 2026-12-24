const savedSamples: Array<Record<string, unknown>> = [];

jest.mock("../../integrations/firestore", () => ({
  saveGenerationSample: jest.fn(async (doc: Record<string, unknown>) => {
    savedSamples.push(JSON.parse(JSON.stringify(doc)));
  }),
}));

const mockGenerateStructured = jest.fn();
jest.mock("../../llm", () => ({
  ...jest.requireActual("../../llm/schemas"),
  generateStructured: (...args: unknown[]) => mockGenerateStructured(...args),
}));

import { sanitizeRequestMeta } from "../../observability/sanitize";
import { runTrace, setTraceField } from "../../observability/tracer";
import { curateLiveDrop } from "../../services/questService";
import { LiveDropRequest } from "../../types";

describe("Observability Privacy & Apple Attachment 6 Compliance", () => {
  beforeEach(() => {
    savedSamples.length = 0;
    mockGenerateStructured.mockReset();
  });

  it("never persists UID, MapKit candidate names/domains/coordinates, areaName, or additionalContext in generation_samples", async () => {
    const sensitiveUid = "firebase_uid_secret_98765";
    const sensitiveName = "Secret Indie Roasters On Maple";
    const sensitiveDomain = "secretroasters.example.org";
    const sensitiveContext = "My phone is 555-0199 and I live near 123 Oak St";
    const sensitiveLat = 41.881234;
    const sensitiveLng = -87.629876;

    const req: LiveDropRequest = {
      mode: "liveDrop",
      latitude: sensitiveLat,
      longitude: sensitiveLng,
      preferences: {
        interests: ["coffee", "books"],
        budget: ["cheap"],
        transportation: ["walking"],
        additionalContext: sensitiveContext,
      },
      boldness: { baseline: 2, effective: 2.7 },
      localContext: { localHour: 16, dayOfWeek: 5 },
      candidates: [
        {
          pid: "p0",
          name: sensitiveName,
          category: "cafe",
          distanceMeters: 310,
          isExploredArea: false,
          isIconicCandidate: false,
          densityTier: "urbanCore",
          localDensityRadiusMeters: 170,
          domain: sensitiveDomain,
        },
      ],
    };

    mockGenerateStructured.mockResolvedValueOnce({
      object: {
        sidequests: [
          {
            pid: "p0",
            title: `Visit ${sensitiveName}`,
            actionDescription: `Order an espresso at ${sensitiveName}.`,
            whyHere: "Great local roaster.",
            boldnessTier: "chill",
            boldnessScore: 2,
            unlockScale: "micro",
            estimatedActivityMinutes: 30,
            categories: ["cafe"],
            liveReason: "Crisp afternoon.",
            ttlHours: 6,
          },
        ],
      },
      providerUsed: "tokenrouter",
      modelUsed: "openai/gpt-6-luna",
      attempts: 1,
      latencyMs: 280,
      attemptLog: [
        {
          provider: "tokenrouter",
          model: "openai/gpt-6-luna",
          ok: true,
          latencyMs: 280,
          usage: { inputTokens: 180, outputTokens: 90, totalTokens: 270 },
          estimatedCostUsd: 0.000063,
        },
      ],
    });

    await runTrace({ type: "liveDrop" }, async () => {
      setTraceField({ meta: sanitizeRequestMeta(req) });
      await curateLiveDrop(req, {
        weatherProvider: {
          fetchCurrent: async () => ({
            temperatureC: 17,
            weatherCode: 1,
            isDay: true,
            windSpeedKmh: 9,
            bucket: "clear_mild",
            summary: "Clear & mild, 17°C (63°F), daytime",
          }),
        },
      });
    });

    expect(savedSamples).toHaveLength(1);
    const serialized = JSON.stringify(savedSamples[0]);

    // Must contain operational telemetry
    expect(savedSamples[0]?.type).toBe("liveDrop");
    expect(savedSamples[0]?.outcome).toBe("success");
    expect(serialized).toContain("tokenrouter");
    expect(serialized).toContain("openai/gpt-6-luna");
    expect(serialized).toContain("clear_mild");
    expect(serialized).toContain("candidateCount");

    // Must NEVER contain PII or Apple MapKit Attachment 6 data
    expect(serialized).not.toContain(sensitiveUid);
    expect(serialized).not.toContain(sensitiveName);
    expect(serialized).not.toContain(sensitiveDomain);
    expect(serialized).not.toContain(sensitiveContext);
    expect(serialized).not.toContain("555-0199");
    expect(serialized).not.toContain(String(sensitiveLat));
    expect(serialized).not.toContain(String(sensitiveLng));
  });
});
