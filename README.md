# Horizon

**Horizon is an iPhone app for discovering real-world Sidequests and uncovering a personal map.**

[Website](https://usehorizon.app) ·
[TestFlight](https://testflight.apple.com/join/brUjqFkr) ·
[Privacy](https://usehorizon.app/privacy)

## Product flow

1. Choose an area and set your tastes, budget, mobility and boldness.
2. Find a Sidequest on the satellite map or swipe through Explore. Pin several
   places and try a time-limited Live Drop.
3. Go out, add a photo to a pin and complete the Sidequest. Fog clears around
   the place and the photo becomes a memory pin.
4. Open the private Logbook to revisit an outing, or zoom out to see progress
   across states, regions and countries.

[Watch the Chicago walkthrough](https://usehorizon.app/#steps) ·
[See what changed](docs/website.md)

## iOS and backend

The SwiftUI app uses MapKit for discovery and satellite previews and Metal for
fog. SwiftData stores profiles, Sidequests and photos with private CloudKit
sync. The app derives map progress and adaptive boldness from completed outings.

The Node 22 Firebase backend provides the authenticated `generateQuests`
callable, weather context for Live Drops, model routing through TokenRouter and
Vertex AI, request limits, operational traces and aggregate site counters.

See the [architecture](docs/architecture.md) and [API contracts](docs/api-contracts.md).

## Web frontend — React and Vite

The web application serves three deliberately different surfaces from one
React/Vite project:

- **`/` — public showcase.** A Three.js globe, illustrated photo pins and
  four simulator clips show how an outing unlocks the map. Scrolling controls
  the walkthrough on desktop. Phones play each step as it enters view.
  Reduced motion uses stills. The site links to the TestFlight invitation.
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
        I[MapKit discovery and previews]
        A[Onboarding and profile]
        B[Explore and quest lifecycle]
        C[SwiftData and private CloudKit]
    end

    subgraph Backend[Firebase backend]
        D[Callable controllers]
        E[Quest services]
        F[LLM router]
        G[Weather for Live Drops]
        H[Firestore cache and limits]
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
    B --> I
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
docs/           Map-first product and engineering guides, plus historical references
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

Start with the [documentation index](docs/README.md).
