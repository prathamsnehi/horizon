import { generateText, Output } from "ai";
import { z } from "zod";
import { PRIMARY_LLM_PROVIDER } from "../config";
import { recordSpan } from "../observability/tracer";
import {
  circuitRetryAtMs,
  DEFAULT_CIRCUIT_COOLDOWN_MS,
  isCircuitOpen,
  parseRetryAfterMs,
  recordCircuitSuccess,
  tripCircuit,
} from "./circuitBreaker";
import {
  COMPLETION_TOKEN_CAP,
  modelIdFor,
  providerOptions,
  providerOrder,
  resolveModel,
} from "./client";
import {
  LlmStage,
  ProviderId,
  RoutingAttempt,
  RoutingResult,
  TokenUsage,
} from "./types";

export const ATTEMPT_TIMEOUT_MS = 10_000;
export const GENERATION_TIMEOUT_MS = 28_000;

export class GenerationUnavailable extends Error {
  constructor(
    public readonly reason: string,
    public readonly retryAtMs: number = Date.now() + DEFAULT_CIRCUIT_COOLDOWN_MS,
  ) {
    super("Generation is temporarily unavailable. Please try again shortly.");
    this.name = "GenerationUnavailable";
  }
}

export interface ClassifiedError {
  transient: boolean;
  status?: number;
  code: string;
  headers?: Record<string, string>;
}

/**
 * Classify LLM failures:
 * - Transient (trips circuit breaker & fails over): 429, 5xx, network, timeout.
 * - Non-transient (fails fast, no failover): 400/auth/schema/validation errors.
 */
export function classifyProviderError(error: unknown): ClassifiedError {
  const e = error as {
    statusCode?: number;
    status?: number;
    name?: string;
    responseHeaders?: Record<string, string>;
    cause?: { name?: string; code?: string };
    message?: string;
  };
  const status = e?.statusCode ?? e?.status;
  const name = e?.name ?? "Error";
  const invalidOutput = /NoObjectGenerated|TypeValidation|JSONParse|ValidationError/.test(
    name,
  );
  const networkOrTimeout =
    /Abort|Timeout/.test(name) ||
    /Abort|Timeout/.test(e?.cause?.name ?? "") ||
    /^(ECONNRESET|ECONNREFUSED|ETIMEDOUT|ENOTFOUND|EAI_AGAIN|UND_ERR_CONNECT_TIMEOUT)$/.test(
      e?.cause?.code ?? "",
    ) ||
    (name === "TypeError" && e?.message === "fetch failed") ||
    (name === "AI_APICallError" && status == null);

  const transient =
    !invalidOutput &&
    (status === 429 ||
      (status != null && status >= 500 && status < 600) ||
      networkOrTimeout);

  const code =
    status != null
      ? `provider_http_${status}`
      : invalidOutput
        ? "invalid_output"
        : networkOrTimeout
          ? "provider_network_or_timeout"
          : "provider_error";

  return { transient, status, code, headers: e?.responseHeaders };
}

function sanitizeUsage(value: TokenUsage | undefined): TokenUsage | undefined {
  if (!value) return undefined;
  const usage: TokenUsage = {};
  for (const key of ["inputTokens", "outputTokens", "totalTokens"] as const) {
    const count = value[key];
    if (typeof count === "number" && Number.isFinite(count) && count >= 0) {
      usage[key] = count;
    }
  }
  return Object.keys(usage).length ? usage : undefined;
}

/** Approximate USD cost per 1M tokens [input, output] for operational tracking. */
function estimateCostUsd(
  provider: ProviderId,
  usage: TokenUsage | undefined,
): number | undefined {
  if (usage?.inputTokens == null || usage.outputTokens == null) return undefined;
  const rates = provider === "tokenrouter" ? [0.10, 0.50] : [0.075, 0.30];
  return (usage.inputTokens * rates[0] + usage.outputTokens * rates[1]) / 1_000_000;
}

export interface RoutingOptions<T> {
  schema: z.ZodType<T>;
  prompt: string;
  maxOutputTokens?: number;
  temperature?: number;
  primaryProvider?: ProviderId;
  attemptTimeoutMs?: number;
  deadlineMs?: number;
}

/**
 * Primary -> secondary structured output gateway backed by an in-memory
 * per-instance circuit breaker. SDK retries stay disabled (`maxRetries: 0`).
 */
export async function generateStructured<T>(
  stage: LlmStage,
  options: RoutingOptions<T>,
): Promise<RoutingResult<T>> {
  const started = Date.now();
  const deadlineMs = options.deadlineMs ?? started + GENERATION_TIMEOUT_MS;
  const attemptTimeoutMs = options.attemptTimeoutMs ?? ATTEMPT_TIMEOUT_MS;
  const providers = providerOrder(options.primaryProvider ?? PRIMARY_LLM_PROVIDER);

  const attemptLog: RoutingAttempt[] = [];
  let fallbackReason: string | undefined;
  let lastReason = "provider_unavailable";
  let earliestRetryAt: number | undefined;

  try {
    for (const provider of providers) {
      const now = Date.now();
      if (now >= deadlineMs) {
        throw new GenerationUnavailable("generation_deadline", now + DEFAULT_CIRCUIT_COOLDOWN_MS);
      }

      if (isCircuitOpen(provider, now)) {
        fallbackReason ??= `${provider}_circuit_open`;
        lastReason = `${provider}_circuit_open`;
        earliestRetryAt = Math.min(earliestRetryAt ?? Infinity, circuitRetryAtMs(provider));
        continue;
      }

      const model = modelIdFor(provider);
      const callStart = Date.now();
      const timeoutMs = Math.min(attemptTimeoutMs, Math.max(1, deadlineMs - callStart));

      try {
        const result = await generateText({
          model: resolveModel(provider),
          output: Output.object({ schema: options.schema }),
          prompt: options.prompt,
          maxOutputTokens: options.maxOutputTokens ?? COMPLETION_TOKEN_CAP,
          maxRetries: 0,
          abortSignal: AbortSignal.timeout(timeoutMs),
          providerOptions: providerOptions(provider),
          ...(options.temperature != null ? { temperature: options.temperature } : {}),
        });

        recordCircuitSuccess(provider);
        const usage = sanitizeUsage(result.usage);
        attemptLog.push({
          provider,
          model,
          ok: true,
          latencyMs: Date.now() - callStart,
          usage,
          estimatedCostUsd: estimateCostUsd(provider, usage),
        });

        return {
          object: result.output,
          providerUsed: provider,
          modelUsed: model,
          attempts: attemptLog.length,
          latencyMs: Date.now() - started,
          attemptLog,
          fallbackReason,
        };
      } catch (error) {
        const failure = classifyProviderError(error);
        const usage = sanitizeUsage((error as { usage?: TokenUsage })?.usage);
        attemptLog.push({
          provider,
          model,
          ok: false,
          latencyMs: Date.now() - callStart,
          error: failure.code,
          usage,
          estimatedCostUsd: estimateCostUsd(provider, usage),
        });

        if (!failure.transient) {
          throw new Error(failure.code);
        }

        const failNow = Date.now();
        const cooldownMs = parseRetryAfterMs(
          failure.headers,
          failNow,
          DEFAULT_CIRCUIT_COOLDOWN_MS,
        );
        const retryAt = tripCircuit(provider, cooldownMs, failNow);
        fallbackReason ??= failure.code;
        lastReason = failure.code;
        earliestRetryAt = Math.min(earliestRetryAt ?? Infinity, retryAt);
      }
    }

    throw new GenerationUnavailable(
      lastReason,
      earliestRetryAt ?? Date.now() + DEFAULT_CIRCUIT_COOLDOWN_MS,
    );
  } catch (error) {
    recordSpan(`llm.${stage}`, {
      startMs: started,
      latencyMs: Date.now() - started,
      meta: {
        ok: false,
        mode: stage,
        attempts: attemptLog.length,
        attemptLog,
        fallbackReason,
        error:
          error instanceof GenerationUnavailable
            ? error.reason
            : (error as Error).message,
      },
    });
    throw error;
  }
}
