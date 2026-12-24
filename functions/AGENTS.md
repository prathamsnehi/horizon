# Backend agent guide

This file applies to `functions/`. The package is the Firebase Functions Gen 2
backend for Horizon: the unified `generateQuests` callable and the marketing
site's `trackEvent` aggregate metrics endpoint.

## Read only what the task needs

- Canonical wire contract: `../docs/api-contracts.md`
- Architecture blueprint: `../docs/architecture.md`
- Vision and settled product decisions: `../docs/vision.md`

The code is authoritative when a document disagrees with it. Update the
canonical contract whenever wire behavior or an invariant changes.

## Structure

- `src/controllers/`: Firebase Gen 2 entrypoints (`generateQuests`, `trackEvent`),
  Auth/App Check enforcement, Zod validation, and `HttpsError` mapping.
- `src/services/`: Framework-light curation orchestration (`questService.ts`)
  and deterministic unlock radius math (`unlockRadius.ts`).
- `src/integrations/`: Firestore helpers (`firestore.ts`), atomic daily safety
  limits + in-memory burst guard (`safetyLimits.ts`), and swappable Open-Meteo
  weather client with 2-tier caching (`weather.ts`).
- `src/llm/`: TokenRouter (`openai/gpt-6-luna`) → Google Vertex AI
  (`gemini-3.1-flash-lite`, global endpoint, ADC) failover router, in-memory
  per-instance circuit breaker, and flat Zod v4 output schemas.
- `src/observability/`: Request-scoped `AsyncLocalStorage` tracing and strict
  Attachment 6 / PII sanitization (`generation_samples`).
- `src/utils/`: Zod `discriminatedUnion` request validation, compact
  pipe-delimited prompt builders, and timeout helpers.
- `src/index.ts`: Complete deployed export surface (`generateQuests`, `trackEvent`).

Keep the Controller -> Service -> Integration boundary. Put provider-specific
details behind `integrations/` or `llm/`, and prefer pure helpers testable
without Firebase or network access.

## Commands

Use Node 22, matching `package.json` and CI. Dependencies use Yarn v1 and
`yarn.lock`; do not create a `package-lock.json`.

```bash
corepack yarn install --frozen-lockfile
corepack yarn test --runInBand
corepack yarn build
```

The Jest suite mocks Firestore, model providers, and HTTP calls. Do not make
live AI or weather requests from unit tests.

Pushing a change under `functions/`, `firebase.json`, or `.firebaserc` to `main`
deploys production automatically. Do not run a manual deploy or change cloud
configuration unless the user explicitly asks.

## Load-bearing invariants

- Derive identity only from `request.auth.uid`; never accept a UID or device ID
  in a payload. `generateQuests` requires Firebase Auth (`enforceAppCheck` is
  temporarily `false` during dev and tracked as a mandatory pre-prod blocker in
  `docs/todo.md`).
- Validate the complete payload with Zod `discriminatedUnion("mode", ...)`
  before touching safety limits, weather, or LLM providers.
- Flip primary/fallback LLM providers via the single `PRIMARY_LLM_PROVIDER`
  constant in `src/config.ts`. Keep SDK retries disabled (`maxRetries: 0`) and
  fail fast on 400/auth/schema errors; only trip the in-memory circuit breaker
  and fail over on 429/5xx/network/timeout.
- Preserve partial success: drop items referencing unknown or duplicate `pid`s
  while returning all valid Sidequests; never fake `discoveryKind: "iconic"` on
  non-iconic candidates; clamp `unlockRadiusMeters` (`110..3000`) and Live Drop
  `ttlHours` (`3..24`) server-side.
- Weather lookups degrade gracefully to `null` on timeout (1.5s) or upstream
  error so `liveDrop` never fails due to weather.
- Secrets (`TOKENROUTER_API_KEY`, `RATE_LIMIT_EXEMPT_UIDS`) are `defineSecret`
  values bound in `generateQuests`'s `secrets` option. Vertex AI uses GCP ADC
  with zero secrets. Never commit keys or exemption UIDs.
- **Privacy & Apple Attachment 6:** NEVER persist MapKit candidate names,
  coordinates, or domains, UIDs, `additionalContext`, or `areaName` to
  Firestore or `generation_samples`. Record only sanitized counts, latency,
  provider/model routing, token usage, cost estimate, fallback reason, and mode.
- `trackEvent` stores aggregate daily counters only: no IP, cookie, UID, or
  per-visitor/session record.
