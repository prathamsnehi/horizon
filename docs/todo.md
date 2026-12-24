# Current assignment

All five stages of the [world-unlock roadmap](roadmap.md) and
[architecture blueprint](architecture.md) are implemented and verified on
Simulator (`horizon` scheme, 0 errors/warnings) and backend (`45/45` Jest tests
+ `tsc` clean).

## Completed (Stages 1–5)

- [x] **Stage 1:** Clean-slate Hybrid Normalized CloudKit-safe SwiftData models (`Quest`, `QuestPhoto`, `UserProfile`), deterministic `BoldnessProgression`, universal `RegionProgress`, `WorldStore` projection, UUID-keyed `PhotoCache`, and `MKMapItemHydrator`.
- [x] **Stage 2:** Clean-slate unified `generateQuests` Gen 2 callable (`TokenRouter → Vertex AI` global endpoint, in-memory circuit breaker, swappable Open-Meteo `weather.ts`, deterministic `unlockRadius.ts`, atomic `safetyLimits.ts`, privacy-audited telemetry, 45/45 Jest tests), canonical [`docs/api-contracts.md`](api-contracts.md), `actor MapKitDiscoveryService` (2-track iconic + Live Mini-Scout, 4-layer anti-chain, 4-layer dedupe, coastline-corrected density), and native `PlaceSnapshotService`.
- [x] **Stage 3:** Direct GPU SDF cloud fog (`Discovery.metal` + rolling `MapAtlas` + 4-octave UV phases + 128-pocket LOD + 24-ray `FrontierFraming`), reproducible open-data LZFSE World Atlas pipeline (`scripts/build_world_atlas.py`, 253.6 KB, 20.48 ms cold decode, 292 verified features), `WorldAtlas` offline coastal PIP, `RegionalOverlayManager` (hemisphere-split dim veil + warm peach glow + native `%` pills w/ 2D AABB culling), and Hybrid Pin Handoff (`PinLayerView` `< 38 km` ↔ native `MKAnnotationView` `>= 38 km`).
- [x] **Stage 4:** Non-modal `FloatingSidequestCard` w/ inline photo upload & instant 1.2 s fog-reveal handoff, single-slot root native modals, shared 6-card multi-active Explore deck + Undo toast + sculpted Curating Card, single-flight silent `ExplorePrefetcher`, daily 3–24 h Live Drops, and updated Logbook & Settings.
- [x] **Stage 5:** 4-screen kinetic onboarding (Interactive "Tap to Unlock" hero running real `Discovery.metal` fog, 8-card Taste Swipe Deck w/ early `"Done"`, Boldness/Mobility/Budget calibration, action-triggered GPS + debounced Explore Area Search), legacy file cleanup, and Simulator visual QA.

## Pre-launch & real-device follow-ups

- [ ] Rotate the stale `TOKENROUTER_API_KEY` secret in GCP Secret Manager (`firebase functions:secrets:set TOKENROUTER_API_KEY`) and deploy the updated `generateQuests` Cloud Function when ready.
- [ ] Run an end-to-end live-backend smoke test on a physical iPhone (live `planArchetypes` + `area` + `spot` + `liveDrop` responses, real-device App Attest, CloudKit multi-device sync).
- [ ] Measure power use, thermals, and 120 Hz frame pacing on a physical iPhone for the GPU SDF fog and Hybrid Pin Handoff.
- [ ] Verify Alaska/Hawaii framing and real-world completion reveal on iOS 18.6+.
