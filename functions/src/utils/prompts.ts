import {
  AreaQuestsRequest,
  BoldnessContext,
  CandidatePlace,
  LiveDropRequest,
  LocalContext,
  PlanArchetypesRequest,
  SpotQuestsRequest,
  TasteSummary,
  UserPreferences,
} from "../types";
import { WeatherSnapshot } from "../integrations/weather";

const DAY_NAMES = [
  "",
  "Sunday",
  "Monday",
  "Tuesday",
  "Wednesday",
  "Thursday",
  "Friday",
  "Saturday",
] as const;

const VOICE_RUBRIC = [
  "VOICE & QUALITY RULES:",
  "- Write crisp, grounded, adventure-first copy for real-world exploration.",
  "- NEVER use therapy/self-help language (no 'comfort zone', 'step outside', 'mindful', 'self-care', 'personal growth', 'heal', 'anxious').",
  "- NEVER use AI cliché filler (no 'hidden gem', 'embark', 'journey', 'tapestry', 'delve', 'vibrant', 'unforgettable', 'immerse yourself', 'elevate', 'curated experience', 'whimsical').",
  "- Every actionDescription (1-2 crisp sentences) must name a concrete, observable physical action the user can do at that venue without inventing unverified events, hours, or specific menu items.",
  "- whyHere: 1 punchy clause (<= 12 words) explaining why this specific spot fits.",
].join("\n");

function cleanCell(value: string): string {
  return value.replace(/[|\r\n]+/g, " ").replace(/\s+/g, " ").trim();
}

function formatDistance(meters: number): string {
  return meters >= 1000
    ? `${(meters / 1000).toFixed(1)}km`
    : `${Math.round(meters)}m`;
}

/**
 * Compact pipe-delimited candidate table that slashes input tokens ~40% while
 * preserving every curation signal (distance, explored/dim fog, iconic flag, indie domain).
 */
export function formatCandidateTable(candidates: CandidatePlace[]): string {
  const header = "pid|name|category|dist|fog|icon|domain";
  const rows = candidates.map((c) => {
    const fog = c.isExploredArea ? "explored" : "dim";
    const icon = c.isIconicCandidate ? "iconic" : "personal";
    const domain = c.domain ? cleanCell(c.domain) : "-";
    return [
      cleanCell(c.pid),
      cleanCell(c.name),
      cleanCell(c.category),
      formatDistance(c.distanceMeters),
      fog,
      icon,
      domain,
    ].join("|");
  });
  return [header, ...rows].join("\n");
}

function formatTimeCue(ctx: LocalContext): string {
  const day = DAY_NAMES[ctx.dayOfWeek] ?? "Day";
  const period =
    ctx.localHour < 6
      ? "early pre-dawn"
      : ctx.localHour < 11
        ? "morning"
        : ctx.localHour < 14
          ? "midday"
          : ctx.localHour < 17
            ? "afternoon"
            : ctx.localHour < 20
              ? "evening"
              : "night";
  return `${day} ${String(ctx.localHour).padStart(2, "0")}:00 (${period})`;
}

function formatProfileBlock(
  preferences: UserPreferences,
  boldness: BoldnessContext,
  localContext: LocalContext,
  tasteSummary?: TasteSummary,
): string {
  const lines = [
    `Time: ${formatTimeCue(localContext)}`,
    `Boldness: baseline ${boldness.baseline}/5, effective ${boldness.effective.toFixed(1)}/5 (1-2=chill, 3=spontaneous, 4-5=adventurous)`,
    `Interests: ${preferences.interests.length ? preferences.interests.join(", ") : "open broad mix"}`,
    `Budget: ${preferences.budget.length ? preferences.budget.join(", ") : "any"}`,
    `Mobility: ${preferences.transportation.length ? preferences.transportation.join(", ") : "any"}`,
  ];
  if (preferences.additionalContext?.trim()) {
    lines.push(`User note: ${cleanCell(preferences.additionalContext)}`);
  }
  if (tasteSummary) {
    const parts: string[] = [];
    if (tasteSummary.topCategories.length) {
      parts.push(`favorite categories: ${tasteSummary.topCategories.join(", ")}`);
    }
    if (tasteSummary.preferredTravelMeters != null) {
      parts.push(`typical travel: ${formatDistance(tasteSummary.preferredTravelMeters)}`);
    }
    if (tasteSummary.avgPerceivedBoldness != null) {
      parts.push(
        `recent feel: ${tasteSummary.avgPerceivedBoldness.toFixed(1)}/3 (1=easygoing, 2=just right, 3=bold)`,
      );
    }
    if (parts.length) lines.push(`Past history: ${parts.join("; ")}`);
  }
  return lines.join("\n");
}

/** Live Mini-Scout (`mode: "planArchetypes"`). */
export function buildPlanArchetypesPrompt(req: PlanArchetypesRequest): string {
  const count = req.count ?? 4;
  const recent = req.recentArchetypes?.length
    ? `\nAvoid repeating recent archetypes: ${req.recentArchetypes.map(cleanCell).join(", ")}`
    : "";

  return [
    `You are Horizon's Live Mini-Scout. Generate exactly ${count} fresh Apple MapKit search archetypes tailored to this explorer.`,
    "",
    formatProfileBlock(req.preferences, req.boldness, req.localContext),
    recent,
    "",
    "STRICT MAPKIT QUERY RULES:",
    "- Each query MUST be 1-3 words, plain place-type nouns that Apple MapKit MKLocalSearch resolves cleanly (examples: 'coffee roaster', 'vinyl records', 'botanical garden', 'independent bookstore', 'jazz club', 'pottery studio', 'climbing gym', 'observation deck', 'ramen shop', 'thrift store').",
    "- ZERO adjectives or vibe words (NEVER use cozy, quiet, hidden, cool, local, best, secret, authentic, aesthetic, fun, unique).",
    "- ZERO city, neighborhood, or street names.",
    "- ZERO corporate chain names.",
    "- Span targetTier across chill, spontaneous, and adventurous weighted to effective boldness, always keeping at least one chill option.",
  ]
    .filter(Boolean)
    .join("\n");
}

const pickInstructions: Record<NonNullable<AreaQuestsRequest["quickPick"]>, string> = {
  coffee: "Coffee shops and roasters. Make coffee central to the activity.",
  outdoors: "Outdoor experiences such as trails, parks and gardens.",
  hiddenGems: "Overlooked local places with a specific reason to visit. Avoid major landmarks.",
  mustSees: "Signature landmarks and cultural highlights. Only choose iconic candidates.",
  food: "Local food experiences, markets, restaurants and bakeries.",
  arts: "Galleries, public art, museums and performing arts.",
  surprise: "Unexpected experiences outside the user's usual interests. Vary the activities.",
};

/** 6-card Area Taste-Curator (`mode: "area"`). */
export function buildAreaPrompt(req: AreaQuestsRequest): string {
  const targetCount = Math.min(6, req.candidates.length);
  const iconicCount = req.candidates.filter((c) => c.isIconicCandidate).length;
  const iconicGuidance =
    iconicCount >= 2
      ? "Blend ~2 discoveryKind='iconic' (picked ONLY from rows marked 'iconic') with ~4 discoveryKind='personal'."
      : iconicCount === 1
        ? "Include at most 1 discoveryKind='iconic' (ONLY from the row marked 'iconic') and make the rest discoveryKind='personal'."
        : "No iconic candidates are present: set discoveryKind='personal' on EVERY item (never fake 'iconic').";

  const areaLine = req.areaName?.trim()
    ? `Target area: ${cleanCell(req.areaName)}\n`
    : "";

  return [
    `You are Horizon's Sidequest Curator. Pick up to ${targetCount} distinct places from the candidate table below and craft one crisp Sidequest per picked pid.`,
    "",
    `${areaLine}${formatProfileBlock(req.preferences, req.boldness, req.localContext, req.tasteSummary)}`,
    "",
    "CURATION RULES:",
    "- Use ONLY exact pids from the table; never invent, modify, or repeat a pid.",
    ...(req.quickPick ? [
      `- This deck only: ${pickInstructions[req.quickPick]}`,
      "- Prioritize the request over default interests. Return fewer cards rather than unrelated options. Only mark eligible rows iconic.",
    ] : [`- ${iconicGuidance}`]),
    ...(req.scope === "nearby"
      ? ["- Rank convenient, close stops first. Distance is from the user. Never claim travel times or opening hours."]
      : req.scope === "city" || req.scope === "metro"
        ? ["- Rank distinctive places worth a trip first. Distance is from the destination anchor, not the user. Consider travel preferences without excluding farther places."]
        : []),
    "- Span boldnessTier across chill (score 1-2), spontaneous (score 3), and adventurous (score 4-5) calibrated to effective boldness, always keeping at least 1 chill option.",
    "- Favor 'dim' rows (~4-5 of 6) to expand unexplored territory; up to 1-2 'explored' rows are fine when standout.",
    "- Prefer authentic independent spots over generic chains (use the domain column as an indie quality clue).",
    "- Set unlockScale: 'micro' (quick stop/shop/café), 'neighborhood' (park/gallery/district/restaurant), 'landmark' (major icon, museum, waterfront, or major outing).",
    "- estimatedActivityMinutes: realistic minutes on-site (15-180), excluding travel.",
    "- categories: 1-3 short lowercase tags.",
    "",
    VOICE_RUBRIC,
    "",
    "CANDIDATES:",
    formatCandidateTable(req.candidates),
  ].join("\n");
}

/** Tap-in-Fog Spot Curator (`mode: "spot"`). */
export function buildSpotPrompt(req: SpotQuestsRequest): string {
  const targetCount = Math.min(2, req.candidates.length);
  const expandNote =
    req.expandedFromTapMeters != null && req.expandedFromTapMeters > 0
      ? `The user tapped a quiet patch of fog; search widened to ~${formatDistance(req.expandedFromTapMeters)}.`
      : "The user tapped directly on this dim patch of fog to uncover what is right here.";

  return [
    `You are Horizon's Spot Scout. ${expandNote} Pick ${targetCount === 1 ? "1 standout place" : "1-2 standout places"} from the candidate table below.`,
    "",
    formatProfileBlock(req.preferences, req.boldness, req.localContext, req.tasteSummary),
    "",
    "CURATION RULES:",
    "- Use ONLY exact pids from the table; never invent or repeat a pid.",
    "- Only use discoveryKind='iconic' if the chosen row is marked 'iconic'; otherwise use 'personal'.",
    "- Match local time of day and the user's effective boldness.",
    "- Set unlockScale ('micro', 'neighborhood', or 'landmark') proportional to the outing's scope.",
    "",
    VOICE_RUBRIC,
    "",
    "CANDIDATES:",
    formatCandidateTable(req.candidates),
  ].join("\n");
}

/** Daily Timed Live Drop Curator (`mode: "liveDrop"`). */
export function buildLiveDropPrompt(
  req: LiveDropRequest,
  weather: WeatherSnapshot | null,
): string {
  const targetCount = Math.min(2, req.candidates.length);
  const weatherLine = weather
    ? `Current weather: ${weather.summary} (bucket: ${weather.bucket})`
    : "Current weather: unavailable — anchor the drop cleanly to the local time of day and day of week.";

  return [
    `You are Horizon's Live Drop Director. Pick ${targetCount === 1 ? "1 place" : "1-2 places"} from the candidate table for a timely limited-window Live Drop.`,
    "",
    formatProfileBlock(req.preferences, req.boldness, req.localContext, req.tasteSummary),
    weatherLine,
    "",
    "LIVE DROP RULES:",
    "- Use ONLY exact pids from the table; never invent or repeat a pid.",
    "- Respect weather safety and comfort: in rain/storm/snow/windy conditions, favor sheltered indoor spots over exposed waterfronts or rooftops; in clear/mild weather, favor outdoor viewpoints, parks, patios, or strollable districts.",
    "- liveReason: 1 crisp clause (<= 14 words) tying right-now weather/time/day energy to this spot. NEVER include raw temperature or wind-speed units (°C, °F, km/h, mph) — describe the feel instead.",
    "- ttlHours: realistic integer between 3 and 24 matching the window (e.g. 3-6 for a morning/golden-hour window, 8-14 for afternoon/evening weather, 16-24 for a full-day mood).",
    "- Set unlockScale ('micro', 'neighborhood', or 'landmark') and boldnessTier/boldnessScore calibrated to effective boldness.",
    "",
    VOICE_RUBRIC,
    "",
    "CANDIDATES:",
    formatCandidateTable(req.candidates),
  ].join("\n");
}
