import { memoryFirestore, mockIncrement } from "../helpers/memoryFirestore";

let mockDb = memoryFirestore();
let exemptSecretValue = "";
let throwSecretError = false;

jest.mock("../../integrations/firestore", () => ({
  getDb: () => mockDb,
}));

jest.mock("firebase-admin/firestore", () => ({
  FieldValue: {
    increment: (n: number) => mockIncrement(n),
  },
  Timestamp: {
    fromMillis: (ms: number) => ({ toMillis: () => ms }),
  },
}));

jest.mock("../../config", () => ({
  ...jest.requireActual("../../config"),
  rateLimitExemptUids: {
    value: () => {
      if (throwSecretError) throw new Error("secret_unavailable");
      return exemptSecretValue;
    },
  },
}));

import {
  BURST_MAX_REQUESTS,
  DAILY_SAFETY_LIMIT_ARCHETYPES,
  DAILY_SAFETY_LIMIT_GENERATIONS,
} from "../../config";
import {
  checkAndConsumeSafetyLimit,
  isSafetyLimitExempt,
  resetBurstGuardForTesting,
} from "../../integrations/safetyLimits";

describe("safetyLimits", () => {
  beforeEach(() => {
    mockDb = memoryFirestore();
    exemptSecretValue = "";
    throwSecretError = false;
    resetBurstGuardForTesting();
  });

  it("increments atomic daily counter on safety_counters/{uid}_{YYYY-MM-DD}", async () => {
    const now = Date.UTC(2026, 5, 15, 12, 0, 0);
    const res = await checkAndConsumeSafetyLimit("user_1", "area", now);
    expect(res).toEqual({ allowed: true, scope: "generations" });

    const doc = mockDb.documents.get("safety_counters/user_1_2026-06-15");
    expect(doc?.generations).toBe(1);
    expect(doc?.date).toBe("2026-06-15");
  });

  it("enforces separate generous daily caps for generations (35) and archetypes (70)", async () => {
    const now = Date.UTC(2026, 5, 15, 12, 0, 0);
    mockDb.documents.set("safety_counters/user_cap_2026-06-15", {
      generations: DAILY_SAFETY_LIMIT_GENERATIONS,
      archetypes: DAILY_SAFETY_LIMIT_ARCHETYPES - 1,
    });

    const genDenied = await checkAndConsumeSafetyLimit("user_cap", "area", now);
    expect(genDenied.allowed).toBe(false);
    expect(genDenied.reason).toBe("daily_safety_limit");
    expect(genDenied.retryAt).toBe("2026-06-16T00:00:00.000Z");

    // Archetypes still has headroom!
    const archAllowed = await checkAndConsumeSafetyLimit(
      "user_cap",
      "planArchetypes",
      now,
    );
    expect(archAllowed.allowed).toBe(true);
    expect(archAllowed.scope).toBe("archetypes");

    const archDenied = await checkAndConsumeSafetyLimit(
      "user_cap",
      "planArchetypes",
      now + 100,
    );
    expect(archDenied.allowed).toBe(false);
    expect(archDenied.reason).toBe("daily_safety_limit");
  });

  it("triggers lightweight in-memory burst guard on rapid requests", async () => {
    const now = Date.UTC(2026, 5, 15, 12, 0, 0);
    for (let i = 0; i < BURST_MAX_REQUESTS; i++) {
      const r = await checkAndConsumeSafetyLimit("burst_user", "spot", now + i * 100);
      expect(r.allowed).toBe(true);
    }

    const blocked = await checkAndConsumeSafetyLimit("burst_user", "spot", now + 1000);
    expect(blocked.allowed).toBe(false);
    expect(blocked.reason).toBe("burst_limit");
    expect(blocked.retryAt).toBeDefined();
  });

  it("honors RATE_LIMIT_EXEMPT_UIDS and fails closed when secret cannot be read", async () => {
    exemptSecretValue = "dev_uid_1, dev_uid_2";
    expect(isSafetyLimitExempt("dev_uid_2")).toBe(true);
    expect(isSafetyLimitExempt("regular_user")).toBe(false);

    const now = Date.UTC(2026, 5, 15, 12, 0, 0);
    const res = await checkAndConsumeSafetyLimit("dev_uid_1", "area", now);
    expect(res).toEqual({ allowed: true, exempt: true, scope: "generations" });
    expect(mockDb.documents.size).toBe(0);

    throwSecretError = true;
    expect(isSafetyLimitExempt("dev_uid_1")).toBe(false);
  });
});
