# Horizon

Find a Sidequest, go there, and watch your map light up with memories.

[Website](https://usehorizon.app) · [TestFlight](https://testflight.apple.com/join/brUjqFkr) · [Privacy](https://usehorizon.app/privacy) · [Documentation](docs/README.md)

Choose an area in Explore. Pin a Sidequest for later or tap Let’s Go to open it on the map. Complete it with a photo to reveal a patch of fog. Zoom out to see your progress across cities, metro areas and regions, or revisit the photo in Logbook.

[Watch the Chicago walkthrough](https://usehorizon.app/#steps) · [Explore the website design](docs/website.md)

## Development

| Directory | Purpose | Get started |
| --- | --- | --- |
| [ios](ios/README.md) | SwiftUI, MapKit, Metal, SwiftData and private CloudKit sync | Open `ios/horizon.xcodeproj` in Xcode and select the horizon scheme. |
| [functions](functions/) | Firebase Functions for Sidequest generation and aggregate site metrics | With Node 22 and Yarn 1, run `yarn install --frozen-lockfile`, `yarn test --runInBand` and `yarn build`. |
| [hosting](hosting/) | Public site, privacy policy and admin console | With Node 22, run `npm ci` and `npm run dev` for the local site. Verify with `npm test`, `npm run typecheck` and `npm run build`. |

Run package commands inside the corresponding directory. Local clients can connect to live Firebase services. Read [operations](docs/operations.md) before changing access, deployment configuration, [Firestore rules](firestore/) or [extensions](extensions/). Merging to main can deploy production.

[Place research](docs/discovery-research.md) is separate from the shipping app. No benchmark keys are needed for the main project.
