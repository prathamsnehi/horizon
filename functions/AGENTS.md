# Horizon Functions

Follow the root guide and [API contract](../docs/api-contracts.md). Keep controllers, services and integrations distinct. Isolate model code in src/llm and prefer pure helpers.

- For generateQuests, derive identity only from request.auth.uid. Validate the entire discriminated request before limits, weather or models. App Check is a [release blocker](../docs/todo.md).
- Keep daily safety limits and burst protection. Switch provider order in src/config.ts. Disable SDK retries. Fail fast on invalid requests, auth and schema errors. Only fail over on transient network, timeout, 429 or 5xx errors.
- Preserve partial results. Drop duplicate or unknown place IDs, never invent iconic status, and clamp radii to 110–3,000 m and Live Drops to 3–24 hours. Weather timeout or failure must degrade to null.
- Bind secrets to consuming functions. Use ADC for Vertex. See [operations](../docs/operations.md).
- Keep generation_samples free of identities, candidate details, coordinates, domains, area names, user text, prompts and generated prose. Record sanitized counts, buckets, timing and routing metadata only. Keep hosting trace readers and tests aligned.
- trackEvent records aggregate daily counters only. No visitor IDs, IPs or individual session records.

From functions run `yarn install --frozen-lockfile`, `yarn test --runInBand` and `yarn build`. Mock Firestore, model and weather calls in tests.
