# Old version: the app as implemented today

Everything under `docs/old/` describes the version of Horizon that the code in
this repository currently implements. It is "old" because the product is moving
to the [map-first vision](../vision.md), not because it is stale. Until a piece
of the new vision ships, these references remain accurate for the running app,
backend, and operations.

Keep these documents correct while their code exists. When a new-vision feature
replaces part of the old app, document the new behavior under `docs/` and trim
or delete the superseded old document in the same change.

## What the old app does

Horizon turns a user's interests, comfort-zone edges, city, budget, and
transportation preferences into personalized real-world quests. Quests can
include a place or be location-free. Users can request a curated set or describe
a quest of their own.

The flow is onboarding → swipe deck → one active quest → completion → Logbook.
Onboarding introduces the product, collects comfort-zone edges and practical
preferences, and teaches the swipe gesture. Passing left advances the deck.
Choosing right opens a confirmation; committing another quest returns the
previous active quest to the deck.

Completion requires a photo and accepts an optional journal entry. It opens the
completed story in Logbook. The app opens on the [Chicago demo](../design.md#chicago-demo)
after onboarding. Map's bookmark opens Quest. Explore and Logbook remain tabs.
Place search uses the onboarding city and requires no device location.

The visual language is an expedition dossier, with editorial typography,
layered surfaces, warm accents, physical cards, and restrained motion.
Onboarding and completion have their own celebratory choreography.

## References

| Reference | What it covers |
| --- | --- |
| [iOS product behavior](ios/product.md) | Onboarding, deck rules, quest lifecycle, completion, and product boundaries. |
| [iOS architecture](ios/architecture.md) | Persistence, services, lifecycle, and navigation. |
| [iOS design system](ios/design.md) | Visual language, components, motion, and interaction rules. |
| [iOS backlog](ios/backlog.md) | Deferred iOS work and engineering gaps. |
| [Engineering index](engineering/README.md) | Backend architecture, API contracts, observability, operations, and deferred backend work. |
