import { GenerateQuestsRequest } from "../types";

/**
 * Privacy & Apple Attachment 6 sanitization boundary for `generation_samples`.
 *
 * STRICT INVARIANTS:
 * - NEVER include UID, profile hashes, or device identifiers.
 * - NEVER include MapKit candidate names, coordinates, or domains.
 * - NEVER include `additionalContext`, `areaName`, `recentArchetypes`,
 *   rendered prompts, or generated text mentioning venues.
 *
 * Only structural counts, boldness buckets, local time buckets, and mode
 * survive into operational traces.
 */
export interface SanitizedRequestMeta extends Record<string, unknown> {
  mode: GenerateQuestsRequest["mode"];
  boldnessBaseline: number;
  boldnessEffective: number;
  localHour: number;
  dayOfWeek: number;
  interestCount: number;
  budgetCount: number;
  transportationCount: number;
  hasAdditionalContext: boolean;
  hasTasteSummary: boolean;
  candidateCount?: number;
  iconicCandidateCount?: number;
  exploredCandidateCount?: number;
  requestedCount?: number;
}

export function sanitizeRequestMeta(
  req: GenerateQuestsRequest,
): SanitizedRequestMeta {
  const base: SanitizedRequestMeta = {
    mode: req.mode,
    boldnessBaseline: req.boldness.baseline,
    boldnessEffective: Number(req.boldness.effective.toFixed(2)),
    localHour: req.localContext.localHour,
    dayOfWeek: req.localContext.dayOfWeek,
    interestCount: req.preferences.interests.length,
    budgetCount: req.preferences.budget.length,
    transportationCount: req.preferences.transportation.length,
    hasAdditionalContext: Boolean(req.preferences.additionalContext?.trim()),
    hasTasteSummary: "tasteSummary" in req && Boolean(req.tasteSummary),
  };

  if (req.mode === "planArchetypes") {
    base.requestedCount = req.count ?? 4;
  } else {
    base.candidateCount = req.candidates.length;
    base.iconicCandidateCount = req.candidates.filter(
      (c) => c.isIconicCandidate,
    ).length;
    base.exploredCandidateCount = req.candidates.filter(
      (c) => c.isExploredArea,
    ).length;
  }

  return base;
}

/**
 * Reduce an error to a short safe code/reason string for telemetry so raw
 * upstream bodies, prompts, or candidate names can never leak into Firestore.
 */
export function sanitizeErrorCode(error: unknown): string {
  const raw =
    typeof error === "string"
      ? error
      : (error as { reason?: string; code?: string; name?: string })?.reason ??
        (error as { code?: string })?.code ??
        (error as { name?: string })?.name ??
        "unknown_error";
  const cleaned = String(raw)
    .toLowerCase()
    .replace(/[^a-z0-9_.-]/g, "_")
    .slice(0, 64);
  return cleaned || "unknown_error";
}
