# Functions operations

The Firebase project is `horizon-sidequests`. The committed client configurations identify that project. Keep secret values and exemption UIDs out of the repo. This guide describes the checked-in configuration. Verify live state separately.

## Generation

[Functions exports](../src/index.ts) are `generateQuests` and `trackEvent`. See the [callable contract](api-contracts.md) and [configuration](../src/config.ts). Enable anonymous Auth for the iOS client. App Check is disabled during development and remains a [release blocker](../../docs/todo.md).

Provision `TOKENROUTER_API_KEY` and `RATE_LIMIT_EXEMPT_UIDS` in Secret Manager before deployment. The latter is a comma-separated list of developer Firebase Auth UIDs. Empty means no exemptions. The exemption bypasses burst and daily limits. Vertex AI uses application default credentials. Declare new secrets with `defineSecret` and bind them in every consuming controller. After an authorized secret change, redeploy those functions to pick up the new version.

- The per-instance burst guard and daily counters protect model calls. Each `safety_counters/{uid}_{YYYY-MM-DD}` record contains both scopes. The increment is atomic but the preceding limit check is a separate read. Verify TTL on `expireAt` before relying on cleanup.
- The [delete-user-data extension](../../extensions/delete-user-data.env) targets a historical collection. It does not delete date-suffixed safety counters. In-app reset keeps the anonymous Auth identity. Verify retention and legacy data before modifying the extension.
- Weather uses coarse 0.1° cells and a 30-minute cache. Weather failure should leave Live Drops usable.

## Release

Check the [release checklist](../../docs/todo.md) and [Functions workflow](../../.github/workflows/firebase-functions-merge.yml). Changes on main under `functions/` or to `firebase.json` or `.firebaserc` can deploy Functions. The workflow forces deployment, so review exported names before merging. Verify service account permissions and workflow results. Check Firestore rules, indexes and extension deployments separately.

See [telemetry](observability.md), [admin access](../../hosting/docs/admin-dashboard.md) and [hosting deployment](../../hosting/docs/deployment.md) for related checks.
