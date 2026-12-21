# Horizon documentation

Docs are split into the new direction and the old app.

- **New** (`docs/`): the map-first rebrand and the [Chicago demo](design.md#chicago-demo).
- **Old** (`docs/old/`): the app, backend, and operations as the code
  implements them today. These stay accurate until new work replaces them.

## New: the rebrand

| Doc | What it covers |
| --- | --- |
| [Vision](vision.md) | The core loop, what carries over, what is new, and open questions. |
| [Screens and map states](design.md) | What to design for the map, cards, and unlock. |
| [Roadmap](roadmap.md) | Build stages, notes from the old code, and parked ideas. |
| [Current assignment](todo.md) | The next small task. |

## Old: the app as implemented

| Doc | What it covers |
| --- | --- |
| [Old version overview](old/README.md) | What the current app does, and the index of old references. |
| [iOS docs](old/ios/product.md) | Product behavior, [architecture](old/ios/architecture.md), [design](old/ios/design.md), and [backlog](old/ios/backlog.md). |
| [Engineering](old/engineering/README.md) | Backend, API contracts, observability, operations, and backend backlog. |

When a new feature ships, document it under `docs/` and trim the old document it
replaces in the same change.

Supporting media lives in the repository's [media directory](../media/).
