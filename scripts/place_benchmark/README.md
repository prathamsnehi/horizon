# Blind place comparison

Run from the repository root on macOS with Swift, MapKit and Python 3.9 or later. No Python packages are needed.

Put the raw [Foursquare Service API Key](https://docs.foursquare.com/developer/docs/manage-service-api-keys) in the ignored root `.env` as `FOURSQUARE_SERVICE_KEY=` followed by the key. A matching environment variable takes precedence. MapKit needs no key.

```sh
python3 scripts/place_benchmark/benchmark.py --check-mapkit
python3 scripts/place_benchmark/benchmark.py --compare
python3 scripts/place_benchmark/benchmark.py --reveal RUN_ID
```

The comparison makes six [Foursquare searches](https://docs.foursquare.com/fsq-developers-places/reference/place-search) per city, up to 18 billable calls. Use `--city "Saint Paul"` to limit a run. The Apple check uses only MapKit. Run in a private terminal. Provider results go to stdout. Only the shuffled answer keys are written to the ignored answers directory.

Vote A, B, tie or neither per city before revealing. Judge which stops you'd actually visit. Flag generic or off-topic picks. Labels describe search intent, with no guarantee of quality, independence, opening hours or popularity. The bookstore query is a sample interest.

Both providers get identical English queries and centers. Take the first distinct in-range name among the first ten returned per query. Empty slots stay empty. MapKit uses native search order. Foursquare sorts food by rating, landmarks by popularity and other results by relevance. Distances are straight-line kilometers within a 7 km circle, which can cross municipal borders. The Twin Cities have separate centers. This tests provider suggestions before Horizon's ranking and AI writing. It does not evaluate production data rights or costs.

Run offline tests with `python3 -m unittest discover -s scripts/place_benchmark`.

## Local visual ballot

Open `answers/horizon.html` in your browser to compare the original three city pairs from run `bdf9dc25`. The standalone ballot contains the source mapping for the reveal, so vote before inspecting its source. Selections stay in browser storage when available. It does not use an API key or change any app data.

The rendered file and reviewed inputs stay local in the ignored `answers/` directory. The template alone has no provider data. For this session, `preview.swift` took the name, center and distance of each pick via JSON on stdin and returned one MapKit result per line. After checking matches, `python3 make_preview.py` combines that session's ballot, prompts, answer key and two preview passes into the offline file. New runs need their own match review and prompts.

## AI-first trial

Open [the second round](curated.html) in a browser with internet access. It links directly to venue and publisher images, with photo credits and visit sources in each card. The two fixed decks reflect different requests, local study and coffee spots in the Twin Cities and San Francisco highlights with an interest in technology. The first round is unchanged.

Pin or pass, then use My picks to copy the feedback. Backstory and Delah are known preferences and excluded from the new-pick tally. The trial tests a manually verified AI selection and real photography together. It cannot isolate which change affected preference. There is no live ranking, photo licensing for production, or connection to the Horizon account.

## Google photo trial on iPhone Simulator

[GooglePreview](GooglePreview/Preview.swift) is a standalone SwiftUI experiment. It uses the same ten destinations as the AI-first trial. No production app, account or map is involved.

1. In a billing-enabled Google Cloud project, [enable Places API (New)](https://developers.google.com/maps/documentation/places/ios-sdk/get-api-key). Also enable [Places UI Kit](https://console.cloud.google.com/apis/library/placewidgets.googleapis.com). Allow both APIs and iOS bundle `com.prathamsnehi.horizonplacespreview` on the test key. Put `GOOGLE_PLACES_IOS_KEY=...` in the ignored repository-root `.env`. The launcher passes it to the simulator process at launch.
2. Boot an iPhone simulator running iOS 18.6 or later. Find its ID with `xcrun simctl list devices booted`. From the repository root run `python3 scripts/place_benchmark/GooglePreview/run.py SIMULATOR_UDID`. After building, use `--skip-build --card 6 --mode check` to start on The Interval. Google requests may incur charges.
3. Use **Check place** to verify the first text-search match before judging the photo. **Photo** requests just the media field. **Filtered · Pro** asks Google to rank media using the phrase below the card. The Pro preview also removes the Maps action and places the photo flush with the card while retaining Google’s attribution. Compare whether the result helps you picture the visit. Use the arrows or city menu to navigate. Pin and Pass only affect this session.

Google renders the [compact view](https://developers.google.com/maps/documentation/places/ios-sdk/place-details-ui-kit) with its own attribution and lightbox. The preview never exports photos. The [service terms](https://cloud.google.com/maps-platform/terms/maps-service-terms) distinguish UI Kit from ordinary Places API content when combining it with other maps.
