import { BoldnessTier, UnlockScale } from "../types";

export const MIN_UNLOCK_RADIUS_METERS = 110;
export const MAX_UNLOCK_RADIUS_METERS = 3000;
const FALLBACK_DENSITY_RADIUS_METERS = 250;

const SCALE_MULTIPLIER: Record<UnlockScale, number> = {
  micro: 0.75,
  neighborhood: 1.0,
  landmark: 1.35,
};

const ADVENTUROUS_BONUS = 1.2;

/**
 * Deterministically compute the fog-unlock radius in meters from the candidate's
 * MapKit local POI density radius, the Sidequest's unlock scale, and a slight
 * reward multiplier for `adventurous` outings. Clamped to [110, 3000] and
 * rounded to the nearest 10 meters.
 */
export function computeUnlockRadiusMeters(
  localDensityRadiusMeters: number,
  unlockScale: UnlockScale,
  boldnessTier: BoldnessTier,
): number {
  const baseDensity =
    Number.isFinite(localDensityRadiusMeters) && localDensityRadiusMeters > 0
      ? localDensityRadiusMeters
      : FALLBACK_DENSITY_RADIUS_METERS;

  const scaleFactor = SCALE_MULTIPLIER[unlockScale];
  const boldnessFactor = boldnessTier === "adventurous" ? ADVENTUROUS_BONUS : 1.0;

  const raw = baseDensity * scaleFactor * boldnessFactor;
  const rounded = Math.round(raw / 10) * 10;
  return Math.min(
    MAX_UNLOCK_RADIUS_METERS,
    Math.max(MIN_UNLOCK_RADIUS_METERS, rounded),
  );
}
