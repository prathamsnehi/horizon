# Screens and map states

## Design direction

The map is home. Explored places shine clearly against a dimmed veil at every
zoom level—from street-level satellite pockets up to US States, the 4 US Census
Regions, and the globe—so people can always see where they have been and where
they might adventure next.

- **Palette and surfaces.** Use the single peach `AppPrimary` asset (#FFB693)
  for the app tint, pins, reveals and primary buttons in both appearances.
  Use dark `AppOnPrimary` labels on peach and semantic text colors on neutral
  surfaces. Keep system destructive roles. Support light and dark appearances,
  Dynamic Type and locale-aware units.
- **Motion & accessibility:** Use motion to keep people spatially oriented and
  respect `accessibilityReduceMotion` across every glow, beacon, and loading
  state. Newly unlocked areas should still stand out clearly with Reduce Motion
  enabled.
- **Native map-first card visuals:** Explore cards lead with a pitched 3D
  realistic satellite preview of the exact dim pocket the Sidequest unlocks,
  paired with an optional street-level Look Around badge and 1-tap access to
  Apple's native Place Info sheet (full photos, hours, ratings, directions).
- **Loading.** Show an indeterminate progress indicator in the existing card
  frame while finding suggestions. Explain a failed search where it happened
  and offer a retry without covering the map.

## Multi-scale map states

- **Day 1:** Street fog covers the Local map until the first Sidequest is completed.
- **Local (`< 12 km`):** Seamless organic GPU cloud fog pockets
  that melt together when adjacent, distinct pin grammar—sculpted warm-peach
  teardrops for active pinned Sidequests (selected-only label chip), frosted
  obsidian countdown capsules for Live Drops (max 1 active), and completed
  memory pins that smoothly morph from quiet pearl dots into Apple Photos–style
  rounded photo thumbnails (and photo-stack clusters) up close. When the
  immediate neighborhood is mostly explored, initial open and re-center gently
  frame out (staying inside street fog) to keep the nearest dark edge or active
  pins visible.
- **[City and Metro](city-metro.md)** dim unexplored ground and show visited
  cities or the visited metro at full satellite brightness after the first
  completion. The progress sheet tracks the full score and links to
  memories and discovery.
- **US States, 4 US Census Regions & Globe (from 650 km):** Unexplored land sits
  under a borderless dark veil (`strokeColor = nil`) across all non-US and US
  layers; explored regions lift cleanly to pure crystal-clear satellite Earth
  with frosted dark-material `%` pills (shown only when explored > 0% and wide
  enough on screen, smart-nudged away from pins and hiding behind the far side
  of the globe).

## Screens

- **Map.** New users can find a first Sidequest even when a Live Drop is
  present. The top-right location arrow returns to Local from any zoom level.
  It centers on the device location when available and otherwise uses the
  saved Explore area. The menu below offers City, Region and Globe. City
  follows the saved area. Zooming out of City reveals Metro when available.
  Tapping a pin opens a Sidequest, Live Drop or memory only in Local view.
  Tapping a cluster still zooms in. Pan and choose Explore This Area
  for a temporary deck. Tapping bare fog no longer starts discovery.
- **Active Quests.** The map’s top-left bookmark opens a dedicated screen at
  every zoom level, even with a single quest. Live Drops lead with a countdown.
  Pinned Sidequests show their boldness tier. Both sections show place imagery
  and activity duration, and support search by quest, place or city. With a
  location fix, each section sorts nearest first and shows straight-line
  distances. Location access is optional. Selecting a card returns to the map
  and opens its details. The empty state leads to Explore.
- **Quest details.** Show the activity, place, directions and photo actions.
  Place Info opens Apple’s sheet. Require a photo to unlock, with an optional
  note and reaction. Protect edits during photo loading and confirm before
  discarding a draft. Reveal the map after saving and dismissing the sheet.
- **Explore.** For You opens directly to recommendations across the saved
  city or metro. After setup only this tab changes the saved destination.
  Near Me requests location on tap and shows places within 2.5 km, with
  straight-line distances. Switching back restores the saved destination.
  If location is unavailable, keep manual destination search available.
- **Discovery card.** Search opens the last card from anywhere in a deck.
  Closing it returns to the same quest. Choose Coffee, Outdoors, Hidden Gems,
  Must-Sees, Food, Arts or Surprise Me and submit. Tap the selected pick again
  to clear it. Find More Sidequests uses the regular mix for that area.
  Map decks share the same card and keep their temporary area.
- **Swipe deck.** Preserve the card frame, image size,
  rotation, stack, thresholds, haptics and swipe timing. Omit swipe stamps.
  Pass and Pin use 64 pt targets with 60 pt spacing. Swiping left passes,
  swiping right pins with Undo, and Let’s Go pins and opens that exact quest.
  Explain what to do and why the place is interesting. Keep the unlock radius
  in details and omit distances measured from a search center.
- **Logbook.** Group photo memories by day. Open a memory for its gallery,
  journal and Show on Map action. An empty Logbook leads to Explore.
- **Onboarding and Settings.** Use native navigation, optional interests,
  a five-level pace picker and multiple selections for travel and spending.
  Setup ends with a city or its wider metro. Ask for location only on explicit
  request and always support manual search. Settings retains custom interests,
  personal notes, automatic saving and the destructive reset confirmation.
