# Current assignment

The [world-unlock roadmap](roadmap.md) includes the native iOS redesign.
See [screen behavior](design.md) and [navigation and completion](architecture.md#4-map-ux--onboarding).

## City and Metro

- [x] Implement [Local, City and automatic Metro](city-metro.md) with independent scores, cached geography, memory sheets and city decks.
- [x] Verify US score separation and two-city completion, Amsterdam boundaries and the Chicago simulator deck.
- [ ] Before release, validate sparse and cross-border areas, large downloads, offline fallback, and live city generation on device.

## Place discovery (after City and Metro)

- [ ] Resume the [catalog, photography, cost and benchmark investigation](discovery-research.md) before choosing a provider.

- [x] Review the blind decks and curated follow-up. The curated decks earned 7 pins across 8 new places.
- [x] Verify live Google photos, venue matching and filtered search at Backstory North Loop and The Interval in the [Google preview](../scripts/place_benchmark/README.md#google-photo-trial-on-iphone-simulator).
- [ ] Review the remaining eight venue matches and compare photo quality across the full deck.

## Required before production (Launch Blockers)

- [ ] **Re-enable Firebase App Check end-to-end (REQUIRED BEFORE PROD):**
  - Restore `import FirebaseAppCheck`, `AppCheck.setAppCheckProviderFactory(...)` (`AppAttestProvider` in Release, `AppCheckDebugProviderFactory` in Debug) in `ios/horizon/App/horizonApp.swift`.
  - Flip `enforceAppCheck: true` in `functions/src/controllers/quests.ts` and redeploy `generateQuests`.
  - Verify App Attest in Firebase Console for the release iOS bundle ID, register dev debug token(s), and confirm unverified callable requests are rejected.
  - Update `docs/api-contracts.md`, `ios/AGENTS.md`, and `functions/AGENTS.md` to reflect active enforcement.
- [ ] **Switch weather provider to Apple WeatherKit (pre-commercial launch):** Swap `functions/src/integrations/weather.ts` from Open-Meteo (non-commercial dev tier) to Apple WeatherKit before commercial App Store launch.
- [ ] **Real-device QA & verification:** Run end-to-end live-backend smoke test on a physical iPhone (live `planArchetypes`, `area`, `spot`, `liveDrop`, CloudKit multi-device sync, thermals/power at 120 Hz for GPU SDF fog and Hybrid Pin Handoff, Alaska/Hawaii framing on iOS 18.6+).

## Completed (Stages 1–6)

- [x] **Stage 1:** Clean-slate Hybrid Normalized CloudKit-safe SwiftData models (`Quest`, `QuestPhoto`, `UserProfile`), deterministic `BoldnessProgression`, universal `RegionProgress`, `WorldStore` projection, UUID-keyed `PhotoCache`, and `MKMapItemHydrator`.
- [x] **Stage 2:** Clean-slate unified `generateQuests` Gen 2 callable (`TokenRouter → Vertex AI` global endpoint, in-memory circuit breaker, swappable Open-Meteo `weather.ts`, deterministic `unlockRadius.ts`, atomic `safetyLimits.ts`, privacy-audited telemetry, 45/45 Jest tests), canonical [`docs/api-contracts.md`](api-contracts.md), `actor MapKitDiscoveryService` (2-track iconic + Live Mini-Scout, 4-layer anti-chain, 4-layer dedupe, coastline-corrected density), and native `PlaceSnapshotService`.
- [x] **Stage 3:** Direct GPU SDF cloud fog (`Discovery.metal` + rolling `MapAtlas` + 4-octave UV phases + 128-pocket LOD + 24-ray `FrontierFraming`), reproducible open-data LZFSE World Atlas pipeline (`scripts/build_world_atlas.py`, 253.6 KB, 20.48 ms cold decode, 292 verified features), `WorldAtlas` offline coastal PIP, `RegionalOverlayManager` (hemisphere-split dim veil + warm peach glow + native `%` pills w/ 2D AABB culling), and Hybrid Pin Handoff (`PinLayerView` `< 38 km` ↔ native `MKAnnotationView` `>= 38 km`).
- [x] **Stage 4.** Shared six-card deck, multi-pin support, daily Live Drops and map reveals.
- [x] **Stage 5.** Interactive preview, interests, calibration and starting area search.
- [x] **Stage 6.** Native map sheets, Explore-only area selection after setup, separate Pin and Let’s Go actions, photo draft safeguards, centralized accent, Logbook and preferences.
