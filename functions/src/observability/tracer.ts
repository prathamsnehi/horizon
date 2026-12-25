/**
 * Request-scoped de-identified tracing for `generation_samples`.
 *
 * Uses `AsyncLocalStorage` so deep service/LLM stages record sanitized spans
 * into the active request without threading a tracer parameter. No-op outside
 * `runTrace`.
 *
 * Privacy & Apple Attachment 6: records ONLY sanitized counts, latency,
 * provider/model routing, token usage, cost estimates, fallback reasons, and
 * mode — never UIDs, MapKit candidate payloads, or free-text user input.
 */
import { AsyncLocalStorage } from "node:async_hooks";
import { randomUUID } from "node:crypto";
import { saveGenerationSample } from "../integrations/firestore";
import { sanitizeErrorCode } from "./sanitize";

export type TraceType = "planArchetypes" | "area" | "spot" | "liveDrop";
export type TraceOutcome = "success" | "error" | "rate_limited" | "invalid";

export interface TraceSpan {
  seq: number;
  stage: string;
  offsetMs: number;
  latencyMs: number;
  meta?: Record<string, unknown>;
}

export interface TraceContext {
  traceId: string;
  type: TraceType;
  startMs: number;
  spans: TraceSpan[];
  outcome?: TraceOutcome;
  error?: string;
  meta?: Record<string, unknown>;
  _seq: number;
}

export interface TraceInit {
  type: TraceType;
}

const als = new AsyncLocalStorage<TraceContext>();

export function currentTrace(): TraceContext | undefined {
  return als.getStore();
}

export function setTraceField(
  patch: Partial<Pick<TraceContext, "outcome" | "error" | "meta">>,
): void {
  const ctx = als.getStore();
  if (!ctx) return;
  if (patch.outcome !== undefined) ctx.outcome = patch.outcome;
  if (patch.error !== undefined) ctx.error = sanitizeErrorCode(patch.error);
  if (patch.meta !== undefined) {
    ctx.meta = { ...(ctx.meta ?? {}), ...patch.meta };
  }
}

export function recordSpan(
  stage: string,
  fields: {
    meta?: Record<string, unknown>;
    latencyMs?: number;
    startMs?: number;
  } = {},
): void {
  const ctx = als.getStore();
  if (!ctx) return;
  const now = Date.now();
  const latencyMs = fields.latencyMs ?? 0;
  const startMs = fields.startMs ?? now - latencyMs;
  ctx.spans.push({
    seq: ++ctx._seq,
    stage,
    offsetMs: startMs - ctx.startMs,
    latencyMs,
    meta: fields.meta,
  });
}

export async function span<T>(
  stage: string,
  fn: () => Promise<T>,
  opts: {
    onResult?: (result: T) => Record<string, unknown> | undefined;
  } = {},
): Promise<T> {
  const ctx = als.getStore();
  if (!ctx) return fn();

  const startMs = Date.now();
  try {
    const result = await fn();
    recordSpan(stage, {
      startMs,
      latencyMs: Date.now() - startMs,
      meta: opts.onResult ? opts.onResult(result) : undefined,
    });
    return result;
  } catch (err) {
    recordSpan(stage, {
      startMs,
      latencyMs: Date.now() - startMs,
      meta: { ok: false, error: sanitizeErrorCode(err) },
    });
    throw err;
  }
}

export async function runTrace<T>(
  init: TraceInit,
  fn: () => Promise<T>,
): Promise<T> {
  const ctx: TraceContext = {
    traceId: randomUUID(),
    type: init.type,
    startMs: Date.now(),
    spans: [],
    _seq: 0,
  };

  try {
    const result = await als.run(ctx, fn);
    if (!ctx.outcome) ctx.outcome = "success";
    return result;
  } catch (err) {
    if (!ctx.outcome) ctx.outcome = "error";
    if (!ctx.error) ctx.error = sanitizeErrorCode(err);
    throw err;
  } finally {
    await saveGenerationSample({
      traceId: ctx.traceId,
      type: ctx.type,
      startedAt: ctx.startMs,
      totalLatencyMs: Date.now() - ctx.startMs,
      outcome: ctx.outcome ?? "success",
      error: ctx.error,
      meta: ctx.meta,
      spans: ctx.spans,
    });
  }
}
