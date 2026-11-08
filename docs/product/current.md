# Current product and design

This is the existing version of Horizon, before the [fog-map redesign](redesign.md). The linked implementation documents describe this version's behavior and engineering decisions.

Horizon turns a user's interests, comfort-zone edges, city, budget, and transportation preferences into personalized real-world quests. Quests can include a place or be location-free. Users can request a curated set or describe a quest of their own.

The current flow is onboarding → swipe deck → one active quest → completion → Logbook. Onboarding introduces the product, collects comfort-zone edges and practical preferences, and teaches the swipe gesture. Passing left advances the deck. Choosing right opens a confirmation; committing another quest returns the previous active quest to the deck.

Completion requires a photo and accepts an optional journal entry. It opens the completed story in Logbook. The current home opens on the Quest tab, with Explore and Logbook as the other tabs.

The existing visual language is an expedition dossier, with editorial typography, layered surfaces, warm accents, physical cards, and restrained motion. Onboarding and completion have their own celebratory choreography.

| Existing-version reference | What it covers |
| --- | --- |
| [iOS product behavior](../../ios/docs/product.md) | Onboarding, deck rules, quest lifecycle, completion, and product boundaries. |
| [iOS design system](../../ios/docs/design.md) | Visual language, components, motion, and interaction rules. |
| [iOS architecture](../../ios/docs/architecture.md) | Persistence, services, lifecycle, and navigation. |
| [Engineering index](../engineering/README.md) | Backend architecture, API contracts, operations, and deferred technical work. |

The [redesign UI brief](design-brief.md) describes the proposed new screens and handoffs.
