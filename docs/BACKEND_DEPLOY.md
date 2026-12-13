# Backend deployment

This repository contains the GlucoFree app and its Node.js backend. The
public GlucoFree website is deployed separately: this repository does not
publish GitHub Pages, and the backend root (`/`) returns a JSON status
object instead of a website. `GET /healthz` is the health check.

## Render

`render.yaml` defines the backend web service (`node server/hosted.mjs`,
Node 24, health check `/healthz`). Deploy it as a Render Blueprint from
this repository, then configure environment variables in Render — never in
the repository:

| Variable | Purpose |
| --- | --- |
| `DEXCOM_CLIENT_ID` / `DEXCOM_CLIENT_SECRET` | Dexcom OAuth app credentials (server-side only) |
| `DEXCOM_ENV` | `sandbox` or production environment |
| `CGM_PUBLIC_ORIGIN` | Exact HTTPS origin, only if a custom domain is used |
| `CLOUDFLARE_ACCOUNT_ID` / `CLOUDFLARE_API_TOKEN` | Meal-photo recognition (optional) |
| `USDA_FDC_API_KEY` | Nutrition lookup (optional) |

Dexcom redirect URI: `https://<backend-origin>/api/cgm/dexcom/callback`.

Build the app against the deployed backend with:

```sh
flutter build apk --debug --dart-define=CGM_BACKEND_URL=https://<backend-origin>
```

Without `CGM_BACKEND_URL` the app still runs with local features and direct
BLE sensors, but Dexcom cloud and meal recognition stay unavailable. The
optional clinical sync uses a separate origin
(`--dart-define=CGM_CLINICAL_ORIGIN=...`); see `server/CLINICAL.md`.

Release APKs need a local `android/key.properties` and upload keystore
(both git-ignored); without them only debug-signed builds are installable.
