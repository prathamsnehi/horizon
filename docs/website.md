# From personal quests to a map you uncover

The original [quest flow](old/ios/product.md) asked what someone avoided. The
[map-first app](vision.md) asks where they would like to explore. The public
site follows one real outing from discovery to a memory on the map.

| Part of the experience | Earlier Horizon | Map-first Horizon |
| --- | --- | --- |
| First launch | Pick comfort-zone edges and a home city, then wait for quests. | Try a fog reveal, swipe to express tastes, set boldness, budget and mobility, and pick an area. |
| Home | A deck and a single commitment, with a separate demo map. | A satellite map starts under fog. Explore and Logbook sit beside Map. State, US region, and country progress appears as you zoom out. |
| Discovery | Curated or self-described quests, including activities without a location. | Explore mixes landmarks and personal picks at real places. Search another area, tap the fog, or try a time-limited Live Drop. |
| Choice | Accepting a second quest replaced the first. Passing kept the card in rotation. | Swipe right to pin several outings with undo. Passing gives the place a cooldown. |
| Completion | A separate flow saved photos and a reflection. | Add a photo to the map card. A note and difficulty reaction are optional. Completion clears a variable patch of fog and creates a memory pin without checking GPS. |
| Progress | A private archive of past commitments. | The Logbook links back to the map. Completed outings drive regional progress and adaptive boldness. Private SwiftData and iCloud storage carry over. |
| Generation | Separate generation paths, Google Places and server-side pre-generation. | Native MapKit discovery and previews, on-device prefetching, and one [generateQuests contract](api-contracts.md) with TokenRouter and Vertex AI. |

The [tab shell](../ios/horizon/App/MainTabView.swift),
[WorldStore](../ios/horizon/Core/ViewModels/WorldStore.swift),
[Explore workflow](../ios/horizon/Views/Explore/ExploreScreen.swift), and
[completion model](../ios/horizon/Core/ViewModels/CompletionFlowModel.swift)
implement this experience. The main change landed in `ffc1d44` and merged
in `579b933`.

## Public site

- [Home](../hosting/src/routes/Home.tsx) starts with the value of a photo
  unlock and the existing TestFlight invitation. The photo pins illustrate
  example outings. Their route is decorative and does not plot GPS positions.
- [How it works](../hosting/src/components/site/Tour.tsx) follows one Chicago
  outing in four silent clips. Visitors [pin a Sidequest](../hosting/public/showcase/explore.mp4),
  [clear the fog](../hosting/public/showcase/unlock.mp4),
  [revisit the Logbook](../hosting/public/showcase/logbook.mp4), and
  [zoom out](../hosting/public/showcase/globe.mp4).
- At 860px and wider the phone stays pinned as the visitor scrolls. The
  section reserves 320vh per step. Scrolling in either direction selects
  a frame within each equal interval.
  The phone and caption trade sides at each boundary.
- Below 860px the four steps stack in document order. Each phone loops its
  clip inline when at least 20% visible and pauses offscreen. Reduced motion
  uses posters on both layouts. Posters also cover loading and media errors.
- The Three.js [globe](../hosting/src/components/site/globe.ts) loads separately.
  Static renders cover loading and browsers without WebGL. The terrain and
  compass load as their sections approach. Fonts and media are served locally.
- [Privacy](../hosting/src/routes/Privacy.tsx) describes current data flows.
  Keep the invitation and beacon in [links.ts](../hosting/src/lib/links.ts).
  The admin console and Firebase SDK remain separate lazy chunks.

## Recording notes

Recorded from the `horizon` scheme with MobileBuildMCP on an iPhone Air
simulator running iOS 27.2, in dark appearance. An isolated copy used the
[in-memory preview store](../ios/horizon/Core/PreviewSwiftData.swift) with a
six-card Chicago deck and a sample river photo. A temporary driver called
the app's existing pin, focus, completion, Logbook and camera actions.
These are actual app views with staged data. No live account or location was
needed. The shipping app has no capture mode.

The capture build slowed the swipe, map reveal, Logbook scroll and camera
flight. MobileBuildMCP’s AXe recorder targeted 30 fps at half resolution
for the map and Explore clips. A separate full-resolution recording
shows the completed bridge entry in the Logbook. The exports play the
recorded frames at 60 fps with brief holds for reading. Each 420 × 912
MP4 has a matching JPEG poster, no audio, a fast-start H.264 stream and
a keyframe at least every eight frames for backward seeking.
Check both directions, offscreen pausing, blocked playback, reduced motion,
narrow screens and the no-WebGL fallback before publishing.

## Artwork

The night texture is a northern crop of the 2016 color map in
[NASA Earth Observatory’s Black Marble collection](https://science.nasa.gov/earth/earth-observatory/earth-at-night/maps/),
using Suomi NPP VIIRS data. The WebGL shader supplies the atmosphere and sunrise.

The built-in image generator produced the travel artwork for
[alps.webp](../hosting/public/earth/alps.webp),
[river.webp](../hosting/public/earth/river.webp),
[fuji.webp](../hosting/public/earth/fuji.webp), and
[surf.webp](../hosting/public/earth/surf.webp). The Chicago image also serves
as a sample journal photo in the recording. The generation prompt was

> Create one square full-bleed travel photography texture atlas in a precise 2x2 grid with NO margins, frames, gaps, graphics, lettering or labels. Each of the four square quadrants is an exquisite vivid candid analog film photo from a different travel memory. Make each read instantly at thumbnail scale with one strong focal point, high contrast, realistic details, warm sunlight. Top left: a tiny lone backpacker in an orange jacket facing the sunlit jagged Italian Dolomites in a lush alpine meadow, dramatic blue sky. Top right: cinematic sunset Chicago skyline seen from a bridge looking down the Chicago River, golden light on skyscrapers, peach sunset. Bottom left: vermilion Japanese pagoda with Mt Fuji behind and pink cherry blossoms framing the view in spring, natural daylight. Bottom right: a surfer holding a board walking into the surf at a glowing apricot sunset, palm fronds in foreground and blue water. All quadrants are the same exact square size. No white space.
