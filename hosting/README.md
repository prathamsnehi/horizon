# Horizon hosting

The React and Vite app serves the [public showcase](docs/website.md) at `/`, the privacy policy at `/privacy` and the [admin dashboard](docs/admin-dashboard.md) at `/admin`. Local admin sessions connect to live Firebase.

## Development

Use Node 22 and npm. Run these commands from `hosting/`.

```sh
npm ci
npm run dev
```

Open [localhost:5174](http://localhost:5174). Check desktop and mobile layouts, reduced motion and the walkthrough clips. Keep Firebase imports in the lazy admin routes.

Before [deployment](docs/deployment.md), run `npm test`, `npm run typecheck` and `npm run build`.
