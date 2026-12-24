# Horizon documentation

Docs are split into the new direction and the old app.

- **New** (`docs/`): the map-first world-unlock direction, architecture, and
  5-stage build plan.
- **Old** (`docs/old/`): the app, backend, and operations as the code
  implements them today. These stay accurate until new work replaces them.

## New: world-unlock overhaul

| Doc | What it covers |
| --- | --- |
| [Vision](vision.md) | Brand soul, core loop, settled product decisions, and what changes. |
| [Screens and map states](design.md) | Design direction, multi-scale map states, and planned screens. |
| [Architecture](architecture.md) | Locked technical decisions across iOS, MapKit, Metal fog, and backend. |
| [Roadmap](roadmap.md) | The 5 build stages, v1.1/v1.5 follow-ups, and parked ideas. |
| [Current assignment](todo.md) | Active Stage 1 checklist and carry-forward device checks. |

## Old: the app as implemented

| Doc | What it covers |
| --- | --- |
| [Old version overview](old/README.md) | What the current app does, and the index of old references. |
| [iOS docs](old/ios/product.md) | Product behavior, [architecture](old/ios/architecture.md), [design](old/ios/design.md), and [backlog](old/ios/backlog.md). |
| [Engineering](old/engineering/README.md) | Backend, API contracts, observability, operations, and backend backlog. |

When a new feature ships, document it under `docs/` and trim the old document it
replaces in the same change.

Supporting media lives in the repository's [media directory](../media/).
