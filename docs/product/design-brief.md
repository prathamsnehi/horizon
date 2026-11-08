# Fog-map redesign UI brief

Proposed screen scope for the local pilot, based on the [redesign decisions](redesign.md). Design the map and its completion reveal first, then the onboarding that introduces them.

This brief covers the full design scope. The [current assignment](../todo.md) starts with one map composition. Pending interaction ideas are recorded in the [roadmap](../roadmap.md#choices-to-revisit-as-we-reach-them).

## Screen and UI checklist

| Surface | What to design |
| --- | --- |
| **Home map** | A full-screen map with fog, subtle available-quest pointers in fogged and cleared areas, completed waypoints, a recenter control, and one primary action. When a quest is active, distinguish its pointer and provide a way to reopen it. Keep Logbook and Settings reachable. |
| **Quest selection** | Keep the existing swipe deck full-screen. Offer three or four nearby options, including places inside cleared areas. Show the place, what makes it worth trying, and an estimated total time including travel. Left passes for now; right opens the existing confirmation. One quest is active at a time. The map-to-deck interaction is still being discussed. |
| **Active quest** | Adapt the existing quest view. Keep the place, short description, timing, directions link, swap action, and completion action. Let people explore the destination in their own way. Returning home shows the active quest on the map. |
| **Completion and reveal** | Reuse the current completion form, which requires a photo and offers an optional note. On successful submission, return to the map, focus on the destination, lift the fog, and place its waypoint. Finish with a quiet “Find another quest” action. |
| **Completed waypoint** | Tapping a completed marker opens a compact preview with the place name, completion date, and an action to open the existing completed-quest detail. |
| **Onboarding** | Rework the introduction and handoff around the map. Retain the profile questions needed to personalize quests while designing a shorter, coherent first-run experience. |

## Map states across the design stage

1. **First open.** A fog-covered local map with enough place and street context to orient. Subtle quest pointers suggest destinations to explore. Make the starting action clear.
2. **Quest accepted.** The destination remains identifiable under fog. A compact active-quest card gives users a clear way back to its details.
3. **First reveal.** The camera focuses on the destination. Fog recedes around it and a completed waypoint appears. The journey there stays outside the reveal.
4. **Returning home.** Previous clearings and completed waypoints remain visible, with a clear action to choose the next outing.
5. **New waypoint inside a clearing.** Completing another destination in a revealed area adds its own marker and a brief celebration.
6. **Place selected.** Show the completed-waypoint preview without losing map context.

Include a reduced-motion version of the reveal, readable light and dark appearances, and large text. Show how nearby markers behave when they overlap.

## Onboarding frames

- **The promise.** Preview a foggy map becoming a personal record of small adventures. Show an approachable outing someone can imagine doing.
- **Personal fit.** Reuse the existing preference questions, including what makes someone hesitate, interests, city, and practical constraints. Review their length and sequence as part of the redesign.
- **The handoff.** Briefly show how choosing a card, completing an outing, and revealing the map connect. Land on the real home map with one clear next action.

The map demonstration is a preview. The user's own map starts fogged and records completed Horizon quests. Familiar places can be passed in the deck.

## Supporting states and open choices

Design a loading state while quests are prepared, retry after failure, and a useful response when the local options cannot fit the available time. Keep the active quest recoverable if the completion form is closed or saving fails. An interrupted reveal should settle into the completed map state.

Two design choices remain open: how users enter their available time, and how large a destination clearing should be. Wider reveals in sparse areas and tighter ones downtown are the current hypothesis. For older quests without a mapped destination, show completion and return to the map with the completed story reachable in Logbook.

The pilot starts with a nearby reachable area offering several experiences. Explore farther is a later addition. The proposed flow is onboarding → home map → swipe deck → active quest → completion → map reveal.
