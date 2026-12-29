# Horizon vision

Horizon turns the world around you into a map you uncover by going out on
real-world **Sidequests**—built for people who dare to adventure.

Map is home. Explore suggests places to pin, and Logbook keeps the memories
that unlock the map. See [screens and map states](design.md) and the [website walkthrough](../../hosting/docs/website.md).

## Brand soul

- **Adventure-first, never clinical.** Horizon is for exploring the physical
  world and carving your own path through a place—not self-help therapy or
  heavy RPG jargon.
- **Icons and your own path.** Truly exploring a place means hitting both its
  **Must-See** landmarks and discovering **For You** spots tailored to your
  tastes—never corporate chains like Target, Walmart, or Starbucks.
- **Adaptive boldness (`Chill · Spontaneous · Adventurous`).** Your boldness
  scales gently as you complete Sidequests, opening up more daring outings
  (which earn wider fog unlocks) while always keeping `Chill` options around.
- **Every unlock is earned.** Street fog covers the Local map on day one. Every
  patch of light and every memory pin comes from going out into the world.

## The core loop

1. **Home is a map of your world.** Unlocked ground shines clearly against a
   dimmed veil. Zooming out reveals smooth regional progress across
   **US States**, the **4 US Census Regions** (*Northeast, Midwest, South,
   West*), and **World Countries** with video-game-style floating `%` progress.
2. **Discover Sidequests anywhere—never locked to one city.**
   - **For You** recommends up to six places across a city or metro. It blends
     familiar landmarks and personal discoveries worth traveling for.
   - **Near Me** finds convenient stops from a location fix without changing
     the saved destination. Pan the map and choose **Explore This Area** for
     a temporary deck anywhere.
   - **Search** opens the discovery card anytime. It also appears at the end
     of the deck. Pick a theme for this search or ask for another mix.
   - **Daily Live Drops:** Time-sensitive Sidequests (expiring in **3–24 hours**,
     driven by weather, time of day, and mood) appear automatically on the map
     as optional glowing beacons.
3. **Save a place or head out now.** Pin saves the Sidequest and keeps the
   deck open. Let’s Go pins it and opens its sheet on the map. People can pin
   multiple places. Directions opens Apple Maps on request. A photo from
   the visit unlocks the place without requiring GPS.
4. **Watch your world open up.** Completing a Sidequest clears a **variable
   radius of fog** (scaled by outing scope, boldness, and local POI density),
   drops a **memory pin** (tiny visited dot at city zoom → Apple Photos–style
   photo thumbnail up close), and lifts your State, Region, and Country `%`.

## What carries over from the old app

- **Swipe deck physics** (`SwipeDeck` / `DeckStack`)—upgraded for instant
  multi-active pinning with an Undo toast instead of a single-quest swap modal.
- **Private iCloud storage**—profiles, Sidequests, unlocked footprints, and
  journal photos stay on-device and sync through the user's private CloudKit
  container.
- **Logbook**—permanent memory archive of completed Sidequests, deep-linked
  directly from map memory pins.
- **De-identified generation tracing** (`generation_samples`) and Firebase Auth
  + App Check.

## What is replaced or dropped

- **Dropped for v1:** Clinical `comfortZoneEdges` framing, location-free
  generic quests, `"Describe your own quest"` (`DescribeQuestScreen`), single-active
  quest restriction, heavy full-page active quest / completion screens, Google
  Places API, Groq, Cloud Tasks `pregen_cache`, and Firestore LLM admission
  locks.
- **Replaced with:** 100% native **Apple MapKit** discovery and visuals
  (3D satellite unlock previews, Look Around insets, `.mapItemDetailSheet`), a
  single unified `generateQuests` backend callable (`TokenRouter → Vertex AI`),
  and client-driven silent SwiftData pre-fetching.

## Settled product decisions

- **What is an "area" and how big is the vicinity?** Organic GPU-rendered fog
  pockets anchored to each completed Sidequest, sized dynamically from
  `~110 m` in dense urban cores up to `~3,000 m` in sparse/rural areas based on
  outing scope, boldness bonus, and local POI density.
- **How do I finish a city?** Complete 10–20 Sidequests depending on its size. Zoom out to discover neighbors and complete the [metro](city-metro.md) with 20–35 Sidequests across at least two cities. Zoom back in to relive individual memories.
- **How does regional exploration work?** US-first with full global support:
  bundled US 4 Census Regions (AK/HI included in West), 50 US States + DC, and
  World Countries lit by a forgiving saturating curve so even a handful of
  outings in one city creates visible regional progress.
- **Can Sidequests land in already-explored areas?** Yes—exact completed,
  active, and recently-passed spots are excluded, while ~1–2 cards per batch
  can still surface unvisited spots inside explored neighborhoods.
- **What counts as completing?** At least one photo (as a memory, never proof)
  plus an optional note and optional 1-tap intensity reaction; no GPS check.
- **Multiple active Sidequests?** Yes—pin multiple spots to the map at once.
