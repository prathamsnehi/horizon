import { defineSecret } from "firebase-functions/params";

// --------
// Secrets:
// --------

/** TokenRouter API key for primary LLM inference (openai/gpt-6-luna). */
export const tokenrouterApiKey = defineSecret("TOKENROUTER_API_KEY");

/**
 * Comma-separated Firebase Auth UIDs exempt from daily/burst safety limits
 * (developer accounts testing freely). Stored in Secret Manager; unset
 * resolves to "" so nobody is exempt by default.
 */
export const rateLimitExemptUids = defineSecret("RATE_LIMIT_EXEMPT_UIDS");

// ----------------
// Function runtime:
// ----------------

export const FUNCTIONS_REGION = "us-central1";
export const GENERATE_QUESTS_MAX_INSTANCES = 10;
export const GENERATE_QUESTS_TIMEOUT_SECONDS = 45;
export const GENERATE_QUESTS_MEMORY = "512MiB" as const;

// ------------
// LLM routing:
// ------------

export type LlmProviderId = "tokenrouter" | "vertex";

/**
 * Flip this single constant to swap primary/fallback order between
 * TokenRouter (openai/gpt-6-luna) and Google Vertex AI (gemini-3.1-flash-lite).
 */
export const PRIMARY_LLM_PROVIDER: LlmProviderId = "tokenrouter";

export const LUNA_MODEL = "openai/gpt-6-luna";
export const VERTEX_MODEL = "gemini-3.1-flash-lite";
export const VERTEX_LOCATION = "global";
export const DEFAULT_GCP_PROJECT = "horizon-sidequests";

// -------------
// Safety limits:
// -------------

/** Generous per-UID UTC-day cap for area, spot, and liveDrop curations. */
export const DAILY_SAFETY_LIMIT_GENERATIONS = 35;

/** Generous per-UID UTC-day cap for lightweight planArchetypes Mini-Scout calls. */
export const DAILY_SAFETY_LIMIT_ARCHETYPES = 70;

/** Lightweight per-instance sliding burst window to stop tight retry loops. */
export const BURST_WINDOW_MS = 10_000;
export const BURST_MAX_REQUESTS = 8;
