import * as functions from "firebase-functions/v2";
import {
  FUNCTIONS_REGION,
  GENERATE_QUESTS_MAX_INSTANCES,
  GENERATE_QUESTS_MEMORY,
  GENERATE_QUESTS_TIMEOUT_SECONDS,
  rateLimitExemptUids,
  tokenrouterApiKey,
} from "../config";
import { checkAndConsumeSafetyLimit } from "../integrations/safetyLimits";
import { GenerationUnavailable } from "../llm";
import { sanitizeErrorCode, sanitizeRequestMeta } from "../observability/sanitize";
import { runTrace, setTraceField, span } from "../observability/tracer";
import {
  curateArea,
  curateLiveDrop,
  curateSpot,
  planArchetypes,
} from "../services/questService";
import { GenerateQuestsResponse } from "../types";
import { validateGenerateQuestsRequest } from "../utils/validation";

/** Map internal failures to safe public HttpsErrors (never leak upstream bodies/keys). */
function mapGenerationError(error: unknown): functions.https.HttpsError {
  if (error instanceof functions.https.HttpsError) {
    return error;
  }
  if (error instanceof GenerationUnavailable) {
    setTraceField({ outcome: "rate_limited", error: error.reason });
    return new functions.https.HttpsError(
      "unavailable",
      error.message,
      {
        reason: error.reason,
        retryAt: new Date(error.retryAtMs).toISOString(),
      },
    );
  }
  setTraceField({ outcome: "error", error: sanitizeErrorCode(error) });
  return new functions.https.HttpsError(
    "internal",
    "Generation failed. Please try again.",
  );
}

/**
 * `generateQuests` — unified Firebase Gen 2 callable for Horizon's
 * World-Unlock Sidequests backend.
 *
 * Modes:
 * - `planArchetypes`: Live Mini-Scout (2-6 MapKit-safe 1-3 word queries)
 * - `area`: 6-card curated mix (~2 Must-See + ~4 Personal)
 * - `spot`: 1-2 targeted Sidequests for a dim-fog tap
 * - `liveDrop`: 1-2 daily timed weather/time/mood Sidequests (3-24h TTL)
 */
export const generateQuests = functions.https.onCall(
  {
    region: FUNCTIONS_REGION,
    // TODO(pre-prod): Re-enable `enforceAppCheck: true` together with iOS App Attest
    // before launching to production (tracked in docs/todo.md).
    enforceAppCheck: false,
    maxInstances: GENERATE_QUESTS_MAX_INSTANCES,
    timeoutSeconds: GENERATE_QUESTS_TIMEOUT_SECONDS,
    memory: GENERATE_QUESTS_MEMORY,
    secrets: [tokenrouterApiKey, rateLimitExemptUids],
  },
  async (request): Promise<GenerateQuestsResponse> => {
    // 1. Require Firebase Auth; `request.auth.uid` is the sole identity.
    if (!request.auth) {
      throw new functions.https.HttpsError(
        "unauthenticated",
        "Sign in to generate Sidequests.",
      );
    }
    const uid = request.auth.uid;

    // 2. Validate full payload via Zod discriminatedUnion BEFORE safety limits or LLM.
    const validation = validateGenerateQuestsRequest(request.data);
    if (!validation.ok) {
      throw new functions.https.HttpsError(
        "invalid-argument",
        validation.error,
      );
    }
    const parsed = validation.data;

    return runTrace({ type: parsed.mode }, async () => {
      // Strictly sanitized structural counts only — zero PII or MapKit fields.
      setTraceField({ meta: sanitizeRequestMeta(parsed) });

      // 3. Atomic daily safety limit + in-memory burst guard.
      const safety = await span(
        "safety.limit",
        () =>
          checkAndConsumeSafetyLimit(uid, parsed.mode).catch(() => {
            throw new GenerationUnavailable("safety_storage_unavailable");
          }),
        {
          onResult: (r) => ({
            allowed: r.allowed,
            scope: r.scope,
            exempt: Boolean(r.exempt),
            reason: r.reason ?? null,
          }),
        },
      );

      if (!safety.allowed) {
        setTraceField({ outcome: "rate_limited", error: safety.reason });
        if (safety.reason === "burst_limit") {
          throw new functions.https.HttpsError(
            "unavailable",
            "Too many requests in a few seconds. Please pause briefly and try again.",
            {
              reason: safety.reason,
              scope: safety.scope,
              retryAt: safety.retryAt,
            },
          );
        }
        throw new functions.https.HttpsError(
          "resource-exhausted",
          "You've reached today's safety limit. Come back tomorrow.",
          {
            reason: safety.reason,
            scope: safety.scope,
            retryAt: safety.retryAt,
          },
        );
      }

      // 4. Execute mode handler.
      try {
        switch (parsed.mode) {
          case "planArchetypes":
            return await planArchetypes(parsed);
          case "area":
            return await curateArea(parsed);
          case "spot":
            return await curateSpot(parsed);
          case "liveDrop":
            return await curateLiveDrop(parsed);
        }
      } catch (error) {
        throw mapGenerationError(error);
      }
    });
  },
);
