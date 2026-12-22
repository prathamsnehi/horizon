# Roadmap

Stages for building the [vision](vision.md). The current stage is **1. Map
look**, and the [task list](todo.md) holds its current assignment. Expand a
stage when it becomes active and update its status as work is reviewed.

| Stage | Outcome | Status |
| --- | --- | --- |
| 1. Map look | A home map of real surroundings where unexplored areas are very dim and one unlocked area is clear. | The Chicago demo has three rotating offers and animated unlocks. The quest-map variant anchors drifting fog to the map. Live location pending. |
| 2. Unlocking | Decide what an area is and how big a vicinity is. Save unlocked areas so they persist and sync. | Upcoming |
| 3. Cards unlock the map | Cards offer sidequests near the user. Completing one unlocks its area. This is the first full loop on an iPhone. | Upcoming |
| 4. Tap the map | Tapping a dim area returns a sidequest there. | Upcoming |
| 5. Onboarding and first users | A short onboarding that lands on the map, then the loop in front of real people. | Upcoming |

## Notes from the old code

These are what each stage changes in the [old implementation](old/README.md):

- **Stages 1 and 3** need device location. The app requests no location access
  today. The demo uses Mapbox in Chicago. MapKit is already used
  for the city picker and quest place maps.
- **Stage 2** adds a new persisted record of unlocked areas. It must follow the
  old SwiftData/CloudKit rules in
  [iOS architecture](old/ios/architecture.md#persistence-and-identity).
- **Stage 3** can mostly reuse the old deck, generation, and completion. It
  needs sidequests centered on the user's location and linked to the area they
  unlock.
- **Stage 4** is a wire-contract change: generation needs a target location.
  Update the backend, the iOS client, and the
  [API contract](old/engineering/architecture/api-contracts.md) together.
- **Stage 5** replaces the old onboarding. Its edge deck and questionnaire are
  described in [iOS product behavior](old/ios/product.md#onboarding).

## Parked ideas

Earlier fog-map planning included the ideas below. They are not part of the
vision now. Revisit one only when the core loop works and it clearly helps.

- Focusing on introverted locals who feel nervous going somewhere new alone.
- A 10–15 person campus pilot measuring a first outing and a second one within
  two weeks.
- Matching sidequests to the time someone has available, including travel.
- Unlock size that grows where places are sparse and shrinks downtown.
- Pointers on the map for available sidequests.
- An "Explore farther" option for distant cards.
- Paid features and pricing.

Deferred engineering work on the old backend lives in the
[old engineering backlog](old/engineering/planning/roadmap.md).
