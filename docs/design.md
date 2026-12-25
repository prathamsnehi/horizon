# Screens and map states

## Design direction

The map is home. Explored places shine clearly against a dimmed veil at every
zoom level—from street-level satellite pockets up to US States, the 4 US Census
Regions, and the globe—so people can always see where they have been and where
they might adventure next.

- **Palette & surfaces:** Neutral surfaces (`AppBackground`, `AppSurface`) paired
  with adaptive warm coral-terracotta (`AppPrimary`) + accessible `AppOnPrimary`
  on UI chrome, and luminous warm peach (`AppMapAccent`) on always-dark
  satellite/fog/hero surfaces. Boldness tiers use a calm neutral-to-accent
  hierarchy (`Chill · Spontaneous · Adventurous`). Support light and dark modes,
  `Locale`-aware distance/radius formatting, and Dynamic Type up to `.xxxLarge`.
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
- **Street / city (`< 35 km`):** Seamless organic GPU cloud fog pockets
  that melt together when adjacent, distinct pin grammar—sculpted warm-peach
  teardrops for active pinned Sidequests (selected-only label chip), frosted
  obsidian countdown capsules for Live Drops (max 1 active), and completed
  memory pins that smoothly morph from quiet pearl dots into Apple Photos–style
  rounded photo thumbnails (and photo-stack clusters) up close. When the
  immediate neighborhood is mostly explored, initial open and re-center gently
  frame out (staying inside street fog) to keep the nearest dark edge or active
  pins visible.
- **US States, 4 US Census Regions & Globe (`>= 35 km`):** Unexplored land sits
  under a borderless dark veil (`strokeColor = nil`) across all non-US and US
  layers; explored regions lift cleanly to pure crystal-clear satellite Earth
  with frosted dark-material `%` pills (shown only when explored > 0% and wide
  enough on screen, smart-nudged away from pins and hiding behind the far side
  of the globe).

## Map demo

The six-city demo currently in the repository previews satellite imagery,
organic reveals, and globe flights using hardcoded city lists. Stage 3 replaces
it with the live world-scale map engine.

## Planned screens

| Screen | Purpose and content |
| --- | --- |
| **Home map** | Full-screen world map with dark-glass Area Selector pill, unified City/Region/Globe capsule switcher, bottom Active Quests pill + non-modal `ActiveQuestsTray` (`Pinned` vs. `Today's Live Drop`), `"Explore <Place>"` panned trigger, dim-fog `"Explore this spot"` callout, and zoom-morphing memory pins. |
| **Floating Sidequest card** | Content-hugging non-modal card docked above the tab bar for active pins, Live Drops (with countdown and dismiss), and dim-fog previews—showing place/mission info, 1-tap Directions & Apple Place Info, and **single-row photo upload → Unlock & Complete** transitioning directly into the fog-reveal wave. |
| **Explore deck** | 6-card swipe deck (shared by Tab 2 and the Map `"Explore <Place>"` modal sheet) with whisper-thin top progress bar, clean width-locked 3D satellite hero (unobstructed `Maps` attribution), optional Look Around inset, balanced Pass/Pin buttons, and top-bar morphing Undo toast. |
| **Logbook** | Calendar-day grouped archive of completed Sidequests with quiet world stats, `"Show on Map"` deep-links, full-bleed photo detail view, and the single Settings entry point. |
| **Settings** | Native inset-grouped `Form` sheet (Explore Area & mobility, Adventure Pace, Tastes, optional note, local reset) with seamless `Done` auto-commit when changed. |
| **Onboarding** | Fast 4-step flow: interactive tap-to-unlock native 3D satellite hero using the real fog shader, single-screen 2-column 8-taste grid, boldness/mobility/budget calibration, and starting Explore Area picker with action-triggered location access. |
