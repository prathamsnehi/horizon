# Roadmap

[Vision](vision.md) · [Screens & design](design.md) · [Architecture](architecture.md) · [Current assignment](todo.md)

| Stage | Status | Outcome | Key deliverables |
| --- | --- | --- | --- |
| **1. Core Data Model & Adaptive Boldness** | Done | Clean-slate CloudKit-safe persistence powering offline maps, pins, and derived boldness. | Hybrid Normalized `Quest` + inline `coverThumbnailData` + `QuestPhoto`, streamlined `UserProfile`, `MKMapItem.Identifier` offline snapshot, `BoldnessProgression` (`Chill · Spontaneous · Adventurous`), `WorldStore` projection, UUID-keyed `PhotoCache` / `ThumbnailCache`. |
| **2. Clean-Slate Backend & On-Device Discovery** | Done | Everywhere unlockable with high-taste `Must-See + Personal` curation and 100% native MapKit visuals. | `actor MapKitDiscoveryService` (2-track iconic + Live Mini-Scout, 4-layer anti-chain, 4-layer dedupe, coastline-corrected density), unified `generateQuests` callable (`TokenRouter → Vertex AI`, in-memory circuit breaker, swappable weather, deterministic local taste signal), 3D satellite `MKMapSnapshotter` + Look Around hero pipeline. |
| **3. World-Scale Multi-Zoom Map Engine** | Done | Seamless 120 fps fog anywhere on Earth, zoom-morphing photo pins, and US/Global `%` progress. | Direct GPU SDF fog in `Discovery.metal` (rolling anchor + 4-octave UV phases + 128-pocket LOD), split LZFSE GeoJSON + `MKGeoJSONDecoder` + offline coastal PIP, Hybrid Dim Veil + Warm Peach Glow overlays, native `%` pills, 24-ray Smart Frontier Peek, Hybrid Pin Handoff (`PinLayerView` `< 38 km` ↔ `MKAnnotationView` `>= 38 km`). |
| **4. Map, deck and Live Drops** | Done | Discover and save outings. | Shared six-card deck, multi-pin support, daily Live Drops, photo completion and map reveals. |
| **5. Onboarding** | Done | Start with a familiar area. | Interactive map preview, interests, outing preferences and area search. |
| **6. Native iOS redesign** | Done | Find, save and start adventures with fewer decisions. | Native sheets, Explore-only area changes after setup, Let’s Go, protected photo drafts, shared peach accent and a photo journal. |
| **7. City and Metro** | Implemented · release QA pending | Follow the selected place from Local to City and Metro. | [Independent scores, boundaries, memories and citywide discovery](city-metro.md). |

## Place recommendations

The [discovery trials](../scripts/place_benchmark/README.md) compare Apple Maps and Foursquare, then test curated Sidequests with venue photography in the Twin Cities and San Francisco. Resume the [photography and catalog investigation](discovery-research.md) separately before choosing a provider.

## Planned post-v1 (v1.1 / v1.5)

- **Apple Intelligence (`FoundationModels`) — Private Logbook Story Chapters (v1.1):** On-device 2-sentence city/trip chapter recaps in Logbook once Apple Intelligence hardware is available for real thermal/memory QA alongside satellite `MKMapView`.
- **Live Local Events Provider (v1.5):** Plug real concerts, pop-up markets, and festivals into the v1 Live Drop slot.
- **Apple WeatherKit Switch (pre-commercial launch):** Swap `integrations/weather.ts` from free Open-Meteo dev weather to Apple WeatherKit (500k free calls/month) prior to commercial App Store launch.
- **Commercial Photo Upgrade Seam (optional post-PMF):** Foursquare Places Premium + FSQ OS Places only if user testing proves swipe cards need interior venue photos before tapping `.mapItemDetailSheet`.
- **International Sub-Country Regions (post-launch):** Drop simplified provincial/prefectural GeoJSON into the existing data-driven layer with zero user-data migration.

## Parked ideas

- Paid features and pricing.
- A 10–15 person campus pilot measuring first outing and repeat exploration.
- Multi-stop trails / expeditions chaining several unlocks.
- Optional sharing / friends overlays.

Deferred engineering work on the old backend lives in the
[old engineering backlog](old/engineering/planning/roadmap.md) until Stage 2
replaces it.
