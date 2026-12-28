# Horizon iOS

Follow the root guide and [build instructions](README.md). The filesystem-synchronized horizon group discovers source and resources automatically.

## Persistence and privacy

- Keep SwiftData fields optional or defaulted with no unique constraints. Use flattened primitives in predicates. WorldStore deduplicates the singleton profile.
- Keep thumbnails small and inline. Store each full photo as scalar external Data on a QuestPhoto child with inverse relationships. Never use an external array of images.
- Derive boldness and exploration from completions. Never sync mutable counters.
- Persist only exempt Apple place IDs, minimal first-party labels, coordinates and open region codes. Hydrate addresses, ratings and hours transiently. Keep provider photos out of CloudKit and Firebase.
- Keep MapKit imagery native. No scraping, Wikimedia or client Google keys in the app. AnonymousSession authenticates lazily. Prompt for location only on explicit action.

## UI and discovery

- Preserve card size, swipe thresholds, animation and haptics. Use AppPrimary for brand accents. Only Explore changes the saved area after setup.
- Replace only available non-Live-Drop cards for the requested area key. Preserve active pins, completions, other decks and timed drops.
- Keep SatelliteMap independent of keyboard insets. Route map panels through one native sheet. Present camera and place details from quest detail. Protect photo drafts and reveal only after save and dismissal.
- Use MKMultiPolygonRenderer with zero line width for regional overlays. Never mutate line width during drawing.
- See [map behavior](../docs/design.md), [city scoring](../docs/city-metro.md) and [architecture](../docs/architecture.md) for details.

Build the horizon scheme in full Xcode. Verify changed interactions and GPU map rendering with mobilebuildmcp when available. Report the build and scenarios exercised.
Keep the iOS Simulator visible during testing and shut down any simulator you booted when testing ends.
