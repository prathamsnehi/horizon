# Horizon hosting

Follow the root guide and [admin access](docs/admin-dashboard.md) and [deployment](docs/deployment.md) guides. Local admin connects to live Firebase. Keep checks read-only unless an operational change is explicitly requested.

- Keep public routes Firebase-free. Lazy-load admin and check the separate admin and Firebase chunks after import changes.
- Firestore rules enforce admin access. Keep readers, src/types.ts and fixtures aligned with Functions telemetry. Check indexes for query changes.
- Keep marketing analytics aggregate and cookieless. Send identifier-free events via /api/track. Centralize external CTA links in src/lib/links.ts.
- Preserve social metadata near the start of index.html. Check privacy copy when data flows change.

From hosting run `npm ci`, `npm test`, `npm run typecheck` and `npm run build`. Use `npm run dev` for local review. Check responsive and reduced-motion layouts, media playback for showcase changes, and relevant admin access, loading and error states.
