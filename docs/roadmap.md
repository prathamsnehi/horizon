# Fog-map redesign roadmap

Current stage is **1. Design the core experience**. The [task list](todo.md) holds the current assignment. Expand each stage when we reach it and update progress as work is completed.

Future stages are intentionally brief. Add detail as each becomes active. Their status tracks delivery of the redesign. The existing app and backend provide the starting implementation.

| Stage | Outcome | Status |
| --- | --- | --- |
| 1. Design the core experience | Settle the fog map, quest pointers, quest selection, active quest, and completion reveal. Fit onboarding around that journey. | In progress. Start with one composition of the map, fog, a clearing, and available-quest pointers. |
| 2. Check maps and place data | Verify fog, markers, reachable places, and travel estimates against the existing app and backend. | Upcoming |
| 3. Build a working prototype | Connect the screens with sample quests and try the full flow on an iPhone. | Upcoming |
| 4. Connect real data and persistence | Adapt quest generation, place information, completion, and saved exploration progress into a working end-to-end flow. | Upcoming |
| 5. Run the local pilot | Test with the campus cohort, measure first and second outings, and address what gets in the way. | Upcoming |

Use the [redesign direction](product/redesign.md) and [UI brief](product/design-brief.md) for scope. Review map and data feasibility before polishing the visual design. The existing [engineering roadmap](engineering/planning/roadmap.md) covers deferred technical work on the current system.

## Current phase decisions

- The map is home, with fog, destination clearings, and available-quest pointers visible in both fogged and cleared areas.
- Preserve the full-screen swipe cards and one active quest. The connection between map pointers and cards remains open.
- The current assignment is one rough composition of the base map, fog, a clearing, and three or four available-quest pointers. Review that composition before assigning the next small step.

Update these working decisions as the design develops. Record completed work in the task list and advance the phase when its outcome is achieved.

## Choices to revisit as we reach them

- **Map and cards.** The latest proposal is an Explore more button on the map that opens the existing full-screen deck, with a small preview on each card of the area its quest would reveal. What tapping an available pointer does is still open. Preserve the map's position when returning from the deck.
- **Map progression.** Design active and completed markers, the completion reveal, overlapping destinations, and the returning-user state after reviewing the basic map composition. Exact clearing sizes and how they vary with place density are open.
- **First-use setup.** Decide how users supply their available time, then rework onboarding and the first-deck handoff around a feasible nearby outing.
- **Maps and data.** Check local map rendering, destination coordinates, place coverage, and realistic travel estimates against the current implementation before choosing changes. Define how completion saves the map's revealed areas and waypoints.
- **Pilot and later scope.** Set the pilot protocol and continuation criteria using the agreed first-outing and two-week second-quest signals. Explore farther follows the local pilot. Recruitment beyond campus and future paid value remain open.

Keep these items brief until the corresponding stage or design decision is active. Promote a small piece into the task list after reviewing the current assignment.
