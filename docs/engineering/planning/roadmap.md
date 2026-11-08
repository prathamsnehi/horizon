# Engineering roadmap

**Scope: deferred technical work.** The proposals below concern the existing
system's cost, resilience, safety, and scale. They are not the product vision,
an approved delivery plan, or a list of promised features.

- [Backend backlog](#backend-engineering-backlog): operational improvements and triggers for
  revisiting them.
- [Self-hosted places and imagery](#deferred-self-hosted-places-and-imagery): a deferred technical
  direction to evaluate if measured cost, coverage, or vendor risk justifies it.

For the app's purpose and possible new direction, start with the
[product vision](../../product.md) and
[discovery plan](../../product.md#discovery-plan). Reassess this backlog against the chosen
direction before treating it as active work.

Use [decision records](../README.md#decision-records) for choices and their rationale.
Keep implemented behavior in the current architecture, API, and operations
references linked from the [documentation index](../../README.md).

## Backend engineering backlog

This is a short list of deferred work adjacent to the current Firebase backend.
It is not an implementation plan. Re-check product need, vendor terms, quotas,
and current code before starting any item.

This is an [engineering roadmap](roadmap.md), separate from the
[product vision and discovery plan](../../product.md).

### Cost and resilience

- Add per-SKU daily spend guards around paid Places operations. At the cap,
  degrade to location-free quests rather than failing the request. Keep this
  separate from user rate limits and LLM quota accounting.
- Consider a normalized Places-query cache only after confirming current Google
  Maps storage and refresh restrictions. Preserve city specificity and the
  existing randomized top-result selection.
- Consider a shared quest pool keyed by coarse, non-identifying inputs such as
  region and broad preferences. Define invalidation, variety, and privacy before
  replacing the per-user pre-generation cache.
- Watch `llm_rate_buckets/global` for transaction contention before sharding it;
  do not add distributed-counter complexity without measured pressure.

### Safety and quality

- Replace the described-prompt keyword blocklist with a dedicated moderation
  design when product risk or volume justifies it. Moderated text must remain
  excluded from observability.
- Revalidate model IDs, structured-output quality, and account-specific quotas
  in provider consoles periodically. Avoid copying volatile limits into more
  documentation.
- Add a privacy-preserving user-outcome signal only after its product meaning,
  retention, and unlinkability have been designed. Generation samples currently
  have no acceptance/completion labels.

### Scale triggers

- If the admin dashboard's 300-document cap stops representing the selected
  window, write a compact `generation_stats` projection for metrics while
  keeping full samples for trace inspection.
- If external place/photo spend becomes material, evaluate the deferred
  [self-hosted places design](#deferred-self-hosted-places-and-imagery) as one migration rather
  than independently swapping only search or only images.

## Deferred self-hosted places and imagery

**Status: deferred.** The current Google Places search and server-fetched photo
path remains the production design. Revisit this direction only when measured
cost, coverage, or vendor risk justifies a substantially larger backend.

This proposal preserves the durable decisions from the earlier v2 exploration,
not its dated price estimates or speculative implementation detail.

It belongs to the [engineering roadmap](roadmap.md), not the
[product vision](../../product.md). Its retained direction remains deferred.

### Goal and boundary

The proposed change replaces rented, per-request place discovery and imagery
with a shared place corpus and legally cacheable images. Search and photos must
be evaluated as one migration: Google photo references originate in Google
place responses, so self-hosting search while retaining that photo path may not
remove the dominant dependency or cost.

This is not a client feature redesign. Quest generation still follows Scout ->
place retrieval -> Writer, returns optional location information, and falls back
to generic quests when no safe place is available.

### Direction retained for a future design phase

- Build regional place packs from open place data such as Overture, enriched by
  OpenStreetMap where licensing and attribution permit.
- Keep the Scout's free-form search concept and retrieve semantically within the
  active region rather than forcing concepts into a fixed taxonomy.
- Score place legitimacy and worthiness as eligibility floors. Use prominence
  only to support broad discovery tiers such as hidden, local, and well-known.
- Start with static tier weights based on `experimentationLevel`. Do not add an
  adaptive bandit until a trustworthy completion signal exists.
- Source photos only through identity-bound, cache-permitted sources: licensed
  venue providers, explicit Wikidata/OSM image links, then a bundled category
  placeholder. Do not scrape website metadata, use proximity-only imagery, run
  AI image verification, or generate synthetic venue photos.
- Store normalized images behind a CDN with immutable content paths, and retain
  source, license, and attribution alongside every asset. Negative-cache places
  with no usable photo.
- Keep Google only as a bounded cold-start or thin-region fallback, protected by
  region-creation rate limits and a hard daily spend guard.

### Preconditions before implementation

1. Measure current monthly Places search/photo volume, cache opportunity, and
   failure rate; choose a trigger from real data rather than an old MAU estimate.
2. Reconfirm source licenses, photo caching rights, attribution requirements,
   coverage, and current vendor pricing.
3. Prototype retrieval and photo quality in representative dense, suburban,
   rural, and international regions.
4. Design the regional build/refresh pipeline, vector index, storage/CDN,
   fallback budget, deletion policy, and operational ownership.
5. Specify the replacement API contract and iOS migration, including photo URL
   persistence and attribution UI, before changing the production path.

Treat the eventual effort as a separately reviewed architecture project. Do not
incrementally introduce its collections or infrastructure into today's request
path without that review.
