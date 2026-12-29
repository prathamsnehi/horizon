# Horizon

Find a Sidequest, go there, and watch your map light up with memories.

[Website](https://usehorizon.app) · [TestFlight](https://testflight.apple.com/join/brUjqFkr) · [Privacy](https://usehorizon.app/privacy) · [Documentation](docs/README.md)

Choose an area in Explore. Pin a Sidequest for later or tap Let’s Go to open it on the map. Complete it with a photo to reveal a patch of fog. Zoom out to see your progress across cities, metro areas and regions, or revisit the photo in Logbook.

[Watch the Chicago walkthrough](https://usehorizon.app/#steps) · [Explore the website design](hosting/docs/website.md)

## Development

- [iOS setup and verification](ios/README.md) covers the iPhone app, map and private memories.
- [Functions setup and tests](functions/README.md) covers Sidequest generation and site metrics.
- [Hosting setup and checks](hosting/README.md) covers the website, privacy policy and admin console.

Local clients can connect to live Firebase services. Merging to main can deploy production. Review [backend operations](functions/docs/operations.md) and [hosting deployment](hosting/docs/deployment.md) before changing release configuration.

[Place research](ios/docs/research/discovery.md) is separate from the shipping app. No benchmark keys are needed for the main project.
