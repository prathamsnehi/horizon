# iOS agent guide

This file applies to everything under `ios/`. Follow repository-level guidance
first, then use this file for iOS-specific work.

## Read only what the task needs

- Product direction & settled decisions: `../docs/vision.md`
- Screens, interaction & visual design: `../docs/design.md`
- World-unlock architecture blueprint: `../docs/architecture.md`
- Client/backend payloads and errors: `../docs/api-contracts.md`
- Build stages & active checklist: `../docs/roadmap.md` and `../docs/todo.md`
- Backend implementation: `../functions/src/`

Do not create a second API contract under `ios/`. When a wire shape changes,
update `../functions/src/types.ts`, `../docs/api-contracts.md`, and
`horizon/Core/Services/CloudFunctionService.swift` together.

## Project facts

- Project, scheme, and app target: `horizon`
- SwiftUI; iPhone only; minimum deployment target iOS 18.6
- Swift 5 language mode with approachable concurrency and default MainActor
  isolation enabled in the Xcode project
- SwiftData mirrored to the user's private CloudKit database
- Firebase Auth, App Check, and callable Cloud Functions through
  `firebase-ios-sdk` 12.15+
- `horizon/` is a filesystem-synchronized Xcode group. New Swift files and
  bundled resources (such as `Resources/WorldAtlas/*.geojson.lzfse`) beneath
  it are discovered automatically; do not add manual PBX file entries.

Source layout:

- `horizon/App/` — app entry point (`horizonApp.swift`) and 3-tab shell (`MainTabView.swift`)
- `horizon/Core/Models/` — CloudKit-safe `Quest`, `QuestPhoto`, `UserProfile`, `BoldnessProgression`, `RegionProgress`, `MapAtlas`, `ProfileVocabulary`, `ProfileDraft`, `ValidationLimits`
- `horizon/Core/ViewModels/` — `WorldStore`, `MapScreenModel`, `CompletionFlowModel`, `OnboardingFlowScreenModel`, `SettingsScreenModel`
- `horizon/Core/Services/` — `CloudFunctionService`, `MapKitDiscoveryService`, `PlaceSnapshotService`, `MKMapItemHydrator`, `ExplorePrefetcher`, `ExploreAreaSearch`, `WorldAtlas`, `PhotoCache`, `AnonymousSession`, `LocalDataReset`
- `horizon/Resources/WorldAtlas/` — LZFSE-compressed US states, 4 US Census regions, and world countries GeoJSON
- `horizon/Views/<Feature>/` — `Map`, `Explore`, `Logbook`, `Onboarding`, `Settings`
- `horizon/Views/Components/` — reusable app-wide UI

## Load-bearing invariants

- **CloudKit-safe SwiftData:** Every stored property on `Quest`, `QuestPhoto`, and `UserProfile` must be optional or defaulted, with zero `@Attribute(.unique)` constraints. Full-resolution journal photos live as scalar `@Attribute(.externalStorage) var imageData: Data?` on child `QuestPhoto` records (never `[Data]`); `Quest.coverThumbnailData` holds only a tiny ~200 px inline JPEG for zero-fault map pins and Logbook rows. `UserProfile` is a singleton deduplicated by `WorldStore`.
- **Predicate safety:** Flattened primitive fields (`statusRaw`, `areaKey`, `discoveryKindRaw`, `boldnessTierRaw`) are used in `#Predicate` queries; avoid enum/nested-struct predicates on iOS 18.
- **Attachment 6 hygiene:** Persist only Apple's exempt `MKMapItem.Identifier.rawValue` plus minimal first-party labels (`placeDisplayName`, `locality`, coordinates) and offline open-data region codes. Never persist Apple street addresses, hours, ratings, or photos in CloudKit or Firebase. Re-hydrate live place details transiently via `MKMapItemHydrator` for `.mapItemDetailSheet`.
- **100% Native MapKit visuals:** Swipe cards render pitched 3D realistic satellite `MKMapSnapshotter` unlock-pocket heroes and optional storefront `MKLookAroundSnapshotter` corner badges via `PlaceSnapshotService`. Do not introduce web scraping, Wikimedia, or client-side Google Maps keys.
- **Multi-active Sidequests:** Users may pin multiple `.active` Sidequests to the map simultaneously alongside daily time-limited Live Drops (`3h–24h`). Replacing an area batch deletes only unaccepted `.available` non-Live-Drop cards for that `areaKey`, leaving `.active`, `.completed`, and other areas untouched.
- **Derived boldness & progress:** Effective boldness (`Chill · Spontaneous · Adventurous`) and US/Global regional `%` are derived deterministically in `WorldStore` from completed Sidequests—never stored as mutable counters on `UserProfile`.
- **Map & modal choreography:** `SatelliteMap` uses `.ignoresSafeArea(.all)` so keyboard focus never jumps the camera. Use one native map sheet for the pinned list, quest details and panned deck. Present camera and Place Info from the detail sheet. Protect unfinished photo drafts, then reveal only after successful save and dismissal. Change the saved area in Explore after setup. Preserve Explore card size, gesture thresholds, animation and haptics. Use the AppPrimary asset for all brand accents. Use vanilla `MKMultiPolygonRenderer` (`lineWidth = 0`) for regional overlays—never mutate `lineWidth` inside `draw(_:zoomScale:in:)`.
- **Auth & privacy:** Authentication is anonymous and lazy (`AnonymousSession`); `request.auth.uid` is the sole server identity. App Check is temporarily disabled during development and tracked as a required pre-prod blocker in `../docs/todo.md`. Location access (`CurrentAreaLocator`) is strictly action-triggered—never prompt passively on launch.

## Development and verification

From the repository root, compile with:

```bash
xcodebuild \
  -project ios/horizon.xcodeproj \
  -scheme horizon \
  -destination 'generic/platform=iOS Simulator' \
  CODE_SIGNING_ALLOWED=NO \
  build
```

Verify visual layout and GPU fog/regional rendering on an iOS Simulator when available (`mobilebuildmcp`). Report the exact build and interactive scenarios exercised.
