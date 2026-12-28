# Horizon operations

The Firebase project is `horizon-sidequests`. The committed client configurations identify that project. Keep secret values and exemption UIDs out of the repo. This guide describes the checked-in configuration. Verify live state separately.

## Generation

[Functions exports](../functions/src/index.ts) are `generateQuests` and `trackEvent`. See the [callable contract](api-contracts.md) and [configuration](../functions/src/config.ts). Enable anonymous Auth for the iOS client. App Check is disabled during development and remains a [release blocker](todo.md).

Provision `TOKENROUTER_API_KEY` and `RATE_LIMIT_EXEMPT_UIDS` in Secret Manager before deployment. The latter is a comma-separated list of developer Firebase Auth UIDs. Empty means no exemptions. The exemption bypasses burst and daily limits. Vertex AI uses application default credentials. Declare new secrets with `defineSecret` and bind them in every consuming controller. After an authorized secret change, redeploy those functions to pick up the new version.

- The per-instance burst guard and daily counters protect model calls. Each `safety_counters/{uid}_{YYYY-MM-DD}` record contains both scopes. The increment is atomic but the preceding limit check is a separate read. Verify TTL on `expireAt` before relying on cleanup.
- The [delete-user-data extension](../extensions/delete-user-data.env) targets a historical collection. It does not delete date-suffixed safety counters. In-app reset keeps the anonymous Auth identity. Verify retention and legacy data before modifying the extension.
- Weather uses coarse 0.1° cells and a 30-minute cache. Weather failure should leave Live Drops usable.

## Admin access

Run the [hosting checks](../README.md#development) and open `http://localhost:5174/admin`. Local admin reads live data. Verify signed-out, denied, authorized, loading and error states with appropriate accounts.

1. Enable Google sign-in and authorize the intended domains. The denied screen displays the operator UID.
2. With explicit authorization, grant access by creating `admins/{uid}` in Firestore. Remove that document to revoke. [The admin script](../functions/scripts/add-admin.js) supports listing, granting and revoking with application default credentials and `GOOGLE_CLOUD_PROJECT=horizon-sidequests`.
3. [Rules](../firestore/firestore.rules) restrict reads to admins except checking one's own membership. Verify [indexes](../firestore/firestore.indexes.json) for type or outcome plus descending start time. Never relax rules to diagnose the UI.
4. Check browser key restrictions for usehorizon.app, horizon-sidequests.web.app, horizon-sidequests.firebaseapp.com and localhost:5174. Limit the key to required Firebase services such as Identity Toolkit, Token Service, Firestore and Firebase Installations. Retest sign-in, sign-out, membership and queries after changes.

## Observability

The [tracer](../functions/src/observability/tracer.ts) writes best-effort generation_samples with a two-second write budget. Inspect [sanitization](../functions/src/observability/sanitize.ts) and [dashboard types](../hosting/src/types.ts) together. Never log identities, free text, prompts, venue details or precise locations in traces.

The dashboard reads up to 300 recent samples per window. Logs paginate by document cursor. Filter by mode or outcome and open a detail to check stage latency and the provider attempt chain. Cost totals use reported estimates, including priced failed attempts. Unknown prices and truncated windows make totals incomplete. Compare with provider billing before drawing cost conclusions.

The public site sends aggregate events through the same-origin /api/track rewrite. The dashboard also reads 30 days of site_metrics. Keep Firebase imports confined to lazy admin modules.

## Release

Review the [release checklist](todo.md) and [workflows](../.github/workflows/). Main branch changes to functions or hosting can deploy the corresponding service. firebase.json affects both, and .firebaserc affects functions. Hosting PRs can produce preview channels. Verify service-account permissions, workflow results and separate Firestore rules, index and extension deployment status. The functions workflow uses forced deployment, so review changes to exported names before merge.
