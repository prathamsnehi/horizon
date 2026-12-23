# Screens and map states

The screens the [vision](vision.md) needs. Design the map first; everything else
hangs off it. The [current assignment](todo.md) is the first step.

## Map demo

After onboarding, Map opens at State and Washington in Chicago. Tap the
city name in the bottom sheet to compare locations at the same view level.
Each city has its own fixed starting dot, quest list and explored areas.

| City | Country view | Quests |
| --- | --- | ---: |
| Chicago | Contiguous United States | 24 |
| Singapore | Singapore | 6 |
| Lisbon | Mainland Portugal | 6 |
| Kyoto | Japan | 6 |
| Cape Town | South Africa | 6 |
| Sydney | Australia | 6 |

The map and sheet offer up to three destinations at a time. Chicago starts
with Chicago Theatre, Daley Plaza and Chicago Cultural Center.
Select a destination and tap **Complete quest**. The sheet collapses first,
then a wave of light reveals the new ground around the destination.
Reduce Motion skips the wave. Previously explored ground stays visible.
Only that pin is replaced, in catalog order, until no more quests remain.
The sheet lists completed places newest first. Reset clears only the
selected city. Relaunching returns to Chicago and clears all demo progress.

The Map tab uses one full-screen MapKit satellite view at every scale.
MapKit draws the ground and sky behind the header and under the sheet.
The sheet moves the camera focus and Maps credit without resizing the map.
Nearby starts tilted, with a 2D/3D toggle at street level. Country frames
the selected country. Globe uses a wide zoom corrected for latitude.
Earth can extend past the sides on tall screens. Drag to spin it or tap
the city marker to fly back.

Flights to or from a city take up to about 1.5 seconds. In-memory MapKit
satellite snapshots of the selected city and its surroundings fill
intermediate scales as tiles load. For Country and Globe landings, each
snapshot accounts for the space occupied by the sheet and status bar.
The horizon, coastlines and city marker should stay in place as the
snapshot fades. Country and Globe share a geographic center. Their zoom
duration depends on the distance between the presets.
Flights request the display's highest refresh rate. Touching the map
interrupts a flight. Reduce Motion jumps directly to the destination.

Streets and buildings are faintly visible through pale or blue-gray fog.
Unlocked blocks are fully clear. The soft transition lies outside the
unlocked area, and the reveal wave moves it outward without covering
streets that were already clear. Pins and the location dot stay above the
fog. The mask and Metal texture share a projection calculated from known
ground coordinates. Sampling screen points can hit rooftops and distort
the mask during a drag. Wind moves the clouds even while the map is still.
Low Power Mode reduces the wind refresh rate from 30 to 15 Hz.
Reduce Motion and serious thermal pressure pause the wind. Country and
Globe fade out the fog. A native polygon highlights explored ground as the
camera rises, with a single city marker when individual blocks become
too small to see.

The title sits directly on the map, with glass backgrounds confined to
the circular bookmark and 2D/3D controls.

One bottom sheet holds the quest count, city selector, Nearby, Country and Globe shortcuts,
and the three app tabs. Tap the quest heading or drag up to reveal the
labeled views and quest list. Tap Nearby or the Map tab to recenter on the dot.

The bookmark opens the original Quest screen. Accepting a card in Explore
opens the same screen. Its completion flow saves to Logbook. Map completions
never change saved quests, request location, or call quest generation.

## Screens

| Screen | What to design |
| --- | --- |
| **Home map** | A full-screen map centered on the user. Unlocked areas are clear and everything else is very dim. Include a recenter control and one action that opens the sidequest cards. Show the active sidequest's destination if there is one. Keep Logbook and Settings reachable. |
| **Sidequest cards** | Reuse the old full-screen swipe deck. Each card shows the place, what to do there, and the area it would unlock, for example as a small map preview. Left passes; right chooses with a confirmation. Returning to the map keeps its position. |
| **Tap-to-sidequest** | Tapping a dim area offers a sidequest for that area, which the user can take or dismiss. Needs a loading state and a response for when nothing good is nearby. |
| **Active sidequest** | Adapt the old Quest view: place, short description, directions, and a complete action. The way back to it from the map should be obvious. |
| **Completion and unlock** | Reuse the old completion form. After it is submitted, return to the map, focus on the area, and brighten it. End with a quiet action to find the next sidequest. |
| **Unlocked place** | Tapping a completed place shows what you did there and links to its Logbook entry. |
| **Onboarding** | Short. Explain the loop, ask for location permission, and land on the real map with one clear next action. |

## Map states

1. **First open.** Almost everything is dim. The user can still tell where they
   are.
2. **Sidequest chosen.** Its destination is marked on the dim map.
3. **Unlock.** The camera moves to the destination and the area brightens.
4. **Returning.** Earlier unlocked areas stay bright.
5. **Dim area tapped.** The offered sidequest appears without losing map
   context.

Every state needs readable light and dark appearances, a reduced-motion unlock,
and large text. Show what happens when unlocked areas or markers overlap.
