import { z } from "zod";
import { GenerateQuestsRequest, quickPicks } from "../types";

const trimmedString = (max: number) =>
  z.string().trim().min(1).max(max);

const budgetEnum = z.enum(["free", "cheap", "moderate", "splurge"]);
const transportEnum = z.enum([
  "walking",
  "bike",
  "publicTransport",
  "car",
  "rideshare",
]);
const densityTierEnum = z.enum([
  "urbanCore",
  "midUrban",
  "suburban",
  "sparseRural",
]);

const preferencesSchema = z.object({
  interests: z.array(trimmedString(60)).max(15),
  budget: z.array(budgetEnum).max(4),
  transportation: z.array(transportEnum).max(5),
  additionalContext: z.string().trim().max(300).nullable().optional(),
});

const boldnessSchema = z.object({
  baseline: z.number().int().min(1).max(5),
  effective: z.number().finite().min(1).max(5),
});

const localContextSchema = z.object({
  localHour: z.number().int().min(0).max(23),
  dayOfWeek: z.number().int().min(1).max(7),
});

const tasteSummarySchema = z.object({
  topCategories: z.array(trimmedString(40)).max(10),
  preferredTravelMeters: z.number().finite().min(0).max(100_000).optional(),
  avgPerceivedBoldness: z.number().finite().min(1).max(3).optional(),
});

const candidatePlaceSchema = z.object({
  pid: z
    .string()
    .trim()
    .min(1)
    .max(16)
    .regex(/^[a-zA-Z0-9_-]+$/, "Invalid candidate pid format."),
  name: trimmedString(140),
  category: trimmedString(60),
  distanceMeters: z.number().finite().min(0).max(100_000),
  isExploredArea: z.boolean(),
  isIconicCandidate: z.boolean(),
  densityTier: densityTierEnum,
  localDensityRadiusMeters: z.number().finite().min(50).max(5_000),
  domain: z.string().trim().max(100).optional(),
});

function uniqueCandidatePids(
  candidates: Array<{ pid: string }>,
  ctx: z.RefinementCtx,
): void {
  const seen = new Set<string>();
  for (let i = 0; i < candidates.length; i++) {
    const pid = candidates[i]!.pid;
    if (seen.has(pid)) {
      ctx.addIssue({
        code: "custom",
        path: ["candidates", i, "pid"],
        message: `Duplicate candidate pid: ${pid}`,
      });
      return;
    }
    seen.add(pid);
  }
}

const planArchetypesSchema = z.object({
  mode: z.literal("planArchetypes"),
  preferences: preferencesSchema,
  boldness: boldnessSchema,
  localContext: localContextSchema,
  count: z.number().int().min(2).max(6).optional(),
  recentArchetypes: z.array(trimmedString(60)).max(25).optional(),
});

const areaQuestsSchema = z
  .object({
    mode: z.literal("area"),
    areaName: z.string().trim().max(100).optional(),
    scope: z.enum(["map", "city", "metro", "nearby"]).optional(),
    quickPick: z.enum(quickPicks).optional(),
    preferences: preferencesSchema,
    boldness: boldnessSchema,
    localContext: localContextSchema,
    tasteSummary: tasteSummarySchema.optional(),
    candidates: z.array(candidatePlaceSchema).min(1).max(30),
  })
  .superRefine((val, ctx) => uniqueCandidatePids(val.candidates, ctx));

const spotQuestsSchema = z
  .object({
    mode: z.literal("spot"),
    expandedFromTapMeters: z.number().finite().min(0).max(50_000).optional(),
    preferences: preferencesSchema,
    boldness: boldnessSchema,
    localContext: localContextSchema,
    tasteSummary: tasteSummarySchema.optional(),
    candidates: z.array(candidatePlaceSchema).min(1).max(15),
  })
  .superRefine((val, ctx) => uniqueCandidatePids(val.candidates, ctx));

const liveDropSchema = z
  .object({
    mode: z.literal("liveDrop"),
    latitude: z.number().finite().min(-90).max(90),
    longitude: z.number().finite().min(-180).max(180),
    preferences: preferencesSchema,
    boldness: boldnessSchema,
    localContext: localContextSchema,
    tasteSummary: tasteSummarySchema.optional(),
    candidates: z.array(candidatePlaceSchema).min(1).max(15),
  })
  .superRefine((val, ctx) => uniqueCandidatePids(val.candidates, ctx));

export const generateQuestsRequestSchema = z.discriminatedUnion("mode", [
  planArchetypesSchema,
  areaQuestsSchema,
  spotQuestsSchema,
  liveDropSchema,
]);

export type ValidationResult =
  | { ok: true; data: GenerateQuestsRequest }
  | { ok: false; error: string };

/** Validate raw callable payload before touching safety limits or LLM providers. */
export function validateGenerateQuestsRequest(
  raw: unknown,
): ValidationResult {
  const parsed = generateQuestsRequestSchema.safeParse(raw);
  if (!parsed.success) {
    const issue = parsed.error.issues[0];
    const path = issue?.path?.length ? `${issue.path.join(".")}: ` : "";
    return {
      ok: false,
      error: `${path}${issue?.message ?? "Invalid request payload."}`,
    };
  }
  return { ok: true, data: parsed.data };
}
