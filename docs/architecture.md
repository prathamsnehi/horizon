# Architecture blueprint

Clean-slate technical decisions for Horizon's world-unlock overhaul. Horizon is
pre-launch, so Stage 1–5 schemas and endpoints replace legacy structures cleanly.

## 1. Persistence & Data Model (iOS SwiftData + CloudKit)

- **Hybrid Normalized Schema:**
  - `Quest` is the single source of truth for fog pockets, pins, regional `%`,
    and Logbook. Predicate-filtered fields (`statusRaw`, `boldnessTierRaw`,
    `discoveryKindRaw`, `originRaw`, coordinates, `admin1Code`,
    `macroRegionCode`, `countryCode`, `expiresAt`) are flattened primitives.
  - `Quest.coverThumbnailData: Data?` (~12–20 KB, max 200 px JPEG) stays inline
    on `Quest` so hundreds of Apple Photos–style map pins load in one query
    with zero relationship faults.
  - Full-resolution journal photos live in a 1-to-many `QuestPhoto` child model
    (scalar `@Attribute(.externalStorage) var imageData: Data?` = 1 `CKAsset`
    per photo, explicit `sortOrder`, optional CloudKit-safe inverse
    relationships). Never store `[Data]` with `.externalStorage` in CloudKit.
- **Derived Adaptive Boldness:** `UserProfile` stores user-authored preferences
  and `boldnessBaseline` only. `BoldnessProgression.evaluate(profile:completed:)`
  derives `effectiveBoldness` deterministically from append-only completed
  Sidequests (and optional 1-tap `perceivedBoldness`), preventing CloudKit LWW
  sync drift across devices.
- **`WorldStore` Projection & `PhotoCache`:** A single `@Observable @MainActor`
  `WorldStore` listens to `ModelContext.didSave` and debounced
  `.NSPersistentStoreRemoteChange` (also deduplicating `UserProfile`),
  publishing precomputed snapshots so map panning runs at 60/120 fps with zero
  SwiftData queries. `ThumbnailCache` keys `NSCache` by UUID + pixel size with
  decoded-bitmap memory accounting (`ImageIO` `140 px` map thumbnails).
- **Apple Attachment 6 Place Hygiene:** Persist `mkMapItemIdentifier: String?`
  (`MKMapItem.Identifier.rawValue`, explicitly exempt from Attachment 6 §2.5;
  reconcile rotations via `alternateIdentifiers`) plus minimal offline memory
  labels (`placeDisplayName`, `locality`) and offline open-data region codes.
  Never persist Apple POI addresses, hours, ratings, phone numbers, URLs, or
  photos in CloudKit or Firebase; hydrate 1 item on demand into Apple's native
  `.mapItemDetailSheet`.

## 2. Discovery, Native Visuals & Clean-Slate Backend

- **100% Native Apple MapKit Visuals:** Zero backend photo scraping (no
  Wikimedia, no `<head>` `og:image`, no Google Places Photos). Cards render a
  pitched 3D realistic `MKMapSnapshotter` unlock preview + optional bounded
  `MKLookAroundSnapshotter(mapItem:)` corner badge + 1-tap `.mapItemDetailSheet`.
- **Two-Track On-Device Discovery (`actor MapKitDiscoveryService`):**
  - *Track 1 (Must-See Icons & Density):* Broad 30-category
    `MKLocalPointsOfInterestRequest` probes (excluding `.store` and utilities)
    surface iconic landmarks/parks/museums and estimate exact local POI density
    (with 8-octant coastline/lakefront correction) at zero extra API cost.
  - *Track 2 (Your Own Path):* Live Mini-Scout generates fresh 1–3 word
    MapKit-safe archetypes per boldness tier (`Chill · Spontaneous · Adventurous`),
    executed on-device via `MKLocalSearch`.
  - Protected by a 4-layer anti-chain filter (zero Target/Walmart/Starbucks),
    4-layer duplicate prevention (exact Place ID + `alternateIdentifiers`,
    40 m + name fallback, same-brand collapse, 7–14 day recently-passed
    cooldown), a 40 req/60 s throttle gate, and a 10-minute quantized spatial
    cache. Sends transient candidates (including `url.host` indie signal) to
    Firebase; never persisted server-side.
- **Unified Firebase Gen 2 Backend (`functions/src/`):**
  - Single `generateQuests` callable (`mode: "planArchetypes" | "area" | "spot" | "liveDrop"`),
    Auth + App Check, `maxInstances: 10`, simple atomic daily safety counter
    (replacing 3-phase reservations, Cloud Tasks `pregen_cache`, and Firestore
    `ai_gateway_state`).
  - **LLM Stack:** TokenRouter (`openai/gpt-6-luna`, `reasoning_effort: "none"`)
    primary (free credits) → Google Vertex AI (`gemini-3.1-flash-lite`, global
    endpoint, `thinkingLevel: "minimal"`, zero-secret ADC) fallback, backed by
    a lightweight in-memory circuit breaker and de-identified `generation_samples`.
  - **Weather (`integrations/weather.ts`):** Swappable interface starting on
    Open-Meteo (`0.1°` 30-min cache + `wind_speed_10m`) for dev, swapping to
    Apple WeatherKit (500k free/mo) before commercial App Store monetization.
  - **Unlock Radius:** Computed deterministically server-side from
    `unlockScale` (`micro` / `neighborhood` / `landmark`), `Adventurous` bonus,
    and local POI density (`110–3,000 m`), plus deterministic local preference
    history passed from iOS (zero AI hallucination, works on 100% of iPhones).
- **Client-Driven Silent Pre-Fetch (`ExplorePrefetcher`):** Keeps a 6-card
  `.available` SwiftData buffer and daily Live Drop warm in the background
  (single-flight coalesced by quantized `areaKey`, 500 ms area-switch debounce,
  mid-flight progress attachment, 0 ms instant Explore feel).

## 3. World-Scale Multi-Zoom Map Engine

- **Direct GPU SDF Fog (`Discovery.metal`):** Rolling local `MapAtlas`
  re-anchoring every 8 km (locked during reveals) with 4-octave `Double` UV
  phase offsets so clouds never jump. Passes `<= 128` camera-relative pockets
  directly to `Discovery.metal` (spatial LOD coalescing if `> 128`), rendering
  smooth-min organic cloud-melting and sub-pixel reveal waves on GPU without
  `CGPath.union` or Canvas blur passes.
- **Regional Polygons & Offline Geo-Tagging:** Three tiny LZFSE-compressed
  standard GeoJSON files (~160–260 KB total: US Census 5m states, dissolved 4
  US Census Regions, Natural Earth 50m countries w/ `ISO_A2_EH` fix, split at
  `±179.9999°` and clamped to `±85°`), decoded lazily off-main via Apple's
  `MKGeoJSONDecoder`. Same rings power `< 1 ms` offline ray-casting + 20–25 km
  coastal fallback for `countryCode`, `admin1Code`, and O(1) `macroRegionCode`.
- **Overlays, Labels & Pins:** Hybrid Dim Veil (1 batched dark `MKMultiPolygon`
  for unexplored land) + lifted clear Earth & warm peach perimeter on explored
  regions; native `MKAnnotationView` `%` pills culled by `>= 48 pt` projected
  width + greedy overlap pass; 24-ray Smart Frontier Peek (`2,350–8,500 m` on
  open/re-center); and Hybrid Pin Handoff (`PinLayerView` above fog `< 38 km`
  with Mercator clustering + `9 pt -> 44 pt` thumbnail morph, handing off to
  native `MKAnnotationView` at `>= 38 km`).

- **[City and Metro](city-metro.md).** `CityAtlasService` resolves the selected coordinate on a background actor. `CityProgress` projects completed pins into independent local scores. The map uses the same boundaries for framing, highlighting, taps and candidate filtering.

## 4. Map UX & Onboarding

- **Navigation.** `MainTabView` owns the tab and navigation paths. Let’s Go
  pins the quest and passes its ID to `MapScreenModel` when coming from Explore.
  Map consumes this ID once. Pin alone leaves the user in the deck. Both
  actions use the existing active status. Changing area clears pending focus.
- **Sheet presentation.** `MapScreen` routes one sheet between the list,
  area deck, city and metro progress, and quest details. Map interaction is available behind a medium
  list or clean detail sheet. Keep the satellite map independent of keyboard
  insets. The detail presents Place Info, camera and photo selection.
- **Completion.** Scope `CompletionFlowModel` to the quest ID. Protect edits
  from accidental dismissal and pin changes. Failed loads and saves keep
  the user in the sheet. A successful save queues the reveal at dismissal,
  then refreshes the map and Logbook from `WorldStore`.
- **Area selection.** Onboarding and Explore share `AreaSearchList` with
  debounced MapKit search and explicit location requests. Settings retains
  the saved area when applying preference edits. Map discovery is temporary.
