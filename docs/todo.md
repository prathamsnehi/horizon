# Current assignment

The [world-unlock roadmap](roadmap.md) includes the native iOS redesign.
See [screen behavior](../ios/docs/design.md) and [navigation and completion](../ios/docs/architecture.md#4-map-ux--onboarding).

## City and Metro

- [x] Implement [Local, City and automatic Metro](../ios/docs/city-metro.md) with independent scores, cached geography, memory sheets and city decks.
- [x] Verify US score separation and two-city completion, Amsterdam boundaries and the Chicago simulator deck.
- [ ] Before release, validate sparse and cross-border areas, large downloads, offline fallback, and live city generation on device.

## Place discovery (after City and Metro)

- [ ] Resume the [catalog, photography, cost and benchmark investigation](../ios/docs/research/discovery.md) before choosing a provider.
- [x] Add For You, Near Me and seven quick picks to the [Explore deck](../ios/docs/design.md#screens).
- [x] Check Chicago Metro selection, Near Me with location allowed and denied, Search, Coffee, pinning, passing and the end card on the simulator with MapKit and mocked generation.
- [ ] Verify [scope and quick pick ranking](../functions/docs/api-contracts.md#2-mode-area-6-card-curated-mix) against live generation after the Functions update. Check location denied, sparse results and city versus metro recommendations on device.
- [ ] When replacing the place recommendation engine, add natural language input to the discovery card. Decide then how to handle destinations named in a request.

- [x] Review the blind decks and curated follow-up. The curated decks earned 7 pins across 8 new places.
- [x] Verify live Google photos, venue matching and filtered search at Backstory North Loop and The Interval in the [Google preview](../scripts/place_benchmark/README.md#google-photo-trial-on-iphone-simulator).
- [ ] Review the remaining eight venue matches and compare photo quality across the full deck.

## Required before production (Launch Blockers)

- [ ] **Re-enable Firebase App Check end-to-end (REQUIRED BEFORE PROD):**
  - Restore `import FirebaseAppCheck`, `AppCheck.setAppCheckProviderFactory(...)` (`AppAttestProvider` in Release, `AppCheckDebugProviderFactory` in Debug) in `ios/horizon/App/horizonApp.swift`.
  - Flip `enforceAppCheck: true` in `functions/src/controllers/quests.ts` and redeploy `generateQuests`.
  - Verify App Attest in Firebase Console for the release iOS bundle ID, register dev debug token(s), and confirm unverified callable requests are rejected.
  - Update `functions/docs/api-contracts.md`, `ios/AGENTS.md`, and `functions/AGENTS.md` to reflect active enforcement.
- [ ] **Switch weather provider to Apple WeatherKit (pre-commercial launch):** Swap `functions/src/integrations/weather.ts` from Open-Meteo (non-commercial dev tier) to Apple WeatherKit before commercial App Store launch.
- [ ] **Real-device QA & verification:** Run end-to-end live-backend smoke test on a physical iPhone (live `planArchetypes`, `area`, `spot`, `liveDrop`, CloudKit multi-device sync, thermals/power at 120 Hz for GPU SDF fog and Hybrid Pin Handoff, Alaska/Hawaii framing on iOS 18.6+).

## Release verification

- [ ] Check [Active Quests](../ios/docs/design.md#screens) with location allowed and denied, multiple saved cities, an expiring Live Drop and a return to quest details.
- [ ] Check [backend operations](../functions/docs/operations.md), [admin access](../hosting/docs/admin-dashboard.md) and [hosting deployment](../hosting/docs/deployment.md) against the intended environment. Verify secrets, anonymous and Google sign-in, browser restrictions, admin access, rules, indexes, TTL policies and deployment permissions.
- [ ] Confirm retention and Auth deletion behavior for historical rate limits and current safety counters. Verify privacy disclosures, App Store labels and policy URL.
- [ ] Test malformed requests, simultaneous requests near the daily limit, missing authentication, provider failover and weather outages.
- [ ] Exercise all SwiftData fields against development CloudKit before promoting the schema. Verify offline use, camera and Photos permissions, VoiceOver, Dynamic Type, both appearances and version/build metadata.
- [x] Replace the original website and recordings with the [Chicago walkthrough](../hosting/docs/website.md), including desktop scrolling and mobile playback.
- [ ] Check the walkthrough and social card against the release build.

Completed milestones are tracked in the [roadmap](roadmap.md).
