/**
 * Mirrors of the backend's observability shapes. These MUST stay in step with
 * `functions/src/observability/tracer.ts` and `functions/src/llm/types.ts` —
 * they describe documents another process writes, so drift here shows up as a
 * silently empty dashboard rather than a type error.
 */

export const MODES = ["planArchetypes", "area", "spot", "liveDrop"] as const;
export type TraceType = typeof MODES[number];
export type TraceOutcome = "success" | "error" | "rate_limited" | "invalid";

/** One attempt in the LLM router's failover chain (`meta.attemptLog`). */
export interface RoutingAttempt {
  provider: string;
  model: string;
  ok: boolean;
  latencyMs: number;
  error?: string;
  usage?: { inputTokens?: number; outputTokens?: number; totalTokens?: number };
  estimatedCostUsd?: number;
}

export interface TraceSpan {
  seq: number;
  stage: string;
  /** Start, relative to the trace start. */
  offsetMs: number;
  latencyMs: number;
  // Older traces may include payloads that current functions never write.
  input?: unknown;
  output?: unknown;
  meta?: Record<string, unknown>;
}

/** One `generation_samples` document. Anonymous by construction — no uid. */
export interface GenerationSample {
  /** Firestore document id, attached on read (not a stored field). */
  id: string;
  traceId: string;
  type: TraceType | "curated" | "described" | "pregen";
  /** Epoch ms. */
  startedAt: number;
  totalLatencyMs: number;
  outcome: TraceOutcome;
  error?: string;
  spans: TraceSpan[];
  meta?: Record<string, unknown>;
  result?: unknown;
}

// ---------------------------------------------------------------------------
// Narrowing helpers for the loosely-typed span payloads.
//
// `input`/`output`/`meta` are `unknown` on the wire because each stage stores a
// different shape. Rather than casting at every call site, these read one field
// defensively — a sample written by an older backend simply yields undefined.
// ---------------------------------------------------------------------------

function record(value: unknown): Record<string, unknown> | undefined {
  return value && typeof value === "object" && !Array.isArray(value)
    ? (value as Record<string, unknown>)
    : undefined;
}

export function spanMetaBool(span: TraceSpan, key: string): boolean | undefined {
  const value = record(span.meta)?.[key];
  return typeof value === "boolean" ? value : undefined;
}

export function spanMetaString(span: TraceSpan, key: string): string | undefined {
  const value = record(span.meta)?.[key];
  return typeof value === "string" ? value : undefined;
}

export function spanAttemptLog(span: TraceSpan): RoutingAttempt[] {
  const value = record(span.meta)?.attemptLog;
  return Array.isArray(value) ? (value as RoutingAttempt[]) : [];
}

const currentStages = MODES.map((mode) => `llm.${mode}`);
export const TIMED_STAGES = ["safety.limit", "weather.fetch", ...currentStages];
// Retain cost and routing history when a window spans a backend rollout.
export const LLM_STAGES = [...currentStages, "scout", "writer", "generic", "planner"];
