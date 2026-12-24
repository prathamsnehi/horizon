import { FieldValue, Timestamp } from "firebase-admin/firestore";
import {
  BURST_MAX_REQUESTS,
  BURST_WINDOW_MS,
  DAILY_SAFETY_LIMIT_ARCHETYPES,
  DAILY_SAFETY_LIMIT_GENERATIONS,
  rateLimitExemptUids,
} from "../config";
import { GenerationMode } from "../types";
import { getDb } from "./firestore";

const SAFETY_COUNTERS_COLLECTION = "safety_counters";
const MAX_BURST_TRACKED_UIDS = 2_000;

export type SafetyScope = "generations" | "archetypes";

export interface SafetyLimitResult {
  allowed: boolean;
  exempt?: boolean;
  scope: SafetyScope;
  reason?: "burst_limit" | "daily_safety_limit";
  retryAt?: string;
}

const burstTimestampsByUid = new Map<string, number[]>();

/**
 * Developer exemption check via Secret Manager (`RATE_LIMIT_EXEMPT_UIDS`).
 * Fails closed: if the secret cannot be read, nobody is exempt.
 */
export function isSafetyLimitExempt(uid: string): boolean {
  try {
    return rateLimitExemptUids
      .value()
      .split(",")
      .map((entry) => entry.trim())
      .filter(Boolean)
      .includes(uid);
  } catch {
    return false;
  }
}

export function scopeForMode(mode: GenerationMode): SafetyScope {
  return mode === "planArchetypes" ? "archetypes" : "generations";
}

function dailyLimitForScope(scope: SafetyScope): number {
  return scope === "archetypes"
    ? DAILY_SAFETY_LIMIT_ARCHETYPES
    : DAILY_SAFETY_LIMIT_GENERATIONS;
}

function utcDayKey(nowMs: number): string {
  return new Date(nowMs).toISOString().slice(0, 10); // YYYY-MM-DD (UTC)
}

function nextUtcMidnightMs(nowMs: number): number {
  const d = new Date(nowMs);
  return Date.UTC(d.getUTCFullYear(), d.getUTCMonth(), d.getUTCDate() + 1);
}

/** Lightweight per-instance sliding burst guard. */
function checkBurst(
  uid: string,
  nowMs: number,
): { allowed: true } | { allowed: false; retryAt: string } {
  const cutoff = nowMs - BURST_WINDOW_MS;
  const recent = (burstTimestampsByUid.get(uid) ?? []).filter((ts) => ts > cutoff);

  if (recent.length >= BURST_MAX_REQUESTS) {
    burstTimestampsByUid.set(uid, recent);
    const oldest = recent[0]!;
    return {
      allowed: false,
      retryAt: new Date(oldest + BURST_WINDOW_MS).toISOString(),
    };
  }

  recent.push(nowMs);
  if (burstTimestampsByUid.size >= MAX_BURST_TRACKED_UIDS && !burstTimestampsByUid.has(uid)) {
    const oldestKey = burstTimestampsByUid.keys().next().value;
    if (oldestKey !== undefined) burstTimestampsByUid.delete(oldestKey);
  }
  burstTimestampsByUid.set(uid, recent);
  return { allowed: true };
}

/**
 * Enforce generous abuse-prevention safety limits:
 * 1. Honor developer exemptions via `RATE_LIMIT_EXEMPT_UIDS`.
 * 2. Check lightweight in-memory per-instance burst guard.
 * 3. Check & atomically increment `safety_counters/{uid}_{YYYY-MM-DD}` using
 *    `FieldValue.increment(1)` (zero transactions, zero hot-doc locks).
 */
export async function checkAndConsumeSafetyLimit(
  uid: string,
  mode: GenerationMode,
  nowMs: number = Date.now(),
): Promise<SafetyLimitResult> {
  const scope = scopeForMode(mode);

  if (isSafetyLimitExempt(uid)) {
    return { allowed: true, exempt: true, scope };
  }

  const burst = checkBurst(uid, nowMs);
  if (!burst.allowed) {
    return {
      allowed: false,
      scope,
      reason: "burst_limit",
      retryAt: burst.retryAt,
    };
  }

  const day = utcDayKey(nowMs);
  const limit = dailyLimitForScope(scope);
  const docId = `${uid}_${day}`;
  const ref = getDb().collection(SAFETY_COUNTERS_COLLECTION).doc(docId);

  const snap = await ref.get();
  const currentCount = Number(snap.exists ? snap.data()?.[scope] ?? 0 : 0);
  if (currentCount >= limit) {
    return {
      allowed: false,
      scope,
      reason: "daily_safety_limit",
      retryAt: new Date(nextUtcMidnightMs(nowMs)).toISOString(),
    };
  }

  const expireAtMs = nextUtcMidnightMs(nowMs) + 24 * 60 * 60 * 1000;
  await ref.set(
    {
      date: day,
      [scope]: FieldValue.increment(1),
      expireAt: Timestamp.fromMillis(expireAtMs),
    },
    { merge: true },
  );

  return { allowed: true, scope };
}

export function resetBurstGuardForTesting(): void {
  burstTimestampsByUid.clear();
}
