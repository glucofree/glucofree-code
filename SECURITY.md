# Security policy

GlucoFree is an alpha, open-source diabetes-care project (Flutter app plus a
Node.js server). It handles health-related data, so security reports are taken
seriously even though the project is not yet distributed as a finished
commercial product.

This document describes how to report vulnerabilities and the security
practices that are actually in place today. It is not a certification, an SLA,
or a claim of regulatory compliance.

## Supported versions

GlucoFree is in alpha (`0.8.1-alpha` at the time of writing) and is not yet
ready for general distribution.

| Version | Supported |
| --- | --- |
| Latest `main` | Yes — fixes land here first |
| Older alpha builds / forks | No — please reproduce on current `main` |

Only the current `main` branch receives security fixes. There are no
backports to older alpha builds.

## Reporting a vulnerability

Please report vulnerabilities privately. Do not open a public issue for a
security problem.

1. Preferred: GitHub private vulnerability reporting for this repository
   (Security tab → "Report a vulnerability"), if it is enabled.
   [DA COMPLETARE: enable GitHub private vulnerability reporting in the
   repository settings and confirm the link here]
2. Otherwise, email the project at **glucofree.project@gmail.com** with
   "SECURITY" in the subject line.

### What to include

- Affected component (app, server, website, repository/CI) and version or
  commit.
- Steps to reproduce, ideally with synthetic data.
- Expected vs. actual behaviour and the security impact you see.
- Any suggested fix, if you have one.

### What never to send

- Real glucose readings or other real health data — yours or anyone else's.
- Passwords, API keys, OAuth tokens, session identifiers, clinical sync keys,
  share codes, certificates with private keys, or signing material.
- Personal data of other people.

If a report accidentally contains a secret, say so in the report; the secret
will be treated as compromised and rotated.

## Response and coordinated disclosure

GlucoFree is currently maintained by a small project, so response times are
best-effort and not guaranteed:

- We aim to acknowledge a private report within a few working days.
- We will investigate, prepare a fix on `main`, and agree a disclosure timing
  with the reporter before publishing details.
- Please give us a reasonable window to fix the issue before disclosing it
  publicly. If we stop responding, say so in a follow-up email before
  disclosing.

There is currently no bug-bounty programme.

## Scope

In scope:

- The Flutter app in `lib/`, `android/` and `ios/`.
- The Node.js server code in `server/` (Dexcom OAuth proxy, meal
  recognition, optional clinical sync), kept here as a reference copy.
- The public website and the deployed backend live in the
  `glucofree/glucofree` repository (Render, glucofree.onrender.com) and
  are out of scope for this repository; report website or deployed
  service issues through the project contact above.
- Repository and CI configuration (`.github/`, dependency and secret
  scanning).

Out of scope: third-party services themselves (Dexcom, Cloudflare, Render,
Upstash, Open Food Facts, USDA, Google ML Kit) — report issues in those
services to their owners, but tell us if GlucoFree uses them insecurely.

## Security practices in place today

- **No secrets in the repository.** Credentials are supplied through
  environment variables / secure storage. Gitleaks secret scanning runs in CI
  on every pull request and push to `main`, and `.gitignore` excludes key
  material (`*.key`, `*.p12`, `*.pfx`, `*.keystore`, `*.jks`,
  `key.properties`).
- **Dexcom client secret stays server-side.** The app never contains the
  Dexcom OAuth client secret; the server performs the token exchange. Dexcom
  access/refresh tokens are kept in server-side sessions, not in the app.
  When the persistent session store is configured, session payloads are
  encrypted with AES-256-GCM before being stored in Upstash Redis, and
  session identifiers are hashed before use as storage keys.
- **On-device storage.** Diary data, direct-sensor glucose history, session
  identifiers, clinical sync keys and Dexcom G7 receiver credentials are kept
  in the platform secure storage (`flutter_secure_storage`). Android backups
  are disabled (`android:allowBackup="false"`).
- **Meal photos.** Photos are resized and re-encoded on the device, and the
  server strips image metadata (EXIF/XMP/ICC and similar chunks) before
  forwarding the image to the recognition provider.
- **Transport.** Configured backend origins must be HTTPS (plain HTTP is only
  accepted for loopback sandbox development). Session cookies are `Secure`,
  `HttpOnly` and `SameSite=Lax`; API responses use `Cache-Control: no-store`
  and restrictive content-security headers.
- **Clinical sync credentials.** Upload keys and share codes are stored only
  as SHA-256 hashes on the server. Share codes expire after 7 days and can be
  revoked immediately.
- **CI and dependencies.** GitHub Actions runs `flutter analyze`,
  `flutter test`, the Node server tests and Gitleaks on pull requests and
  pushes to `main`. Dependabot proposes weekly updates for Pub, Gradle and
  GitHub Actions; updates are reviewed, never auto-merged. Third-party
  licenses are inventoried in `docs/THIRD_PARTY_LICENSES.md`.

## Known limitations (honest list)

These are known, tracked limitations of the alpha. They are listed so users
and reviewers are not misled; please do not re-report them as new findings
unless you have a concrete exploitation path beyond what is described.

- The meal-recognition endpoint does not yet require per-user
  authentication. It is protected by origin checks, size limits, concurrency
  limits and per-client/daily quotas, but anyone who can reach the endpoint
  can consume quota. Per-user authentication and quotas are planned before
  commercial distribution.
- The optional clinical-sync database (SQLite) stores glucose readings in
  plaintext at rest on the server volume. Credential hashes are protected,
  but the readings themselves rely on volume/hosting encryption, which must
  be configured by the operator. Application-level encryption or verified
  encrypted storage/backups are planned.
- There is no in-app account system, no analytics and no crash reporting;
  conversely there is also no remote kill-switch, forced upgrade, or
  centralised security logging/alerting yet.
- Direct Bluetooth sensor integrations and any Dexcom partner access are
  still being evaluated; nothing in this repository should be read as an
  approved Dexcom partnership.

## Da completare prima della pubblicazione/distribuzione

- [ ] [DA COMPLETARE: enable GitHub private vulnerability reporting and
      verify the reporting link]
- [ ] [DA COMPLETARE: decide who receives and triages security reports, and
      realistic response targets once the project is distributed]
- [ ] [DA COMPLETARE: per-user authentication, quotas and cost alerts for the
      meal-recognition endpoint]
- [ ] [DA COMPLETARE: encryption at rest and encrypted backups for the
      clinical-sync database, plus operator runbook]
- [ ] [DA COMPLETARE: security logging/alerting that excludes health data
      and credentials]
- [ ] [DA COMPLETARE: review this policy together with `PRIVACY.md` with a
      qualified professional before commercial distribution]
