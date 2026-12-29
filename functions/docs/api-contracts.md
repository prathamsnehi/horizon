# Cloud Function API contracts

This is the canonical wire contract between the Horizon iOS app and the
Firebase Gen 2 backend (`functions/`). The authoritative server implementation
lives in [`functions/src/types.ts`](../src/types.ts),
[`functions/src/utils/validation.ts`](../src/utils/validation.ts),
and [`functions/src/controllers/quests.ts`](../src/controllers/quests.ts).

## Transport & security

- **Callable name:** `generateQuests`
- **Region:** `us-central1`
- **Runtime:** Firebase Functions Gen 2 (Node 22), `maxInstances: 10`,
  `timeoutSeconds: 45`, `memory: "512MiB"`.
- **Auth & App Check:** Firebase Auth (`request.auth`) is mandatory; `request.auth.uid`
  is the sole user identity and clients never pass a UID or device ID in the payload.
  Firebase App Check (`enforceAppCheck`) is temporarily disabled (`false`) during
  active development and **must be re-enabled (`true`) end-to-end before production**
  (tracked in [`docs/todo.md`](../../docs/todo.md)).
- **Validation ordering:** Every request is validated with Zod
  `z.discriminatedUnion("mode", ...)` before safety counters, weather lookups,
  or LLM calls run.
- **Apple Attachment 6 & privacy:** `candidates` are transient on-device Apple
  MapKit places used strictly to curate Sidequests for the active response. The
  backend never persists candidate names, coordinates, or domains to Firestore
  or `generation_samples`.

> The marketing site's aggregate counter endpoint `trackEvent` (`onRequest` in
> `functions/src/controllers/siteMetrics.ts`) remains unchanged and separate
> from the iOS callable surface.

---

## Shared request types

### `UserPreferences`

```json
{
  "interests": ["coffee", "architecture", "live music"],
  "budget": ["free", "cheap", "moderate"],
  "transportation": ["walking", "publicTransport"],
  "additionalContext": "Optional short note or null"
}
```

| Field | Type | Constraints |
| --- | --- | --- |
| `interests` | `string[]` | 0–15 trimmed non-empty strings (max 60 chars each) |
| `budget` | `("free" \| "cheap" \| "moderate" \| "splurge")[]` | 0–4 items |
| `transportation` | `("walking" \| "bike" \| "publicTransport" \| "car" \| "rideshare")[]` | 0–5 items |
| `additionalContext` | `string \| null` (optional) | Max 300 chars when provided; never persisted in telemetry |

### `BoldnessContext`

```json
{
  "baseline": 2,
  "effective": 3.1
}
```

- `baseline`: integer `1..5` (onboarding/Settings dial).
- `effective`: finite number `1.0..5.0` (deterministically derived on-device
  from `baseline` + completed Sidequest history).

### `LocalContext`

```json
{
  "localHour": 17,
  "dayOfWeek": 6
}
```

- `localHour`: integer `0..23` in the target area's local time.
- `dayOfWeek`: integer `1..7` (`1 = Sunday` ... `7 = Saturday`, matching iOS
  `Calendar.component(.weekday, from:)`).

### `TasteSummary` (optional)

Deterministic local preference summary computed on-device from completed
Sidequests:

```json
{
  "topCategories": ["cafe", "park", "bookstore"],
  "preferredTravelMeters": 1800,
  "avgPerceivedBoldness": 2.2
}
```

- `topCategories`: 0–10 trimmed strings (max 40 chars each).
- `preferredTravelMeters`: optional finite number `0..100000`.
- `avgPerceivedBoldness`: optional finite number `1.0..3.0` (`1` = Easygoing,
  `2` = Just right, `3` = Bold).

### `CandidatePlace`

```json
{
  "pid": "p0",
  "name": "Metric Coffee",
  "category": "cafe",
  "distanceMeters": 420,
  "isExploredArea": false,
  "isIconicCandidate": false,
  "densityTier": "urbanCore",
  "localDensityRadiusMeters": 180,
  "domain": "metriccoffee.com"
}
```

| Field | Type | Constraints |
| --- | --- | --- |
| `pid` | `string` | Unique within `candidates`; 1–16 chars matching `/^[a-zA-Z0-9_-]+$/` |
| `name` | `string` | Trimmed non-empty, max 140 chars |
| `category` | `string` | Trimmed non-empty, max 60 chars |
| `distanceMeters` | `number` | Finite `0..100000` |
| `isExploredArea` | `boolean` | Whether the spot falls inside already-uncovered ground |
| `isIconicCandidate` | `boolean` | Whether Track 1 flagged this spot as a local Must-See icon |
| `densityTier` | `"urbanCore" \| "midUrban" \| "suburban" \| "sparseRural"` | Local POI density tier |
| `localDensityRadiusMeters` | `number` | Finite `50..5000` from MapKit broad density probes |
| `domain` | `string` (optional) | Bare hostname from `MKMapItem.url?.host` (max 100 chars) |

---

## Shared response types

### `GeneratedSidequest`

```json
{
  "pid": "p0",
  "title": "Pull a single-origin espresso at Metric",
  "actionDescription": "Walk up to the roastery bar, order a single-origin pour-over or espresso, and note where the beans were grown.",
  "whyHere": "Roasts in-house in an unexplored stretch of West Loop.",
  "boldnessTier": "chill",
  "boldnessScore": 2,
  "discoveryKind": "personal",
  "unlockScale": "micro",
  "unlockRadiusMeters": 140,
  "estimatedActivityMinutes": 35,
  "categories": ["cafe", "coffee"],
  "liveReason": "Optional — present on liveDrop mode only",
  "ttlHours": 6,
  "expiresAtMs": 1766592000000
}
```

| Field | Type | Notes |
| --- | --- | --- |
| `pid` | `string` | Guaranteed to match a `pid` from the request's `candidates` (never duplicated) |
| `title` | `string` | Crisp Sidequest title |
| `actionDescription` | `string` | 1–2 concrete, observable physical action sentences |
| `whyHere` | `string` | Short clause explaining why this spot fits |
| `boldnessTier` | `"chill" \| "spontaneous" \| "adventurous"` | Intensity ladder tier |
| `boldnessScore` | `number` | Integer clamped to tier range (`chill`: `1..2`, `spontaneous`: `3`, `adventurous`: `4..5`) |
| `discoveryKind` | `"iconic" \| "personal" \| "liveDrop"` | Server enforces `"iconic"` ONLY when the matched candidate had `isIconicCandidate: true` |
| `unlockScale` | `"micro" \| "neighborhood" \| "landmark"` | Outing scope chosen by curator |
| `unlockRadiusMeters` | `number` | Deterministic server math from `localDensityRadiusMeters`, `unlockScale`, and `adventurous` bonus (`110..3000`, rounded to 10 m) |
| `estimatedActivityMinutes` | `number` | Integer clamped `15..240` (excludes travel) |
| `categories` | `string[]` | 1–4 short lowercase tags |
| `liveReason` | `string` (optional) | Present on `liveDrop` items only |
| `ttlHours` | `number` (optional) | Present on `liveDrop` items only; integer clamped `3..24` |
| `expiresAtMs` | `number` (optional) | Present on `liveDrop` items only; Unix epoch ms (`now + ttlHours * 3_600_000`) |

---

## Modes

### 1. `mode: "planArchetypes"` (Live Mini-Scout)

Generates fresh, 1–3 word Apple MapKit–safe place-type queries tailored to the
user's interests, boldness, and time of day.

**Request:**

```json
{
  "mode": "planArchetypes",
  "preferences": { "...": "UserPreferences" },
  "boldness": { "baseline": 2, "effective": 3.0 },
  "localContext": { "localHour": 14, "dayOfWeek": 7 },
  "count": 4,
  "recentArchetypes": ["coffee roaster", "botanical garden"]
}
```

- `count`: optional integer `2..6` (defaults to `4`).
- `recentArchetypes`: optional array of up to 25 recent queries to avoid
  repeating.

**Response:**

```json
{
  "archetypes": [
    { "query": "independent bookstore", "targetTier": "chill" },
    { "query": "vinyl records", "targetTier": "spontaneous" },
    { "query": "pottery studio", "targetTier": "spontaneous" },
    { "query": "climbing gym", "targetTier": "adventurous" }
  ]
}
```

### 2. `mode: "area"` (6-Card Curated Mix)

Curates up to 6 distinct Sidequests blending **~2 `iconic` (Must-See)** and
**~4 `personal` (For You)** when iconic candidates are present (gracefully
flexing to `0–1` iconic if none are available).

Optional `scope` accepts `city` or `metro` for destination recommendations, `nearby`
for proximity ranking, and `map` for a temporary map search. The client filters
places geographically. Only `nearby` distances are relative to the user.
Optional `quickPick` accepts `coffee`, `outdoors`, `hiddenGems`, `mustSees`, `food`,
`arts` or `surprise`. It takes priority over the usual mix for this request.
Omitting both fields preserves the original behavior. Neither field takes free text.

**Request:**

```json
{
  "mode": "area",
  "areaName": "West Loop, Chicago",
  "scope": "map",
  "quickPick": "coffee",
  "preferences": { "...": "UserPreferences" },
  "boldness": { "baseline": 2, "effective": 3.2 },
  "localContext": { "localHour": 15, "dayOfWeek": 7 },
  "tasteSummary": { "...": "optional TasteSummary" },
  "candidates": [{ "...": "1..30 CandidatePlace items" }]
}
```

**Response:**

```json
{
  "sidequests": [{ "...": "up to 6 GeneratedSidequest items" }]
}
```

### 3. `mode: "spot"` (legacy clients only)

Curates 1–2 targeted Sidequests right at a dim spot tapped on the map.

**Request:**

```json
{
  "mode": "spot",
  "expandedFromTapMeters": 450,
  "preferences": { "...": "UserPreferences" },
  "boldness": { "baseline": 2, "effective": 2.5 },
  "localContext": { "localHour": 11, "dayOfWeek": 1 },
  "tasteSummary": { "...": "optional TasteSummary" },
  "candidates": [{ "...": "1..15 CandidatePlace items" }]
}
```

**Response:**

```json
{
  "sidequests": [{ "...": "1..2 GeneratedSidequest items" }]
}
```

### 4. `mode: "liveDrop"` (Daily Timed Drop)

Curates 1–2 weather-, time-, and mood-driven Live Drops expiring in `3..24`
hours. The backend fetches current weather for the quantized `0.1°` cell via
Open-Meteo (with a 5-min in-memory L1 + 30-min Firestore L2 cache and a 1.5 s
timeout) and degrades gracefully to time/day cues if weather is unavailable.

**Request:**

```json
{
  "mode": "liveDrop",
  "latitude": 41.885,
  "longitude": -87.647,
  "preferences": { "...": "UserPreferences" },
  "boldness": { "baseline": 3, "effective": 3.4 },
  "localContext": { "localHour": 18, "dayOfWeek": 6 },
  "tasteSummary": { "...": "optional TasteSummary" },
  "candidates": [{ "...": "1..15 CandidatePlace items" }]
}
```

**Response:**

```json
{
  "sidequests": [
    {
      "pid": "p1",
      "title": "Catch golden hour along the riverwalk",
      "actionDescription": "Walk two bridges east before sunset and snap a photo where the skyline reflects on the water.",
      "whyHere": "Open water views right as light turns warm.",
      "boldnessTier": "chill",
      "boldnessScore": 2,
      "discoveryKind": "liveDrop",
      "unlockScale": "landmark",
      "unlockRadiusMeters": 320,
      "estimatedActivityMinutes": 40,
      "categories": ["waterfront", "walk"],
      "liveReason": "Clear mild evening before dusk — prime golden-hour light.",
      "ttlHours": 4,
      "expiresAtMs": 1766613600000
    }
  ],
  "weatherBucket": "clear_mild"
}
```

- `weatherBucket` is omitted when weather lookup times out or fails. Possible
  values: `"clear_warm"`, `"clear_mild"`, `"clear_cold"`, `"cloudy"`,
  `"rain"`, `"snow"`, `"storm"`, `"windy"`, `"fog"`.

---

## Errors

Firebase callable errors arrive as `{ code, message, details? }`. Upstream LLM
bodies, API keys, and raw provider errors never cross the callable boundary.

| Code | When | `details` |
| --- | --- | --- |
| `unauthenticated` | Missing `request.auth`. | — |
| `invalid-argument` | Zod request validation failed (bad `mode`, duplicate `pid`, out-of-range fields, empty `candidates`). | — |
| `resource-exhausted` | Per-UID UTC-day safety cap reached (`35/day` for `area`/`spot`/`liveDrop`; `70/day` for `planArchetypes`). | `{ reason: "daily_safety_limit", scope: "generations" \| "archetypes", retryAt: "<ISO8601>" }` |
| `unavailable` | Per-instance burst guard triggered, safety counter storage unreachable, LLM providers transiently busy/circuit-open, or generation deadline exceeded. | `{ reason: string, retryAt?: "<ISO8601>", scope?: "generations" \| "archetypes" }` |
| `internal` | Non-transient downstream error or zero valid Sidequests produced. | — |

## Backend implementation notes

- **LLM routing:** Primary `TokenRouter` (`openai/gpt-6-luna`,
  `reasoning_effort: "none"`) with automatic failover to Google Vertex AI
  (`gemini-3.1-flash-lite`, global endpoint, `thinkingLevel: "minimal"`, GCP
  ADC) via an in-memory per-instance circuit breaker (`maxRetries: 0`, 10 s
  per-attempt timeout).
- **Partial-success tolerance:** If one model output item references an unknown
  or duplicate `pid`, it is dropped while all valid Sidequests in the batch are
  still returned.
- **Safety limits:** Atomic `FieldValue.increment(1)` on
  `safety_counters/{uid}_{YYYY-MM-DD}` plus a lightweight per-instance burst
  guard (`8 req / 10 s`). Developer UIDs listed in `RATE_LIMIT_EXEMPT_UIDS`
  Secret Manager are exempt.
- **Observability:** `generation_samples` records only de-identified structural
  counts, latencies, provider/model attempts, token usage, estimated USD cost,
  fallback reasons, and mode.
