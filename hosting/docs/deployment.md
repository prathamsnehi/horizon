# Firebase Hosting deployment

The [Firebase configuration](../../firebase.json) serves `hosting/dist`, sets cache headers and routes `/api/track` to the backend. Run the [hosting checks](../README.md#development) before release.

Changes under `hosting/` or to `firebase.json` trigger the following workflows, including documentation changes.

- The [preview workflow](../../.github/workflows/firebase-hosting-pull-request.yml) builds a preview for pull requests from this repository.
- The [production workflow](../../.github/workflows/firebase-hosting-merge.yml) deploys on pushes to main. It also supports manual dispatch.

Check workflow results and service account permissions. Verify the [showcase and media](website.md), privacy page and [admin access](admin-dashboard.md) on the intended domain. Changes to `firebase.json` can also trigger [Functions deployment](../../functions/docs/operations.md#release).
