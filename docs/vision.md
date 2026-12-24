# Horizon vision

Horizon turns the world around you into a map you uncover by going out on
real-world **Sidequests**—built for people who dare to adventure.

The [map demo](design.md#map-demo) previews the satellite map on the first tab.
The live world-unlock loop, multi-scale regional progress, and clean-slate
Sidequest engine below are our active build plan. See
[existing quest flows](old/README.md) for the legacy app still in the repo.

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
- **Every unlock is earned.** The map starts **100% dim** on day one. Every
  patch of light and every memory pin comes from going out into the world.

## The core loop

1. **Home is a map of your world.** Unlocked ground shines clearly against a
   dimmed veil. Zooming out reveals smooth regional progress across
   **US States**, the **4 US Census Regions** (*Northeast, Midwest, South,
   West*), and **World Countries** with video-game-style floating `%` progress.
2. **Discover Sidequests anywhere—never locked to one city.**
   - **Curated deck (6 cards):** Blends **~2 Must-See Icons** and **~4 Personal**
     spots across `Chill`, `Spontaneous`, and `Adventurous`, silently
     pre-fetched for your active Explore Area—or triggered on demand anywhere
     you pan via **"Explore this area"** and the always-visible Area Selector.
   - **Tap the dark map:** Tap any dim spot to drop a **"Find Sidequests here"**
     callout for a targeted Sidequest right there.
   - **Daily Live Drops:** Time-sensitive Sidequests (expiring in **3–24 hours**,
     driven by weather, time of day, and mood) appear automatically on the map
     as optional glowing beacons.
3. **Pin multiple Sidequests & complete them effortlessly.** Pick multiple
   places onto your map at once. Tapping an active pin opens a lightweight card
   right over the map with **inline photo upload** (trust-based, zero GPS
   policing) and **"Unlock & Complete"** right near the top.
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
