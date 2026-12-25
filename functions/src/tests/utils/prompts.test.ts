import {
  buildAreaPrompt,
  buildLiveDropPrompt,
  buildPlanArchetypesPrompt,
  buildSpotPrompt,
  formatCandidateTable,
} from "../../utils/prompts";
import { CandidatePlace } from "../../types";

const sampleCandidates: CandidatePlace[] = [
  {
    pid: "p0",
    name: "Millennium | Park\nPlaza",
    category: "park",
    distanceMeters: 1250,
    isExploredArea: false,
    isIconicCandidate: true,
    densityTier: "urbanCore",
    localDensityRadiusMeters: 180,
    domain: "chicago.gov",
  },
  {
    pid: "p1",
    name: "Metric Coffee",
    category: "cafe",
    distanceMeters: 420,
    isExploredArea: true,
    isIconicCandidate: false,
    densityTier: "urbanCore",
    localDensityRadiusMeters: 180,
    domain: "metriccoffee.com",
  },
];

describe("prompt builders & compact candidate table", () => {
  it("formats a compact pipe-delimited table and strips pipes/newlines", () => {
    const table = formatCandidateTable(sampleCandidates);
    expect(table).toBe(
      [
        "pid|name|category|dist|fog|icon|domain",
        "p0|Millennium Park Plaza|park|1.3km|dim|iconic|chicago.gov",
        "p1|Metric Coffee|cafe|420m|explored|personal|metriccoffee.com",
      ].join("\n"),
    );
  });

  it("builds Live Mini-Scout prompt with strict MapKit noun-only rules", () => {
    const prompt = buildPlanArchetypesPrompt({
      mode: "planArchetypes",
      preferences: {
        interests: ["coffee", "architecture"],
        budget: ["cheap"],
        transportation: ["walking"],
      },
      boldness: { baseline: 2, effective: 3.1 },
      localContext: { localHour: 10, dayOfWeek: 7 },
      count: 4,
      recentArchetypes: ["coffee roaster"],
    });
    expect(prompt).toContain("1-3 words");
    expect(prompt).toContain("ZERO adjectives");
    expect(prompt).toContain("coffee roaster");
  });

  it("adapts Area prompt guidance when zero iconic candidates exist", () => {
    const personalOnly = [sampleCandidates[1]!];
    const prompt = buildAreaPrompt({
      mode: "area",
      areaName: "West Loop",
      preferences: {
        interests: ["coffee"],
        budget: ["cheap"],
        transportation: ["walking"],
      },
      boldness: { baseline: 2, effective: 2.5 },
      localContext: { localHour: 14, dayOfWeek: 2 },
      candidates: personalOnly,
    });
    expect(prompt).toContain("never fake 'iconic'");
    expect(prompt).toContain("NEVER use therapy/self-help language");
    expect(prompt).toContain("hidden gem");
  });

  it("includes expanded radius note in Spot prompt and weather cue in Live Drop prompt", () => {
    const spotPrompt = buildSpotPrompt({
      mode: "spot",
      expandedFromTapMeters: 650,
      preferences: { interests: ["art"], budget: ["free"], transportation: ["walking"] },
      boldness: { baseline: 3, effective: 3.0 },
      localContext: { localHour: 16, dayOfWeek: 4 },
      candidates: sampleCandidates,
    });
    expect(spotPrompt).toContain("650m");

    const liveWithWeather = buildLiveDropPrompt(
      {
        mode: "liveDrop",
        latitude: 41.88,
        longitude: -87.63,
        preferences: { interests: ["parks"], budget: ["free"], transportation: ["walking"] },
        boldness: { baseline: 2, effective: 2.5 },
        localContext: { localHour: 18, dayOfWeek: 6 },
        candidates: sampleCandidates,
      },
      {
        temperatureC: 15,
        weatherCode: 61,
        isDay: true,
        windSpeedKmh: 20,
        bucket: "rain",
        summary: "Rainy, cool, daytime",
      },
    );
    expect(liveWithWeather).toContain("Rainy, cool, daytime");
    expect(liveWithWeather).toContain("NEVER include raw temperature");

    const liveNoWeather = buildLiveDropPrompt(
      {
        mode: "liveDrop",
        latitude: 41.88,
        longitude: -87.63,
        preferences: { interests: ["parks"], budget: ["free"], transportation: ["walking"] },
        boldness: { baseline: 2, effective: 2.5 },
        localContext: { localHour: 18, dayOfWeek: 6 },
        candidates: sampleCandidates,
      },
      null,
    );
    expect(liveNoWeather).toContain("unavailable");
  });
});
