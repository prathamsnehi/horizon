import { z } from "zod";

/**
 * Flat Zod v4 LLM structured-output schemas (strictly zero unions inside LLM
 * output so strict JSON Schema compilation works cleanly across TokenRouter
 * and Google Vertex AI).
 */

const boldnessTierEnum = z.enum(["chill", "spontaneous", "adventurous"]);
const unlockScaleEnum = z.enum(["micro", "neighborhood", "landmark"]);

/** Live Mini-Scout (`mode: "planArchetypes"`). */
export const planArchetypesOutputSchema = z.object({
  archetypes: z.array(
    z.object({
      query: z.string(),
      targetTier: boldnessTierEnum,
    }),
  ),
});

/** Area & Spot Taste-Curator (`mode: "area" | "spot"`). */
export const curatedSidequestsOutputSchema = z.object({
  sidequests: z.array(
    z.object({
      pid: z.string(),
      title: z.string(),
      actionDescription: z.string(),
      whyHere: z.string(),
      boldnessTier: boldnessTierEnum,
      boldnessScore: z.number().int(),
      discoveryKind: z.enum(["iconic", "personal"]),
      unlockScale: unlockScaleEnum,
      estimatedActivityMinutes: z.number().int(),
      categories: z.array(z.string()),
    }),
  ),
});

/** Daily Timed Live Drop (`mode: "liveDrop"`). */
export const liveDropOutputSchema = z.object({
  sidequests: z.array(
    z.object({
      pid: z.string(),
      title: z.string(),
      actionDescription: z.string(),
      whyHere: z.string(),
      boldnessTier: boldnessTierEnum,
      boldnessScore: z.number().int(),
      unlockScale: unlockScaleEnum,
      estimatedActivityMinutes: z.number().int(),
      categories: z.array(z.string()),
      liveReason: z.string(),
      ttlHours: z.number().int(),
    }),
  ),
});
