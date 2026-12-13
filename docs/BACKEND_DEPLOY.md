# Backend deployment

GlucoFree is split across two repositories:

- **`glucofree/glucofree-code`** (this repository): the Flutter app.
  It contains no website and does not publish GitHub Pages.
- **`glucofree/glucofree`**: the public website (`site/`), the Node.js
  backend (`server/`) and `render.yaml`. Render deploys that repository
  as a single web service at <https://glucofree.onrender.com>, serving
  the landing page and the backend together.

The `server/` directory in this repository is kept as a reference copy
with shared tests; it is **not** what Render deploys. Deployment changes
(landing page, backend behaviour in production, `render.yaml`) belong in
`glucofree/glucofree`. In this copy the backend root (`/`) returns a
JSON status object and `GET /healthz` is the health check.

## Render service (in `glucofree/glucofree`)

The Render service runs `node server/hosted.mjs` (Node 24, health check
`/healthz`) from the `glucofree/glucofree` repository. Environment
variables are configured in Render — never in either repository:

| Variable | Purpose |
| --- | --- |
| `DEXCOM_CLIENT_ID` / `DEXCOM_CLIENT_SECRET` | Dexcom OAuth app credentials (server-side only) |
| `DEXCOM_ENV` | `sandbox` or production environment |
| `CGM_PUBLIC_ORIGIN` | Exact HTTPS origin, only if a custom domain is used |
| `CLOUDFLARE_ACCOUNT_ID` / `CLOUDFLARE_API_TOKEN` | Meal-photo recognition (optional) |
| `USDA_FDC_API_KEY` | Nutrition lookup (optional) |

Dexcom redirect URI: `https://glucofree.onrender.com/api/cgm/dexcom/callback`.

## Building the app against the backend

Build the app against the deployed backend with:

```sh
flutter build apk --debug --dart-define=CGM_BACKEND_URL=https://glucofree.onrender.com
```

Without `CGM_BACKEND_URL` the app still runs with local features and direct
BLE sensors, but Dexcom cloud and meal recognition stay unavailable. The
optional clinical sync uses a separate origin
(`--dart-define=CGM_CLINICAL_ORIGIN=...`); see `server/CLINICAL.md`.

Release APKs need a local `android/key.properties` and upload keystore
(both git-ignored); without them only debug-signed builds are installable.
