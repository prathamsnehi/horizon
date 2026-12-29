# Functions architecture

The [Firebase Gen 2 entry point](../src/index.ts) exports two functions. The [iOS client](../../ios/docs/architecture.md) calls `generateQuests`. The website sends aggregate events to [trackEvent](../src/controllers/siteMetrics.ts).

## Sidequest generation

1. The [controller](../src/controllers/quests.ts) requires Firebase Auth and validates each request against the [API contract](api-contracts.md) before checking burst and daily limits. App Check enforcement remains a [release blocker](../../docs/todo.md).
2. The [quest service](../src/services/questService.ts) plans search terms or selects from candidates supplied by iOS. The client handles MapKit searches, imagery and local preference history.
3. Live Drops can use [weather context](../src/integrations/weather.ts). If Open-Meteo fails, generation continues without weather. The [release checklist](../../docs/todo.md) tracks the planned WeatherKit migration.
4. The [radius calculation](../src/services/unlockRadius.ts) combines local place density, the unlock scale and a bonus for adventurous outings. It rounds to the nearest ten meters and limits the result to 110–3,000 meters.

## Model routing

[Configuration](../src/config.ts) sets the instance limit to 10 and selects TokenRouter with `openai/gpt-6-luna` as primary. Google Vertex AI provides the fallback through `gemini-3.1-flash-lite` on the global endpoint. The primary disables reasoning and the fallback uses minimal thinking. An in-memory circuit breaker limits repeated failures. Only transient errors qualify for failover.

See [operations](operations.md) for credentials, rate limits and weather caching, and [observability](observability.md) for generation traces and site counters.
