# Screens and map states

## Map demo

The demo uses fixed starting points and local quests so cities can be compared
at the same zoom level. Exploration lasts for the session, separately per city.
Only one quest can be active across cities. Restoring it leaves the current city
in view. Completing it saves a Logbook entry and returns to its city for the reveal.

Keep these visual constraints when changing the map:

- Keep the satellite view edge to edge, with the camera focus and Maps credit
  above the tab bar. On tall screens the globe may extend beyond the sides.
- Snapshots cover gaps while tiles load. The horizon, coastlines and city marker
  must stay aligned as the snapshot fades, even when safe-area insets change.
- Anchor fog to the ground. Screen hit tests can land on rooftops and make the
  mask drift during a pan. Keep streets faintly visible through the fog.
- Feather the edge outside unlocked ground. Overlapping reveals must never
  obscure a previously clear area.
- Touch interrupts flights. Reduce Motion skips flights and reveal waves and
  pauses the wind.

## Planned screens

| Screen | What to design |
| --- | --- |
| **Home map** | A full-screen map centered on the user. Unlocked areas are clear and everything else is very dim. Include a recenter control and one action that opens the sidequest cards. Show the active sidequest's destination if there is one. Keep Logbook and Settings reachable. |
| **Sidequest cards** | Reuse the old full-screen swipe deck. Each card shows the place, what to do there, and the area it would unlock, for example as a small map preview. Left passes; right chooses with a confirmation. Returning to the map keeps its position. |
| **Tap-to-sidequest** | Tapping a dim area offers a sidequest for that area, which the user can take or dismiss. Needs a loading state and a response for when nothing good is nearby. |
| **Active sidequest** | Adapt the old Quest view: place, short description, directions, and a complete action. The way back to it from the map should be obvious. |
| **Completion and unlock** | Reuse the old completion form. After it is submitted, return to the map, focus on the area, and brighten it. End with a quiet action to find the next sidequest. |
| **Unlocked place** | Tapping a completed place shows what you did there and links to its Logbook entry. |
| **Onboarding** | Short. Explain the loop, ask for location permission, and land on the real map with one clear next action. |

Keep the map legible on first open, when most of it is dim, and when markers
overlap. Check light and dark appearances, Reduce Motion and large text.
