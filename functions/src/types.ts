/**
 * Canonical wire types for Horizon's unified `generateQuests` callable.
 * Keep in sync with `functions/docs/api-contracts.md` and the iOS request/response structs.
 */

export type BoldnessTier = "chill" | "spontaneous" | "adventurous";
export type DiscoveryKind = "iconic" | "personal" | "liveDrop";
export type UnlockScale = "micro" | "neighborhood" | "landmark";
export type DensityTier = "urbanCore" | "midUrban" | "suburban" | "sparseRural";
export type GenerationMode = "planArchetypes" | "area" | "spot" | "liveDrop";

export type TransportationMode =
  | "walking"
  | "bike"
  | "publicTransport"
  | "car"
  | "rideshare";

export type BudgetLevel = "free" | "cheap" | "moderate" | "splurge";

export interface UserPreferences {
  interests: string[];
  budget: BudgetLevel[];
  transportation: TransportationMode[];
  additionalContext?: string | null;
}

export interface BoldnessContext {
  /** Initial/user-configured boldness dial (1..5). */
  baseline: number;
  /** Deterministically derived effective boldness (1.0..5.0). */
  effective: number;
}

export interface LocalContext {
  /** Local wall-clock hour at the target area (0..23). */
  localHour: number;
  /** Local day of week (1 = Sunday ... 7 = Saturday, matching iOS Calendar). */
  dayOfWeek: number;
}

/** Deterministic local taste signal computed on-device from completed history. */
export interface TasteSummary {
  topCategories: string[];
  preferredTravelMeters?: number;
  /** Mean 1-tap intensity feedback: 1 = Easygoing, 2 = Just right, 3 = Bold. */
  avgPerceivedBoldness?: number;
}

/**
 * Transient on-device MapKit candidate sent for curation only.
 * NEVER persisted to Firestore or `generation_samples` (Apple Attachment 6).
 */
export interface CandidatePlace {
  pid: string;
  name: string;
  category: string;
  distanceMeters: number;
  isExploredArea: boolean;
  isIconicCandidate: boolean;
  densityTier: DensityTier;
  localDensityRadiusMeters: number;
  domain?: string;
}

// ----------------
// Request payloads:
// ----------------

export interface PlanArchetypesRequest {
  mode: "planArchetypes";
  preferences: UserPreferences;
  boldness: BoldnessContext;
  localContext: LocalContext;
  count?: number;
  recentArchetypes?: string[];
}

export const quickPicks = [
  "coffee", "outdoors", "hiddenGems", "mustSees", "food", "arts", "surprise",
] as const;

export interface AreaQuestsRequest {
  mode: "area";
  areaName?: string;
  scope?: "map" | "city" | "metro" | "nearby";
  quickPick?: typeof quickPicks[number];
  preferences: UserPreferences;
  boldness: BoldnessContext;
  localContext: LocalContext;
  tasteSummary?: TasteSummary;
  candidates: CandidatePlace[];
}

export interface SpotQuestsRequest {
  mode: "spot";
  expandedFromTapMeters?: number;
  preferences: UserPreferences;
  boldness: BoldnessContext;
  localContext: LocalContext;
  tasteSummary?: TasteSummary;
  candidates: CandidatePlace[];
}

export interface LiveDropRequest {
  mode: "liveDrop";
  latitude: number;
  longitude: number;
  preferences: UserPreferences;
  boldness: BoldnessContext;
  localContext: LocalContext;
  tasteSummary?: TasteSummary;
  candidates: CandidatePlace[];
}

export type GenerateQuestsRequest =
  | PlanArchetypesRequest
  | AreaQuestsRequest
  | SpotQuestsRequest
  | LiveDropRequest;

// -----------------
// Response payloads:
// -----------------

export interface PlannedArchetype {
  query: string;
  targetTier: BoldnessTier;
}

export interface PlanArchetypesResponse {
  archetypes: PlannedArchetype[];
}

export interface GeneratedSidequest {
  pid: string;
  title: string;
  actionDescription: string;
  whyHere: string;
  boldnessTier: BoldnessTier;
  boldnessScore: number;
  discoveryKind: DiscoveryKind;
  unlockScale: UnlockScale;
  unlockRadiusMeters: number;
  estimatedActivityMinutes: number;
  categories: string[];
  liveReason?: string;
  ttlHours?: number;
  expiresAtMs?: number;
}

export interface SidequestsResponse {
  sidequests: GeneratedSidequest[];
  weatherBucket?: string;
}

export type GenerateQuestsResponse =
  | PlanArchetypesResponse
  | SidequestsResponse;
