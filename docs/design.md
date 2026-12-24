# Screens and map states

## Design direction

The map is home. Explored places shine clearly against a dimmed veil at every
zoom level—from street-level satellite pockets up to US States, the 4 US Census
Regions, and the globe—so people can always see where they have been and where
they might adventure next.

- **Palette & surfaces:** Neutral surfaces (`AppBackground`, `AppSurface`) and
  a warm peach accent (`AppPrimary`) for unlock waves, active Sidequest pins,
  and explored region glows. Support light and dark modes and Dynamic Type up
  to `.xxxLarge`.
- **Motion & accessibility:** Use motion to keep people spatially oriented and
  respect `accessibilityReduceMotion` across every glow, beacon, and loading
  state. Newly unlocked areas should still stand out clearly with Reduce Motion
  enabled.
- **Native map-first card visuals:** Explore cards lead with a pitched 3D
  realistic satellite preview of the exact dim pocket the Sidequest unlocks,
  paired with an optional street-level Look Around badge and 1-tap access to
  Apple's native Place Info sheet (full photos, hours, ratings, directions).
- **Minimalistic, premium loading:** Most Explore sessions open instantly via
  silent background pre-fetching. When a live wait does happen (panning to a
  new city or tapping dim fog), use calm, non-blocking states—an in-place
  morphing glass pill + subtle target ring on the map, or a sculpted curating
  card inside the deck frame—never a heavy blocking spinner.

## Multi-scale map states

- **Day 1:** 100% dim map until the first Sidequest is completed.
- **Street / city (`< 35 km`):** Seamless organic GPU fog pockets that melt
  together when adjacent, subtle active Sidequest pins, pulsing Live Drop
  beacons, and completed memory pins that smoothly morph from tiny visited dots
  at city zoom into Apple Photos–style rounded photo thumbnails up close. When
  the immediate neighborhood is mostly explored, initial open and re-center
  gently frame out (staying inside street fog) to keep the nearest dark edge
  or active pins visible.
- **US States, 4 US Census Regions & Globe (`>= 35 km`):** Unexplored land sits
  under a dark veil; explored regions lift the darkness to reveal satellite
  Earth framed by a subtle warm peach glow and floating video-game `%` labels
  (shown only when explored and wide enough on screen, hiding cleanly behind
  the far side of the globe).

## Map demo

The six-city demo currently in the repository previews satellite imagery,
organic reveals, and globe flights using hardcoded city lists. Stage 3 replaces
it with the live world-scale map engine.

## Planned screens

| Screen | Purpose and content |
| --- | --- |
| **Home map** | Full-screen world map with Area Selector pill, `"Explore this area"` trigger, dim-fog tap callout, active & Live Drop beacons, and zoom-morphing memory pins. |
| **Floating Sidequest card** | Non-modal card docked above the tab bar for active pins, Live Drops (with countdown), and dim-fog previews—showing essential place/mission info, 1-tap Apple Place Info, and **inline photo upload + Unlock & Complete** that transitions directly into the fog-reveal wave. |
| **Explore deck** | 6-card swipe deck (shared by Tab 2 and the Map `"Explore this area"` modal sheet) blending `MUST-SEE` and `FOR YOU` Sidequests across `Chill · Spontaneous · Adventurous`, with 3D unlock previews and instant multi-active pinning + Undo toast. |
| **Logbook** | Chronological archive of completed Sidequests, photos, notes, and exploration milestones, deep-linked from map memory pins. |
| **Settings** | Lightweight editor for tastes, starting boldness, mobility, budget, default Explore Area, optional notes, and local reset. |
| **Onboarding** | Interactive ~45-second flow: tap-to-unlock hero using the real fog shader, 8-card taste swipe deck (with early `"Done"` after ≥ 2 picks), boldness/mobility/budget calibration, and starting Explore Area picker with action-triggered location access. |
