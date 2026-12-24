# iOS architecture

Keep presentation in views, stateful workflows in screen models and side effects
in services. A screen that only reads SwiftData through `@Query` can stand alone.
See the [iOS guide](../../../ios/AGENTS.md) for project layout and build settings.

## Persistence and identity

CloudKit syncs profiles and quests automatically. Persisted properties need an
inline default or an optional type. Unique constraints are unsupported, so
foreground deduplication keeps the profile with the newest `updatedAt`.
Update that timestamp on mutation because CloudKit doesn't expose a merge timestamp.

The onboarding flag is local. A reinstall can start onboarding while CloudKit
restores an existing profile and Logbook.

Firebase identity is separate from CloudKit. Serialize anonymous sign-in before
callable requests and use the verified `request.auth.uid` for backend identity.
Local data reset intentionally preserves that account.

## Models and lifecycle

- Profile interests, vibes and comfort-zone edges accept custom strings.
  `.anywhere` excludes specific location preferences.
- At most one quest is active. Passing a card is nondestructive. Replacing an
  active generated quest returns it to the deck. A replaced demo quest returns
  to the local catalog and its active SwiftData record is removed.
- Decode place photos once. Store place and journal image bytes on the quest
  with external storage so they sync and work offline. The image cache is
  disposable.

## Generation boundary

Keep callable requests in `CloudFunctionService`. Update the client, backend
and [API contract](../engineering/architecture/api-contracts.md) together.

Curated and described results replace only available quests of the same origin.
The first onboarding batch appends and must never block onboarding. Failures
preserve the deck. Client timestamps only gate the UI. The server's `retryAt`
overrides them.

## Navigation and screen ownership

Keep the Logbook path across tab changes. The [map demo](../../design.md#map-demo)
owns session exploration. Catalog offers become SwiftData quests on commitment.

Onboarding and Explore have different deck lifecycles. Share gesture physics
and small components while keeping their state machines separate.

## Platform constraints

Debug builds use the App Check debug provider. Release uses App Attest and
requires device testing. Saved content must remain available offline.
