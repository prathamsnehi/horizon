# Horizon

Read the nearest scoped guide before editing [iOS](ios/AGENTS.md), [Functions](functions/AGENTS.md) or [hosting](hosting/AGENTS.md). Use the [docs index](docs/README.md) to open only relevant references.

## Working agreements

- Treat code and configuration as authoritative. Update the affected durable document when behavior or an invariant changes. Keep [milestones](docs/roadmap.md) and [open work](docs/todo.md) current.
- Change wire contracts together across TypeScript types and handlers, Swift payloads and call sites, and [API contracts](functions/docs/api-contracts.md).
- Use Node 22. Functions uses Yarn 1 and yarn.lock. Hosting uses npm and package-lock.json. Never mix lockfiles.
- Leave generated functions/lib, hosting/dist, *.tsbuildinfo and Xcode user data alone.
- Never commit secrets. Public Firebase configuration identifies the project. Auth and Firestore rules enforce access. See [operations](functions/docs/operations.md) for deployment and App Check status.
- Main branch pushes can deploy production. Never deploy, push, rotate secrets, change console state or delete branches unless explicitly requested.

## Verification

Run scoped checks for each affected subsystem. Validate documentation links and search for stale references. Finish with `git diff --check` and `git status --short`. Preserve unrelated work.
