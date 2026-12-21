# Horizon

**A full-stack iPhone app that turns the edges of a user's comfort zone into
small, real-world quests.**

[Website](https://usehorizon.app) ·
[TestFlight](https://testflight.apple.com/join/brUjqFkr) ·
[Privacy](https://usehorizon.app/privacy)

<img src="media/demo.gif" alt="Horizon on iOS: choosing comfort-zone edges, receiving a quest, and committing to it" width="280">

Horizon asks what makes someone hesitate, along with their interests, city,
budget, and transportation constraints. It uses that context to generate a
small set of practical quests—often tied to real nearby places—then gives the
user a private space to commit to one, complete it, and reflect with photos and
a journal entry.

This repository contains the complete product: the native iOS application, its
serverless generation backend, the public website, and an internal operations
dashboard.

## Product flow

1. **Onboarding** identifies comfort-zone edges and practical preferences.
2. **Explore** presents generated quests in a nondestructive swipe deck.
3. **Quest** holds one active commitment, with place and travel context when
   relevant.
4. **Completion and Logbook** preserve photos and reflections in the user's
   private SwiftData/CloudKit store.

The product is intentionally not a social network: there are no feeds, public
profiles, streaks, or engagement mechanics. The focus is choosing an action and
following through.

## Engineering scope

| Domain | Technologies | Responsibility in Horizon |
| --- | --- | --- |
| Native iOS | Swift, SwiftUI, SwiftData, CloudKit, MapKit, Mapbox | Onboarding, quest discovery, lifecycle state, offline content, photos, journaling, and native platform integration |
| Backend and AI | TypeScript, Firebase Cloud Functions, Firestore, Cloud Tasks, Vercel AI SDK, Zod, Google Places | Authenticated generation APIs, place resolution, model routing, pre-generation, rate limiting, and observability |
| Web frontend | React, Vite, Tailwind CSS, Motion | Public product showcase, privacy policy, responsive interactions, and aggregate website analytics |
| Internal tooling and delivery | Firebase Auth, App Check, Secret Manager, Firestore Rules, GitHub Actions | Admin authorization, operational dashboards, secret binding, deployment, and environment safeguards |

## iOS application — Swift and SwiftUI

The iOS client is a native SwiftUI application organized around SwiftData
models, focused screen models, and small services for external work.

- **Local-first persistence.** `UserProfile` and `Quest` live in SwiftData and
  mirror to the user's private CloudKit database. Existing quests and the
  logbook remain usable offline; location and journal photos use external
  storage on the models rather than a parallel file-management layer.
- **Explicit lifecycle rules.** Model and screen logic enforce one active quest,
  nondestructive left swipes, safe swapping, separate replacement lanes for
  curated and user-described quests, and append-only onboarding generation.
- **Typed async service boundary.** Codable request/response types isolate the
  Firebase callable contract. The service establishes anonymous Auth, maps
  transport and Functions failures into app-level errors, reconciles server
  retry times, and decodes place photos once for persistent offline display.
- **Structured concurrency.** An actor coalesces concurrent anonymous sign-in
  attempts, while the first generation runs independently of the onboarding
  walkthrough so network latency does not block product education.
- **Native platform work.** The app uses MapKit city search and maps, camera and
  photo-library capture, App Check debug/App Attest modes, typed navigation,
  adaptive SwiftUI layouts, and light/dark design tokens.

More detail: [`docs/old/ios/architecture.md`](docs/old/ios/architecture.md) and
[`docs/old/ios/design.md`](docs/old/ios/design.md).

## Backend — TypeScript and Firebase

The backend is a Firebase Cloud Functions gen 2 service on Node 22. Its deployed
surface includes two authenticated quest-generation callables, a Cloud Tasks
worker that prepares the next curated batch, and an aggregate marketing-metrics
endpoint.

- **Clear system boundaries.** Firebase concerns stay in controllers, quest
  orchestration stays in framework-light services, and Firestore, Places, and
  model providers sit behind integrations. Pure validation, distance, hashing,
  schema, prompt, and rate-limit logic can be tested without live services.
- **Cache-first generation.** A curated request can consume a profile-matched,
  TTL-validated Firestore batch. The next batch is produced asynchronously by a
  Cloud Task; a cache or queue miss remains correct because synchronous
  generation is always available.
- **Failure-safe quotas.** Requests validate before spend, reserve a short
  transactional pending slot, and commit the rolling 24-hour stamp only after
  delivery. Failures release the reservation or allow it to expire, preventing
  a failed request from consuming the user's daily opportunity.
- **Provider-aware model routing.** Structured outputs are validated with Zod,
  candidate models are ordered by recorded quota headroom, and transient or
  schema failures move to the next provider. SDK retries are disabled so the
  router—not a hidden retry loop—owns failover behavior.
- **Graceful degradation.** Missing Places results are dropped, generic quests
  fill a short batch, unresolved described locations fall back to a
  location-free quest, photo attachment is best-effort, and pre-generation
  failure does not fail the current request.
- **Privacy-aware observability.** Request-scoped traces capture pipeline timing
  and provider attempts while excluding stable identities, profile hashes,
  additional context, rendered prompts, and media bytes. The documentation
  calls this data de-identified rather than claiming it is fully anonymous.

More detail: [`docs/old/engineering/architecture/backend.md`](docs/old/engineering/architecture/backend.md),
[`docs/old/engineering/architecture/observability.md`](docs/old/engineering/architecture/observability.md), and the
canonical [`API contract`](docs/old/engineering/architecture/api-contracts.md).

## Web frontend — React and Vite

The web application serves three deliberately different surfaces from one
React/Vite project:

- **`/` — public showcase.** A responsive marketing page uses a scroll-driven
  iPhone walkthrough on desktop and four normally scrolling, auto-playing video
  steps below 860px. Posters cover mobile loading, reduced-motion visitors see
  stills, and the page leads from product explanation to TestFlight.
- **`/privacy` — product policy.** A lightweight, Firebase-free route explains
  the app and website data boundaries in plain language.
- **`/admin` — operations console.** A protected dashboard presents generation
  outcomes, latency distributions, pipeline stages, Maps resolution,
  cache/fallback/failover behavior, model usage, recent errors, paginated logs,
  and per-request span waterfalls.

Firebase and the admin application are lazy-loaded and isolated into separate
build chunks, so public visitors do not download the internal data stack.
Google sign-in establishes the operator identity, while Firestore rules and the
`admins/{uid}` allowlist remain the authorization boundary.

The public site avoids third-party analytics SDKs. A same-origin beacon updates
aggregate daily counters for page views, visits, downloads, device class, and
referrer hostname without storing cookies, IP addresses, user IDs, or individual
visitor records.

More detail: [`hosting/AGENTS.md`](hosting/AGENTS.md) and
[`docs/old/engineering/operations/admin-dashboard.md`](docs/old/engineering/operations/admin-dashboard.md).

## System overview

```mermaid
flowchart LR
    subgraph Client[SwiftUI iOS client]
        A[Onboarding and profile]
        B[Explore and quest lifecycle]
        C[SwiftData and private CloudKit]
    end

    subgraph Backend[Firebase backend]
        D[Callable controllers]
        E[Quest services]
        F[LLM router]
        G[Google Places]
        H[Firestore cache and limits]
        I[Cloud Tasks pre-generation]
        J[De-identified traces]
    end

    subgraph Web[React web app]
        K[Public showcase and privacy]
        L[Admin dashboard]
    end

    A --> D
    B --> D
    B --> C
    D --> E
    E --> F
    E --> G
    D --> H
    D --> I
    D --> J
    K -->|Aggregate beacon| D
    L -->|Auth and Firestore rules| J
```

## Repository structure

```text
ios/            SwiftUI application and iOS-specific documentation
functions/      TypeScript Cloud Functions, tests, and provider integrations
hosting/        React/Vite public site and admin dashboard
firestore/      Security rules and composite indexes
extensions/     Firebase extension configuration
docs/           New product direction; docs/old/ documents the implemented app
```

Codex-oriented repository guidance begins in [`AGENTS.md`](AGENTS.md), with
focused instruction files inside each application subtree.

## Run and verify

The backend and hosting applications use separate lockfiles and toolchains.
From the repository root:

```bash
# Backend — Node 22 and Yarn 1
corepack yarn --cwd functions install --frozen-lockfile
corepack yarn --cwd functions test --runInBand
corepack yarn --cwd functions build

# Web — Node 22 and npm
npm --prefix hosting ci
npm --prefix hosting test
npm --prefix hosting run typecheck
npm --prefix hosting run build
```

For iOS, open `ios/horizon.xcodeproj` in full Xcode and run the `horizon` scheme
on an iPhone simulator or physical device. The command-line build is documented
in [`ios/README.md`](ios/README.md).

Operational setup, secrets, and external release state are intentionally kept
out of this overview. They live under [`docs/old/engineering/operations/`](docs/old/engineering/operations/).

Start with the [documentation index](docs/README.md). This overview describes
the app as implemented, which the [old-version docs](docs/old/README.md) cover in
detail. Map opens with a [Chicago demo](docs/design.md#chicago-demo).
The [vision](docs/vision.md) covers the next steps for live exploration.
