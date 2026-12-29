# Horizon Functions

Firebase Functions handles Sidequest generation for the [iOS app](../ios/README.md) and aggregate metrics for the [website](../hosting/README.md).

## Development

Use Node 22 and Yarn 1. From `functions/` run the following checks with mocked service calls.

```sh
yarn install --frozen-lockfile
yarn test --runInBand
yarn build
```

Start with the [architecture](docs/architecture.md). When changing the [API contract](docs/api-contracts.md), update the Swift client and TypeScript handlers together.

See [observability](docs/observability.md) for trace privacy and [operations](docs/operations.md) for secrets, limits and deployment.
