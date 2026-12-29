# Admin dashboard

## Admin access

Run the [hosting checks](../README.md#development) and open `http://localhost:5174/admin`. Local admin reads live data. Verify signed-out, denied, authorized, loading and error states with appropriate accounts.

1. Enable Google sign-in and authorize the intended domains. The denied screen displays the operator UID.
2. With explicit authorization, grant access by creating `admins/{uid}` in Firestore. Remove that document to revoke. [The admin script](../../functions/scripts/add-admin.js) supports listing, granting and revoking with application default credentials and `GOOGLE_CLOUD_PROJECT=horizon-sidequests`.
3. [Rules](../../firestore/firestore.rules) restrict reads to admins except checking one's own membership. Verify [indexes](../../firestore/firestore.indexes.json) for type or outcome plus descending start time. Never relax rules to diagnose the UI.
4. Check browser key restrictions for usehorizon.app, horizon-sidequests.web.app, horizon-sidequests.firebaseapp.com and localhost:5174. Limit the key to required Firebase services such as Identity Toolkit, Token Service, Firestore and Firebase Installations. Retest sign-in, sign-out, membership and queries after changes.

## Reading the dashboard

The dashboard reads up to 300 recent samples per window. Logs paginate by document cursor. Filter by mode or outcome and open a detail to check stage latency and the provider attempt chain. Cost totals use reported estimates, including priced failed attempts. Unknown prices and truncated windows make totals incomplete. Compare with provider billing before drawing cost conclusions.

The public site sends aggregate events through the same-origin /api/track rewrite. The dashboard also reads 30 days of site_metrics. Keep Firebase imports confined to lazy admin modules.

See [backend telemetry](../../functions/docs/observability.md) for privacy rules and the source of each metric.
