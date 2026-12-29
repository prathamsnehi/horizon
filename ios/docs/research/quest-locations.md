# Better places for Horizon Sidequests

Research and proposed experiments · 28 December 2026 · No product or API changes

**Keep MapKit for the world map. Fix which candidates survive, show the reason to visit before the swipe, and test a small set of independently sourced places with real photos.** Google’s most economical fit is the standard Places UI Kit for iOS. It can answer “what does it look like?” inside a Google-rendered view. Horizon needs separate evidence for “what should I do there?” and for the location it keeps in the Logbook.

This assessment uses the current code and published terms and prices. There is no live provider comparison, usage sample, negotiated contract or measured conversion lift behind the estimates. A Chicago example below uses published venue information. Choose an actual launch area for the test.

## What a better card would say

For someone who chose parks and trails, wants an indoor option in the rain and enjoys photography, try this at **Garfield Park Conservatory, Chicago**.

> **Find a forest in the water**  
> In the Fern Room, frame the lagoon so the reflection fills the bottom half of the picture. Take a second shot from farther along the path and see which leaves disappear.  
> **Why here** · An indoor lagoon gives you a nature photo even in the rain.  
> **Allow 25 minutes inside** · Ticket required · Check admission and availability

The [conservatory’s room guide](https://garfieldconservatory.org/gardens/indoor-gardens/) supports the physical detail. The activity and duration are editorial suggestions. Its [visit page](https://garfieldconservatory.org/visit/) distinguishes Chicago resident admission from other admissions, recommends reservations and lists Tuesday closures. For a Tuesday outing, suppress this option if the current schedule confirms closure. For a free-only user, verify eligibility or choose a different venue. Never infer residency from GPS. A generic park tag, a rating, or a photo cannot resolve those conditions.

Use a rights-cleared Fern Room image with a caption and credit if available. Otherwise show a clearly labeled exterior or the unlock map. Do not illustrate an actual venue with a synthetic interior. An optional place panel can show live details separately. A Google gallery may show an entirely different room.

## Where relevance gets lost today

The [area flow](../../horizon/Core/Services/ExplorePrefetcher.swift) asks for four short queries, runs broad and personal searches on the phone, then sends up to 18 candidates for up to six Sidequests. The [functions prompt](../../../functions/src/utils/prompts.ts) sees user preferences and history, but each place row contains just an ID, name, category, distance, fog status, iconic flag and domain. Density data in the [wire payload](../../horizon/Core/Services/CloudFunctionService.swift) supports unlock math. No row identifies the matched interest or a verified attraction. The [server](../../../functions/src/services/questService.ts) checks IDs and drops invalid or duplicate selections. It cannot recover a venue filtered out on the phone.

| Finding in the current code | Effect and proposed fix |
|---|---|
| [Discovery](../../horizon/Core/Services/MapKitDiscoveryService.swift) appends broad results first. `deduplicate` keeps the first hit. | A café found again by “coffee roaster” can lose the entire +28 interest bonus. Merge matches, alternate IDs and source ranks before scoring. Preserve query intent even on fuzzy duplicates, with conservative same-venue checks. |
| The global category guard rejects `.store`, even after a targeted shop query. The [taste picker](../../horizon/Core/Models/ProfileVocabulary.swift) explicitly offers indie shops. | Allow stores in relevant retail searches, retain chain and utility checks, and avoid equating a website with independence. A two-label domain parser also collapses unrelated UK shops under `co.uk`. |
| The area path uses only the first two or three of four queries, then marks all four recent. The Live Drop path asks for two and uses the first. `targetTier` is dropped during search. | Choose the most complementary interests first. Rotate ties, use a spare query if the pool is weak and mark only attempted queries recent. Pass the intended difficulty into the activity choice. |
| A normal Spot search with at least four clean candidates never runs a personal query. Its broad search omits shops. Rural escalation ultimately searches “park”. | Measure personal coverage as well as result count. Trigger one targeted search when no strong match exists. Prefer a relevant fallback and make expansion explicit. |
| Any qualifying park, theater or marina can get +20 and become a Must-See. Unexplored terrain gets +24 and sometimes +8 more. | A routine park can beat a direct taste match. Require a credible reason for Must-See status. Rank relevance first, then apply fog as a tie-breaker. Allow six personal picks if nothing merits the label. |
| Distance outside the mobility radius loses a bonus but is never rejected in the final ranking. Spacing can discard strong neighbors on a walkable block. | Enforce an explicit travel or search limit from the intended origin. Relax spacing before relaxing travel constraints. Treat a tap as the center of discovery. Ask for an origin only when estimating a trip. |
| [History](../../horizon/Core/Models/BoldnessProgression.swift) averages stored distances from the search center or tap and calls that typical travel. [Local time](../../horizon/Core/Services/CloudFunctionService.swift) comes from the device. | Omit learned travel until a real origin or explicit preference exists. Use destination-local day and time for remote searches. Keep “from search center” distinct from an ETA. |
| Area reuse checks a coarse coordinate key, card count and a 24-hour freshness window. [Settings](../../horizon/Views/Settings/SettingsScreen.swift) saves edits without invalidating that key. | Changing transport or interests can leave the previous deck visible. Compare a local preference revision and radius before reuse or accepting a late response. Preserve pinned and completed quests. |
| [SwipeQuestCard](../../horizon/Views/Explore/Components/SwipeQuestCard.swift) shows an aerial preview and optional street inset. The generated `whyHere` appears in the [completed briefing](../../horizon/Views/Logbook/Components/CompletedBriefingSection.swift). | Show a concrete reason before Pin or Pass. Suppress generic fallback text and unsupported claims. Keep Place Info one tap away. |

These are code paths that can cause weak decks. Their incidence needs measurement.

## How to choose the six

1. **Represent intent before searching.** Separate hard requirements such as free-only or a maximum walk from tastes such as bookstores and a preference for something unusual. A selected transport mode alone does not define a strict trip limit. Treat “right now” differently from “save for later”. Keep private notes and history out of provider queries. Generate short search terms from allowed categories, with a small curated fallback vocabulary.
2. **Keep reasons for every hit.** Match by stable ID and merge the matching queries. Record which interest each query targeted and its result rank. A query hit is evidence of relevance, never proof of a specific amenity. Use broad discovery for coverage and for users without strong interests.
3. **Check feasibility before ranking.** Remove repeats, closed businesses, clear conflicts and unverifiable hard requirements. For a timed visit check likely arrival plus activity length against closing time, including intervals crossing midnight. Missing hours means unknown. Check a route only for finalists when an origin is available by user action. Do not infer step-free access, cost, safety or a performance from a category.
4. **Build a varied shortlist.** Give priority to direct interests and specific supported activities. Include new categories and neighborhoods second. Start with four direct matches, one local standout and one adjacent discovery. Fill flexibly, limit repeated activity types and avoid a quota for landmarks. A shorter honest deck is preferable to a generic filler card. Keep a calm option. For Spot prioritize closeness to the tap. For Live Drops prioritize feasibility within the remaining window.
5. **Write from evidence.** For data Horizon has rights to use, keep venue facts with a source URL, date checked, validity window and allowed uses. Let the writer choose a reviewed fact ID and propose an action that uses it. Validate the ID against that venue. Render volatile facts directly from current data. Without specific evidence, offer a category-appropriate action or skip the candidate. Preserve the existing PID validation. A future payload change must update Swift, TypeScript, validation, tests and the [contract](../../../functions/docs/api-contracts.md) together.
6. **Learn from choices.** Explicit “too far”, “too pricey”, “already know it” and “wrong kind of place” should have different effects. Keep a plain pass weak. Learn locally from pins, completions and **exposures** so a frequently shown category does not dominate by volume. Let users reset this history.

### Search examples for the eight current tastes

Treat these as starting hypotheses. Localize the vocabulary for each market. Try one term at a time and use a second only when the first leaves a gap.

| Selected interest | Search examples | What would make this pick worth showing |
|---|---|---|
| Cafes & local food | coffee roaster, public market | A public tasting counter or several stalls to compare. Check whether buying something is required. |
| Parks & trails | botanical garden, nature preserve | A named public entrance and one verified feature along a route that fits the time available. |
| Arts & landmarks | sculpture garden, art gallery | A specific work or architectural detail visible to visitors. Confirm temporary exhibits are still on. |
| Indie shops & markets | used bookstore, record shop | A distinctive collection or shop activity. Keep two great stores on the same block when walking. Verify ownership before claiming independence. |
| Live music & energy | jazz club, music venue | A dated event with start time, entry policy and ticket information before proposing a show tonight. |
| Quiet hidden corners | reading garden, poetry library | A place to sit or read. Avoid promises about crowds and noise. |
| Unfamiliar cuisines | Ethiopian restaurant, Georgian bakery | A cuisine the user explicitly wants to try. Rotate choices against recent outings and verify any named dish. |
| Spontaneous & offbeat | pinball arcade, print studio | A specific activity available to walk-ins. Check whether it actually requires a booked class. |

For a user who selects three interests, choose two complementary queries for the first pass and reserve the third for gaps. Keep search and verification separate. For instance, finding a print studio does not establish that it runs public workshops.

## Google integration choices

### 1. Most useful first experiment with MapKit

Google’s [service-specific terms, sections 15 and 16](https://cloud.google.com/maps-platform/terms/maps-service-terms) explicitly allow **Places UI Kit** with a non-Google map. The [standard iOS components](https://developers.google.com/maps/documentation/places/ios-sdk/places-ui-kit-overview) include media and reviews when available. Google charges for the component query, including the necessary underlying data and photos. Advanced controls raise the price. Start with standard.

- **For an existing place**, show [Place Details](https://developers.google.com/maps/documentation/places/ios-sdk/place-details-ui-kit) on a deliberate tap. Compact can show a photo, rating count, open status and price. Full can show a gallery and reviews. Keep the Google attribution visible. A reload can bill again. Avoid instantiating it in the [card prewarmer](../../horizon/Core/Services/PlaceSnapshotService.swift) or per SwiftUI redraw.
- **For discovery**, try a separate [Place Search](https://developers.google.com/maps/documentation/places/ios-sdk/place-search-ui-kit) list using one user-selected theme and an independently provided area. It supports text and nearby requests. Changing the request can bill again. Run on submit, never on every pan or keystroke. This lets users judge whether Google surfaces more appealing options. Keep the rendered results inside the component.
- **Resolve identity conservatively.** Apple IDs and Google IDs are different. For a pilot, use independently curated venues with verified Google place IDs. A coordinate query can hit the wrong tenant in a mall. Omit Google details if identity is uncertain. Do not bulk crosswalk Apple results. Another option is a user-selected Google result within the component. Keep its ID for Google views. Do not turn widget content into permanent quest data.
- **Account for the engineering decision.** The [iOS guide](../../AGENTS.md) currently requires native MapKit visuals and excludes client Google keys. A UI Kit trial needs an explicit change to that decision, the [iOS SDK and restricted key](https://developers.google.com/maps/documentation/places/ios-sdk/get-api-key), applicable SDK/API and bundle restrictions, quota controls and a privacy review. Check [App Check support](https://developers.google.com/maps/documentation/places/ios-sdk/app-check) for the selected SDK path. The existing [callable](../../../functions/src/controllers/quests.ts) has enforcement disabled. Backend rate limits do not protect direct SDK calls.
- **If no SDK change is wanted**, a user-triggered [Google Maps URL](https://developers.google.com/maps/documentation/urls/get-started) can open an independently known venue without an API key. This gives users another way to inspect photos outside Horizon. It supplies no data to the card.

### 2. If Horizon needs Google-grounded recommendations

Google provides [Maps Experience agent tools](https://developers.google.com/maps/ai/maps-experience-agent-tools) through REST or MCP. This is the Google path to test when a model needs place evidence. Use a separate, on-demand answer such as “Find a rainy-day activity near this neighborhood” with an independently supplied location. Start with at most five results and no extended details. More than five or extended details triggers [Pro](https://developers.google.com/maps/billing-and-pricing/sku-details/places). Limit tool calls in code.

The [special permission in section 10](https://cloud.google.com/maps-platform/terms/maps-service-terms) requires a tightly controlled display. Preserve the answer, include [Google source links and attribution](https://developers.google.com/maps/ai/maps-experience-agent-tools/attribution), and avoid extraction, rewriting, mixing in other content, or saving it as quest history. The limited evaluation and chat retention exceptions do not establish a general Logbook right. Verify retention and training behavior of every LLM route, including fallback, before sending any content. Keep the answer separate from the Apple map. The UI Kit exception applies to that component.

An [agentic data visualization token](https://developers.google.com/maps/ai/agentic-data-visualization-token) can waive eligible UI Kit views for places in that response for 10 minutes on the same project. The iOS guide lists GooglePlacesSwift 11.4.0 and eligible detail and list components. Search components and raw Places API calls remain separate. Do not budget for a second free gallery after the window expires.

### 3. If building a separate Google search experience

The ordinary [Maps terms, section 3.2.3](https://cloud.google.com/maps-platform/terms) and [Places policies](https://developers.google.com/maps/documentation/places/web-service/policies) constrain use with or near non-Google maps, derivatives, prefetching and storage. Outside the EEA terms, use a compliant Google map or a genuinely independent map-free experience with attribution. A different tab alone is no assurance. The [EEA rules](https://developers.google.com/maps/comms/eea/places) depend on billing address and project circumstances, impose different permitted uses, and also distinguish UI Kit. Confirm the actual agreement before launch.

**Horizon has a direct conflict beyond the map display.** [Quest creation](../../horizon/Core/Services/ExplorePrefetcher.swift) passes coordinates to [WorldAtlas](../../horizon/Core/Services/WorldAtlas.swift) for region assignment and saves coordinates, names and locality. Google explicitly lists point-in-polygon analysis using Places coordinates as disallowed. Place IDs can be retained, while standard Places lat/lng caching is limited to 30 days under section 15. Replacing the map renderer alone does not resolve these issues. Keep independently sourced identity, coordinates, unlock logic, copy and photo rights for durable quests. Do not feed ordinary Places reviews or summaries into the current generator.

For a permitted standalone comparison, make **one search per intent**, then show the included results. Avoid paying for a details call for every candidate.

| Need | Suggested request and caveat |
|---|---|
| A particular taste | [Text Search](https://developers.google.com/maps/documentation/places/web-service/text-search) with a specific phrase such as “used bookstore”, a rectangular location restriction and one page of up to 20. A bias may return results outside the area. Use strict type filtering only for reliable types. |
| A varied group near one point | [Nearby Search](https://developers.google.com/maps/documentation/places/web-service/nearby-search) with a circle, selected types and up to 20 results. Try distance for a tap and popularity for broader browsing. A mixed query can favor the most common category. |
| Budget and availability | Text Search supports `openNow`, `minRating` and `priceLevels` as filters. The rating filter rounds up to half stars. Price filters can remove unsupported types, including parks. Open now cannot verify an entire outing. Test filters before paying for displayed fields. |
| A known Google ID | [Place Details](https://developers.google.com/maps/documentation/places/web-service/place-details) with only `id,photos,attributions` uses the IDs Only tier. Text Search IDs Only does **not** include photos or human-readable names. A free list of IDs cannot establish the right branch or a good match. |
| One custom photo where permitted | [Place Photos](https://developers.google.com/maps/documentation/places/web-service/place-photos) needs a fresh photo resource name. Fetch the visible image at display size on demand. Do not cache names or build a photo mirror. Show required author and provider attribution. Smaller dimensions save bandwidth at the same request price. |

Use [explicit field masks](https://developers.google.com/maps/documentation/places/web-service/usage-and-billing). The highest requested tier sets the search price. For a custom display test, start with `places.id,places.displayName,places.primaryType,places.businessStatus,places.photos,places.attributions` (Pro). Add `places.rating,places.userRatingCount,places.currentOpeningHours,places.priceLevel` only when shown (Enterprise). Reviews, editorial summaries, live music and outdoor seating trigger Enterprise + Atmosphere. Missing attributes are unknown. A high average from a handful of reviews is weak evidence. Never require popularity for a niche interest.

## Google cost model

[Global pay-as-you-go list](https://developers.google.com/maps/billing-and-pricing/pricing) and [billing triggers](https://developers.google.com/maps/billing-and-pricing/sku-details/places), USD. Each SKU has a monthly free allowance shared across the billing account. Text and Nearby are separate SKUs. Rates below apply after free usage through 100,000 events per SKU. Excludes other account traffic, India pricing, discounts, tax, LLM tokens, Firebase, bandwidth and engineering.

| Operation | Free per month | Next 1,000 | Cost at 10,000 calls |
|---|---:|---:|---:|
| Standard UI Kit search or details, shared Query SKU | 10,000 | $1 | $0 |
| Advanced UI Kit | 5,000 | $5 | $25 |
| Maps Grounding Essentials | 10,000 | $7 | $0 |
| Maps Grounding Pro | 5,000 | $14 | $70 |
| Text Search or Place Details, IDs Only | Unlimited | $0 | $0 |
| Text or Nearby Search Pro | 5,000 | $32 | $160 |
| Text or Nearby Search Enterprise | 1,000 | $35 | $315 |
| Text or Nearby Search Enterprise + Atmosphere | 1,000 | $40 | $360 |
| Place Details Essentials / Pro | 10,000 / 5,000 | $5 / $17 | $0 / $85 |
| Place Details Enterprise / + Atmosphere | 1,000 each | $20 / $25 | $180 / $225 |
| Place photo media | 1,000 | $7 | $63 |

**At 10,000 six-card decks a month**, a standard UI Kit search plus one standard detail view per deck costs $10. One Enterprise Text Search plus one raw photo per deck costs $378. Loading all six photos instead costs $728 total. Buying Pro search and then Enterprise details on six places costs $1,340 before media. A single Enterprise search already includes the relevant fields. The cheapest way to learn about coverage is a small interactive pilot inside unused free allowances.

At higher volume, check [subscriptions](https://developers.google.com/maps/billing-and-pricing/subscriptions). For a single Pro search SKU the $1,200 plan breaks even at 42,500 monthly searches and includes up to 250,000 combined eligible calls. Enterprise search and raw photos are excluded. Included SKUs lose their usual free caps. Standard UI Kit alone at 100,000 requests costs $90 on demand. Do not buy a plan for this pilot.

Count real queries, retries, reloads and pages. A user opening a saved deck need not trigger search again. Do not port launch prefetching to paid services. Instrument counts by SKU, set quotas where available, add application limits and a kill switch, and reconcile billing against forecasts. Route any web-service experiment through a separately protected backend integration. Keep provider credentials and private user data out of logs.

## Independent place and photo sources

- **Apple today.** [Apple Place Cards](https://developer.apple.com/videos/play/wwdc2024/10097/) already provide live details and Apple documents persistent Place IDs. Promote the existing place button and enlarge Look Around where it genuinely shows the location. Label it Look Around. Street imagery cannot establish an interior. Audit the current storage of MapKit-derived names and coordinates, plus downstream transmission, against [Attachment 6](https://developer.apple.com/support/terms/apple-developer-program-license-agreement/) before expanding it. Renaming those values as first-party data does not establish rights.
- **Durable discovery.** [Overture Places](https://docs.overturemaps.org/guides/places/) offers IDs, point geometry, taxonomy, source information and existence confidence under permissive licenses. Pilot a small regional extract with source and license notices. Deduplicate independent records and check freshness. Existence confidence says nothing about how delightful a place is. Budget for updates and hosting. Treat venue features and photography separately.
- **Images and facts.** Start with 30–50 places in one test area. Obtain one venue-approved or commissioned image per place, two distinctive facts, a current visit link and applicable access restrictions. Track image license, attribution, expiry, permitted crops and takedown status. Verify permission independently of a public webpage. Keep personal Logbook images private. For venues without permission, use a native preview or permitted provider view.
- **Commercial coverage.** [Foursquare search](https://docs.foursquare.com/fsq-developers-places/reference/place-search) and [photos](https://docs.foursquare.com/fsq-developers-places/reference/place-photos) merit a coverage test if a partner can grant the necessary rights. The [published Pro rates](https://docs.foursquare.com/developer/reference/upcoming-changes) start at $15 per 1,000 after 500 free. Confirm photo pricing, display, storage and AI rights separately. For live music, use a dated organizer feed or a licensed [event search](https://developer.ticketmaster.com/products-and-docs/apis/discovery-api/v2/) with status and start time. An event image is not necessarily a venue image.

## Decide with a small test

1. **Measure candidate loss first.** Exercise a dense neighborhood, a suburb and a sparse town across the eight onboarding interests, two time windows and two transport profiles. That is 96 scenarios. Use synthetic fixtures for repeatable ranking tests, including a duplicate coffee roaster, a targeted store, a nearby chain, a remote map tap and an expired ticket claim. Compare fresh sessions on device. Record counts by stage, broad reason codes and latency. Never log names, coordinates, search strings, notes, photos or raw results.
2. **Compare baseline and revised MapKit discovery with the same presentation.** Have local reviewers flag at least one genuinely worthwhile pick in the first three, repeated activities, false Must-Sees, infeasible trips and unsupported claims. Compare personalized matches surviving to the shortlist by mode and area type. Separate search failures or throttling from genuinely empty areas.
3. **Hold picks fixed and vary presentation.** Compare the existing card, a concrete reason plus improved native imagery, and a rights-cleared photo. Separately test optional Google details for independently matched venues. Record wrong-venue reports, photo availability, time to first useful card and Pin rate. Track whether users actually complete a quest within seven days. Extra photo taps alone do not establish success.
4. **Test Google discovery separately if worthwhile candidates are still scarce.** Use the same user-authored intents in a standalone rendered Google search or grounded answer. Collect user fit judgments and cost, without copying results into an evaluation database. If discovery wins, determine whether a separate experience or a negotiated content license makes sense before changing the map architecture.
5. **Decide using completed outings.** Compare completions per 100 viewed decks, and incremental spend divided by additional completions at matched traffic. If there are no extra completions, report that directly. At $378 per 10,000 decks, a hypothetical one percentage point increase in decks producing a completion would cost $3.78 per additional successful deck. Predefine a worthwhile lift and budget using real baselines. Use the 96-case review to catch failures and a separate controlled rollout to measure retention.
