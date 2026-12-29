# City and Metro

## Experience

The top-right location arrow returns to the close, tilted Local map with individual unlocks. It centers on the device location, falling back to the saved Explore area. When the first location fix arrives, the camera recenters once unless the user has already moved on. Only Explore changes the saved place. After selecting a destination, choose
the city or its wider metro. For You uses that boundary. Existing profiles
default to the city. Metro discovery also probes the largest population
center inside the boundary so suburban searches can reach downtown.

The menu below the arrow offers City, Region and Globe. City frames the saved municipality, ignoring distant offshore fragments only for camera fit. Zooming out of City enters Metro automatically where neighboring municipalities are available. The city sheet also offers an accessible zoom action.

Tap the percentage for progress and private memories. Tap a memory to open its existing detail. Explore Somewhere New uses the same deck, swipe behavior, pinning and Let’s Go flow. MapKit probes include the selected point and the wider municipality. The travel preference boosts nearby candidates without excluding farther stops inside the city. The callable still accepts distances only up to 100 km. A separate city cache key prevents replacement of the neighborhood deck. In Metro, tap a neighboring city on the map or search Explore Nearby Cities to open its temporary deck.

## Game rules

Scores measure Sidequests, not literal percent of surface area. Only completed Sidequests count, including historical completions. The app tests their coordinates against the current atlas on device. Each quest ID counts once per scope. No new stored counters, profile fields, backend payloads, or changes to state, country and globe scoring.

- City targets are 10 below 50 km², 15 below 250 km² and 20 otherwise. City progress is completed count divided by target, capped at 100%.
- Metro targets are 20 below 1,500 km², 25 below 6,000 km², 30 below 15,000 km² and 35 otherwise. Up to 80 points come from Sidequests inside the metro, plus 10 per distinct municipality up to two. The same Sidequest can contribute at both scales. At the count target, a single municipality tops out at 90%.
- Street fog fades from 8.5 km to the start of City at 12 km. Metro starts at 1.35 times the city camera fit. Regional shading takes over from 550 to 650 km. Street pockets remain intact when zooming back in.
- City leaves each visited municipality in the current atlas at natural brightness, including visited neighbors. Metro does the same for the whole metro after its first completion. Shading over unexplored ground reaches 50% opacity. Subsequent completions raise the score without changing the shading.

## Geography and limits

The [builder](../../scripts/build_city_atlas.py) compresses the [2024 US Census cartographic boundary files](https://www.census.gov/geographies/mapping-files/time-series/geo/cartographic-boundary.html) for places and core-based statistical areas, including micropolitan areas. [GeoNames cities5000](https://download.geonames.org/export/dump/) provides global settlement centers and population under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). The app uses simplified polygons, not survey-grade boundaries. Census places can include designated places.

Outside the US, the service requests country-level metadata and a simplified administrative layer from [geoBoundaries gbOpen](https://www.geoboundaries.org/) (Runfola et al., 2020, [doi:10.1371/journal.pone.0231866](https://doi.org/10.1371/journal.pone.0231866)). It prefers municipal layers and otherwise uses an available local administrative unit. The sheet identifies the dataset source and license. The host sees the country code and standard connection metadata. No quest, photo or precise coordinate is sent to this provider. Cache files refresh after 30 days with stale fallback. The layer selection skips 8,000+ unit layers and decoding rejects downloads of 24 MB or more.

Data quality and levels vary by country. For missing boundaries the app estimates a settlement area from population or uses the selected locality. Outside Census coverage, Metro is a nearby population hub and surrounding catchment, not an official commuting boundary. An estimated area is labeled in its sheet. With no identifiable neighboring city, skip the Metro band instead of creating an impossible target. Changes in data availability or boundaries may change derived progress. Review high-density and sparsely populated areas before launch.

## Verification

From the repo root on macOS, run the following. Omit the network flag for offline US checks.

```sh
dir=$(mktemp -d)
cp ios/horizon/Resources/WorldAtlas/*.cities "$dir/"
swiftc scripts/verify_city_atlas.swift ios/horizon/Core/Models/{CityProgress,RegionProgress}.swift ios/horizon/Core/Services/{CityAtlasService,WorldAtlas}.swift -o "$dir/verify"
"$dir/verify" --network
```

The [Swift checks](../../scripts/verify_city_atlas.swift) exercise Twin Cities scope separation, two-city completion, San Francisco isolation and optionally Amsterdam. Simulator QA uses a Chicago fixture to keep real account history untouched. Run physical-device checks for panning, antimeridian cities, large country downloads, and private CloudKit sync before release.
