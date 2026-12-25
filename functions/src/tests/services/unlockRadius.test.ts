import {
  computeUnlockRadiusMeters,
  MAX_UNLOCK_RADIUS_METERS,
  MIN_UNLOCK_RADIUS_METERS,
} from "../../services/unlockRadius";

describe("computeUnlockRadiusMeters", () => {
  it("applies scale multipliers cleanly and rounds to nearest 10m", () => {
    expect(computeUnlockRadiusMeters(200, "micro", "chill")).toBe(150);
    expect(computeUnlockRadiusMeters(200, "neighborhood", "spontaneous")).toBe(200);
    expect(computeUnlockRadiusMeters(200, "landmark", "chill")).toBe(270);
  });

  it("applies the 1.2x adventurous bonus", () => {
    // 300 * 1.35 * 1.2 = 486 -> 490
    expect(computeUnlockRadiusMeters(300, "landmark", "adventurous")).toBe(490);
    // 250 * 1.0 * 1.2 = 300
    expect(computeUnlockRadiusMeters(250, "neighborhood", "adventurous")).toBe(300);
  });

  it("clamps dense urban cores to 110m minimum", () => {
    expect(computeUnlockRadiusMeters(110, "micro", "chill")).toBe(
      MIN_UNLOCK_RADIUS_METERS,
    );
    expect(computeUnlockRadiusMeters(50, "micro", "chill")).toBe(
      MIN_UNLOCK_RADIUS_METERS,
    );
  });

  it("clamps sparse rural areas to 3000m maximum", () => {
    expect(computeUnlockRadiusMeters(2600, "landmark", "adventurous")).toBe(
      MAX_UNLOCK_RADIUS_METERS,
    );
    expect(computeUnlockRadiusMeters(4500, "neighborhood", "chill")).toBe(
      MAX_UNLOCK_RADIUS_METERS,
    );
  });

  it("handles non-finite or non-positive inputs safely", () => {
    expect(computeUnlockRadiusMeters(Number.NaN, "neighborhood", "chill")).toBe(250);
    expect(computeUnlockRadiusMeters(0, "neighborhood", "chill")).toBe(250);
  });
});
