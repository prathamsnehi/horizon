import { getApps, initializeApp, App } from "firebase-admin/app";
import { getFirestore, Firestore, FieldValue } from "firebase-admin/firestore";
import { withinTimeout } from "../utils/timeout";

/**
 * Initialize the Admin SDK once at module load. We capture the App instance
 * explicitly and pass it to `getFirestore(app)` so firebase-admin 13 never
 * trips on default-app resolution.
 */
const app: App = getApps().length ? getApps()[0]! : initializeApp();
let db: Firestore | null = null;

export function getDb(): Firestore {
  if (!db) {
    db = getFirestore(app);
  }
  return db;
}

// ------------------------------
// End-to-end generation samples (generation_samples)
// ------------------------------
// De-identified operational telemetry: sanitized structural counts, latency,
// provider/model routing, token usage, cost estimate, fallback reason, and mode.
// NEVER stores UIDs, MapKit candidate names/coordinates/domains, or free-text
// user context (Apple Attachment 6 + privacy invariant).

const GENERATION_SAMPLES_COLLECTION = "generation_samples";

/**
 * Persist one sanitized trace document. Awaited at request end with a 2-second
 * budget and never throws so observability never breaks a live request.
 */
export async function saveGenerationSample(
  doc: Record<string, unknown>,
): Promise<void> {
  try {
    const safe = JSON.parse(JSON.stringify(doc));
    await withinTimeout(
      getDb().collection(GENERATION_SAMPLES_COLLECTION).add(safe),
      2000,
    );
  } catch {
    console.warn("[saveGenerationSample] persistence unavailable");
  }
}

// ------------------------------
// Marketing-site metrics (site_metrics)
// ------------------------------
// One document per UTC day holding nothing but counters. No UID, IP, cookie,
// or per-visitor record. Preserved 100% intact for `trackEvent`.

export type SiteEvent = "view" | "visit" | "download";

export interface SiteEventContext {
  /** Bare referrer hostname ("twitter.com") or "direct". Already sanitized. */
  referrer?: string;
  /** Coarse form factor bucket. */
  device?: "mobile" | "desktop";
}

const EVENT_FIELD: Record<SiteEvent, string> = {
  view: "pageviews",
  visit: "visits",
  download: "downloadClicks",
};

/** Bump today's counters for one site event. */
export async function recordSiteEvent(
  event: SiteEvent,
  ctx: SiteEventContext = {},
): Promise<void> {
  const day = new Date().toISOString().slice(0, 10); // YYYY-MM-DD (UTC)
  const update: Record<string, unknown> = {
    date: day,
    [EVENT_FIELD[event]]: FieldValue.increment(1),
  };
  if (event === "visit") {
    if (ctx.referrer) {
      update[`referrers.${ctx.referrer.replace(/\./g, "_")}`] =
        FieldValue.increment(1);
    }
    if (ctx.device) update[`devices.${ctx.device}`] = FieldValue.increment(1);
  }
  await getDb().collection("site_metrics").doc(day).set(update, { merge: true });
}
