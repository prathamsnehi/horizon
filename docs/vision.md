# Horizon vision

Horizon turns the area around you into a map you uncover by going out and doing
sidequests.

The [Chicago demo](design.md#chicago-demo) previews the map on the first tab.
The live location and saved unlocks below are future work. See [existing
quest flows](old/README.md) for the current experience.

## The core loop

1. **Home is a map of your surroundings.** Areas you have explored are shown
   clearly. Everything you have not explored is very dim, almost not visible.
   The treatment is dimming, not fog.
2. **You get a sidequest in one of two ways.**
   - **Cards.** Sidequests arrive in the swipeable card interface the app
     already has. Each card is a sidequest near you, and doing it unlocks more
     of the area around you.
   - **Tapping the map.** Tap a dim area to get a sidequest there.
3. **Completing a sidequest unlocks its area and the vicinity around it.** That
   part of the map brightens and stays unlocked.
4. **Repeat.** Over time the map becomes a record of where you have been.

Everything Horizon does should serve this loop. Ideas that do not serve it yet
are listed under [parked ideas](roadmap.md#parked-ideas).

## What carries over from the old app

The old app already has most of the pieces except the map. These are reuse
candidates, not commitments:

- **Swipe deck.** Full-screen cards, left to pass without losing the card,
  right to choose with a confirmation. See the
  [old deck rules](old/ios/product.md#explore).
- **Sidequest generation.** The backend generates quests tied to real places,
  with coordinates, a photo, and travel estimates. See the
  [old backend](old/engineering/architecture/backend.md).
- **Completion and Logbook.** Completing requires a photo and allows a note;
  the Logbook keeps finished quests.
- **Private storage.** Quests and the profile live on the device and sync
  through the user's iCloud.

## What is new

- **A map home screen** centered on where the user is. The old app has no
  device location. It centers place search on a city picked during onboarding.
- **The dim layer and a saved record of unlocked areas.** Unlocked areas need
  to persist and sync the same way quests do.
- **Sidequests tied to areas.** Each sidequest needs to know which area it
  unlocks.
- **Tap-to-sidequest.** The backend can only generate around the profile's city
  today, so asking for a sidequest at a tapped spot needs a target location in
  the request.
- **Unlock on completion,** with a moment on the map that shows the area
  brightening.

## Open questions

Answer these as their [roadmap](roadmap.md) stage comes up:

- **What is an "area"?** A fixed grid cell, a neighborhood, or a circle around
  the sidequest's place. This decides how unlocking is stored and drawn.
- **How big is "the vicinity"** that a completed sidequest unlocks?
- **How dim is dim?** Almost invisible, but should streets stay faintly readable
  so people can orient?
- **Where can you tap?** Any dim area, or only areas within reach?
- **What if a tapped area has nothing good to do?**
- **One active sidequest at a time,** as in the old app, or several?
- **What counts as completing?** A photo (old app), being there, or both?
- **Do location-free quests still exist?** The old app has them, but they have
  no area to unlock.
- **What does onboarding need to ask** before the first map and cards? Does the
  old comfort-zone framing carry over?
