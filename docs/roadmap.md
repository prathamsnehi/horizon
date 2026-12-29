# Roadmap

[Vision](../ios/docs/vision.md) · [Screens & design](../ios/docs/design.md) · [Architecture](../ios/docs/architecture.md) · [Current assignment](todo.md)

The [public website](../hosting/docs/website.md) features a Three.js globe, four Chicago walkthrough clips and the updated privacy policy.

| Milestone | Status | Details |
| --- | --- | --- |
| 1. Data model and adaptive boldness | Done | [SwiftData, private CloudKit and progress](../ios/docs/architecture.md) |
| 2. Discovery and generation | Done | [MapKit discovery](../ios/docs/architecture.md#2-discovery-and-native-previews) and [Functions](../functions/docs/architecture.md) |
| 3. World map | Done | [Fog, memory pins and regional progress](../ios/docs/architecture.md#3-world-scale-multi-zoom-map-engine) |
| 4. Map, deck and Live Drops | Done | [Discovery, Active Quests, pinning and photo completion](../ios/docs/design.md#screens) |
| 5. Onboarding | Done | [First launch and area selection](../ios/docs/architecture.md#4-map-ux--onboarding) |
| 6. Native iOS redesign | Done | [Map sheets, Explore and Logbook](../ios/docs/design.md) |
| 7. City and Metro | Release QA pending | [Independent scores, boundaries, memories and citywide discovery](../ios/docs/city-metro.md) |
| 8. Explore discovery | Live QA pending | [City and metro For You, Near Me and seven quick picks](../ios/docs/design.md#screens) |

## Place recommendations

The [discovery trials](../scripts/place_benchmark/README.md) compare Apple Maps and Foursquare, then test curated Sidequests with venue photography in the Twin Cities and San Francisco. Resume the [photography and catalog investigation](../ios/docs/research/discovery.md) separately before choosing a provider.

## Planned post-v1 (v1.1 / v1.5)

- **Apple Intelligence (`FoundationModels`) — Private Logbook Story Chapters (v1.1):** On-device 2-sentence city/trip chapter recaps in Logbook once Apple Intelligence hardware is available for real thermal/memory QA alongside satellite `MKMapView`.
- **Live Local Events Provider (v1.5):** Plug real concerts, pop-up markets, and festivals into the v1 Live Drop slot.
- **International Sub-Country Regions (post-launch):** Drop simplified provincial/prefectural GeoJSON into the existing data-driven layer with zero user-data migration.

## Parked ideas

- Paid features and pricing.
- A 10–15 person campus pilot measuring first outing and repeat exploration.
- Multi-stop trails / expeditions chaining several unlocks.
- Optional sharing / friends overlays.
