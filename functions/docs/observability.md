# Backend observability

The [tracer](../src/observability/tracer.ts) writes best-effort generation_samples with a two-second write budget. Inspect [sanitization](../src/observability/sanitize.ts) and [dashboard types](../../hosting/src/types.ts) together. Never log identities, free text, prompts, venue details or precise locations in traces.

The [site metrics handler](../src/controllers/siteMetrics.ts) records daily aggregates in `site_metrics`. Keep visitor identifiers, IP addresses and individual session records out of these counters.

When changing a trace field, update the dashboard types, readers and test fixtures together. See [dashboard access and interpretation](../../hosting/docs/admin-dashboard.md) for query limits and cost caveats.
