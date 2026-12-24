import { ProviderId } from "./types";

export const DEFAULT_CIRCUIT_COOLDOWN_MS = 30_000;
const MIN_COOLDOWN_MS = 5_000;
const MAX_COOLDOWN_MS = 300_000;

const openUntilMs: Record<ProviderId, number> = {
  tokenrouter: 0,
  vertex: 0,
};

/** Parse numeric seconds or HTTP-date Retry-After header into a bounded cooldown. */
export function parseRetryAfterMs(
  headers: Record<string, string> | undefined,
  nowMs: number = Date.now(),
  defaultMs: number = DEFAULT_CIRCUIT_COOLDOWN_MS,
): number {
  const raw = headers?.["retry-after"] ?? headers?.["Retry-After"];
  if (!raw) return defaultMs;
  const seconds = Number(raw.trim());
  const parsedMs = Number.isFinite(seconds)
    ? seconds * 1000
    : Date.parse(raw) - nowMs;
  if (!Number.isFinite(parsedMs) || parsedMs <= 0) return defaultMs;
  return Math.min(MAX_COOLDOWN_MS, Math.max(MIN_COOLDOWN_MS, parsedMs));
}

export function isCircuitOpen(
  provider: ProviderId,
  nowMs: number = Date.now(),
): boolean {
  return openUntilMs[provider] > nowMs;
}

export function circuitRetryAtMs(provider: ProviderId): number {
  return openUntilMs[provider];
}

export function tripCircuit(
  provider: ProviderId,
  cooldownMs: number = DEFAULT_CIRCUIT_COOLDOWN_MS,
  nowMs: number = Date.now(),
): number {
  const until = nowMs + Math.min(MAX_COOLDOWN_MS, Math.max(MIN_COOLDOWN_MS, cooldownMs));
  openUntilMs[provider] = Math.max(openUntilMs[provider], until);
  return openUntilMs[provider];
}

export function recordCircuitSuccess(provider: ProviderId): void {
  openUntilMs[provider] = 0;
}

export function resetCircuitBreakerForTesting(): void {
  openUntilMs.tokenrouter = 0;
  openUntilMs.vertex = 0;
}
