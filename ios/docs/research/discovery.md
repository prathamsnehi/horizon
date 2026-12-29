# Discovery and photography follow-up

**Deferred until City and Metro ship.** No provider, paid plan or photo source has been selected. Keep the map, scoring and discovery geography independent of the photo pipeline. See the [benchmark and simulator instructions](../../../scripts/place_benchmark/README.md).

## What Horizon should do

Find an experience worth leaving home for, then light up the map with a memory. Keep game-like percentages and a simple flow. Offer local favorites or essentials through a lightweight intent menu, plus optional natural-language search. Let the user choose intent even at home. Interests can guide selection without extra onboarding questions. Reserve room for exceptional surprises. Prefer fewer strong picks to filling six slots with ordinary places.

A memory belongs to a completed Sidequest. Use one primary photo, optional extras, no bulk import. Private photos never seed the public catalog. A separate future **I’m Here** map action could identify a meaningful nearby destination, offer Change Place and create a spontaneous Sidequest with the same credit. Only use current location on explicit action, roughly 100 m in dense neighborhoods to 500 m in quieter areas. This is separate from the saved Explore area and the City work.

## Evidence

The blind Apple/Foursquare trials in Minneapolis, Saint Paul and San Francisco disappointed on selection and imagery. The satellite previews came from the benchmark presentation. They did not measure each provider’s venue photo library. The [curated trial](../../../scripts/place_benchmark/curated.html) used researched destinations and linked editorial or venue imagery. It was a hand-checked prototype, not an automated recommendation engine or permission to reuse those photos.

- Twin Cities local study and coffee: George Latimer Central Library, Spyhouse at the Emery, FRGMNT at Open Book and FIKA all pinned. Backstory North Loop was already known and pinned.
- San Francisco essentials and unexpected places: The Interval, Presidio Tunnel Tops and Sightglass pinned. Cable Car Museum passed but still considered a good suggestion. Delah was known and pinned.
- Seven of eight new stops pinned by one reviewer. The two anchors are excluded. This changed both selection and imagery. Compare identical venues and copy in the next photo test, then hold images fixed to compare ranking. Include additional users and unfamiliar cities.

## Proposed catalog experiment

Research high-quality local lists, venue pages and independent guides. Use AI to propose a specific reason to go and a doable task, verify branch, location, existence and access against independent sources, deduplicate, store provenance and refresh dates. Reject unverified claims. Keep rights to place facts, text and images separate. Seed popular cities, expand on demand, share verified records across requests, batch and deduplicate work, refresh stale fields only, and rank locally by intent, travel preferences and novelty. Benchmark curated lists, existing open datasets and retrieval before paying for repeated research.

Investigate direct venue permission, commercial libraries, compatible open licenses, and paid provider APIs. Track the exact branch, photographer, source, credit, permitted uses, expiry, caching and removal policy. Prefer a real view of the experience over aerial photography. Allow exceptional destinations without a photo occasionally. A licensed catalog with a Google fallback is a hypothesis, not a decision.

## Google proof of concept

The earlier prototype requested Places photo media directly. The current standalone SwiftUI trial resolves the first text match, then displays Google’s component. Check name and address before judging. Keep the simulator key restricted to its bundle and the two services in the benchmark instructions. No app credentials or provider photos in source control.

- Standard compact media includes the Maps action and Google attribution. Advanced compact supports empty main and corner actions, a flush theme and a media search query. Attribution and the lightbox remain. No raw image is returned by the widget.
- Backstory’s filtered interior plants photo suited the task better. The Interval’s default room photo beat the filtered group shot. The library exterior loaded. Review the other matches and try branch ambiguity, empty results, offline behavior, dark mode and latency.
- Review [action customization](https://developers.google.com/maps/documentation/places/ios-sdk/advanced-place-details-ui-kit), [attribution](https://developers.google.com/maps/documentation/places/ios-sdk/policies) and [service terms §§15–16](https://cloud.google.com/maps-platform/terms/maps-service-terms) for the actual billing jurisdiction. UI Kit has explicit non-Google map support. Do not assume ordinary Places media or search content has the same permission when connected to MapKit. Do not extract widget photos, hide credit, or assume catalog storage rights.

Before rollout compare cost per active user at realistic traffic and free-tier thresholds. Separate one-time research and licensing per verified place, refresh and storage, from recurring search, widget impressions, filtered media, image delivery and retries. Measure cold versus warm cities and repeated swipes. Include engineering effort, source quality, coverage, attribution friction and cache restrictions. Recheck provider pricing at decision time.

## Deferred infrastructure ideas

Compare regional Overture and OpenStreetMap packs with semantic retrieval. Check each license before mixing data. Test dense, suburban, rural and international regions. For assets with explicit storage rights, consider immutable CDN paths with source, attribution, expiry and removal records. Cache negative lookups briefly. Bound cold starts with rate limits and a spend cap. Measure demand and review the architecture and wire contract before introducing a new production collection or provider.
