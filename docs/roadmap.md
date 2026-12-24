# Roadmap

[Vision](vision.md) · [Current assignment](todo.md)

| Stage | Outcome | Remaining work |
| --- | --- | --- |
| 1. Map look | Clear unlocked ground against dim surroundings. | Validate the [demo](design.md#map-demo) on device and plan location access. |
| 2. Unlocking | Explored areas survive relaunch and sync across devices. | Define area boundaries and follow the [CloudKit constraints](old/ios/architecture.md#persistence-and-identity). |
| 3. Cards unlock the map | Complete a nearby quest to unlock its area. | Connect the deck and completion flow to live location and saved areas. |
| 4. Tap the map | Request a quest for a dim area. | Add a target location to the [generation contract](old/engineering/architecture/api-contracts.md), client and backend together. |
| 5. Onboarding and first users | Get new users onto the map quickly and observe the first outing. | Shorten [onboarding](old/ios/product.md#onboarding) and introduce location permission. |

## Parked ideas

Revisit these after the core loop works.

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
