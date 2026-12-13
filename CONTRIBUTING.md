# Contributing to GlucoFree

Thanks for your interest in GlucoFree, an open-source (GPL-3.0-only),
all-in-one diabetes-care app: a Flutter app (`lib/`, `android/`, `ios/`).
The public website and the deployed Node.js backend live in the
`glucofree/glucofree` repository, which Render serves at
<https://glucofree.onrender.com> (landing page and backend together);
this repository contains no website, does not publish GitHub Pages and
the Flutter web target is not currently supported. The `server/`
directory here is a reference copy with shared tests, not the deployed
service; see `docs/BACKEND_DEPLOY.md`. GlucoFree is in alpha and not
yet ready for general distribution, so expect fast-moving code and please
discuss larger changes in an issue before investing significant work.

By participating you agree to be respectful and constructive: no
harassment, no discrimination, and critique code and ideas, not people.
Maintainers may edit, close or remove contributions that violate this.
[DA COMPLETARE: adopt a full code of conduct, e.g. Contributor Covenant,
and link it here if the project decides to.]

## Ground rules for a health app

These are not optional:

- **Never commit real health data.** No real glucose readings, diary
  entries, meal photos, reports or screenshots containing personal health
  information — in code, tests, fixtures, issues, pull requests or logs.
  Use synthetic data only.
- **Never commit secrets.** No API keys, tokens, passwords, session
  identifiers, sync keys, share codes, private keys, certificates with
  private keys, or signing material. Server credentials belong in
  environment variables; device credentials belong in secure storage.
  Gitleaks runs in CI, but it is a safety net, not permission to be
  careless. If you think a secret was exposed, follow `SECURITY.md`
  immediately and treat the secret as compromised.
- **Safety first for alerts.** Changes touching glucose alerts,
  notifications, thresholds, sensor connections or data retention need
  tests that pin the intended behaviour. In particular, the urgent
  low-glucose alert must keep forcing sound and vibration; do not weaken
  alert behaviour just to make a test pass — if a test looks wrong, say
  why in the pull request.
- **Privacy by default.** New data flows (network calls, third-party SDKs,
  analytics, logging) need explicit maintainer discussion first, and
  `PRIVACY.md` must be updated in the same pull request. No analytics or
  crash-reporting SDKs without that discussion.
- **No medical claims.** GlucoFree does not replace a sensor, a treatment
  plan or a diabetes care team. Carbohydrate estimates are approximate.
  Keep user-facing text consistent with that.

## Development setup

Prerequisites:

- Flutter (stable channel; the project currently requires Dart SDK
  `^3.14.0` / Flutter `>=3.50.1`, see `pubspec.yaml`).
- Node.js 24 for the server (built-in modules only; there is no
  `package.json` and nothing to install).
- Python 3 (standard library only) for the license-inventory tool.
- Android Studio / Xcode if you work on the native sides.

```sh
flutter pub get
flutter analyze
flutter test
node --test server/index.test.mjs server/hosted.test.mjs server/clinical.test.mjs
```

Run the app with `flutter run`. Optional backends are configured at build
time, for example:

```sh
flutter run --dart-define=CGM_BACKEND_URL=https://your-backend.example
flutter run --dart-define=CGM_CLINICAL_ORIGIN=https://your-clinical.example
```

Server credentials (Dexcom, Cloudflare, Upstash, USDA) are read from
environment variables; see `server/index.mjs`, `server/hosted.mjs`,
`server/meal-api.mjs` and `server/CLINICAL.md`. Use sandbox/test
credentials and synthetic data for development. Never point a development
build at production health data.

## Making changes

1. Open or comment on an issue for anything non-trivial, so effort is not
   wasted and safety/privacy implications can be discussed early.
2. Create a branch from `main` with a descriptive name, for example
   `fix/alert-vibration`, `feat/diary-export`, `docs/privacy-update`,
   `chore/deps`.
3. Keep pull requests focused: one logical change, with tests.
4. Run the full local checks before pushing:

   ```sh
   dart format .
   flutter analyze
   flutter test
   node --test server/index.test.mjs server/hosted.test.mjs server/clinical.test.mjs
   ```

   CI runs the same analyze/test jobs plus Gitleaks secret scanning and a
   debug Android APK build on every pull request; all checks must be
   green before merge.
5. Describe in the pull request: what changed and why, how you tested it,
   any behaviour change for alerts/retention/privacy, and screenshots only
   with synthetic data.

### Style

- Dart code follows `flutter_lints` (`analysis_options.yaml`) and
  `dart format`. New Dart and server source files carry the SPDX header
  used across the repo: `// SPDX-License-Identifier: GPL-3.0-only`.
- Server code is plain Node.js ESM with built-in modules only. Adding a
  server dependency is a design decision to discuss first.
- Match the surrounding code's naming and structure. `lib/main.dart` is
  large; prefer adding focused modules over growing it further.
- User-facing strings are currently in Italian; repository documentation
  is in English. Keep that split unless a change is explicitly about
  localisation.

### Tests

- Add or update tests for behaviour changes. Alert, threshold, retention,
  sync and sharing logic must have tests covering the safety-relevant
  cases, including failure/offline paths where practical.
- Tests must be deterministic and offline: no real network calls, no real
  credentials, no real health data. Mock providers and use synthetic
  fixtures (existing server tests show the pattern, including disabling
  external nutrition lookups).
- If an existing test encodes outdated behaviour, update it and explain in
  the pull request whether the test or the code was wrong.

### Dependencies and licenses

- Justify new dependencies in the pull request (maintenance, license,
  size, privacy impact). Prefer the platform/standard library.
- After changing dependencies, regenerate the third-party license
  inventory and commit the result:

  ```sh
  python3 tool/license_inventory.py
  ```

  This updates `docs/THIRD_PARTY_LICENSES.md`. Check that no `UNKNOWN`
  licenses appear; if one does, resolve it before requesting review.
- Dependabot proposes weekly Pub/Gradle/GitHub Actions updates. Do not
  enable auto-merge; dependency updates are reviewed like any other
  change, with attention to changelogs for sensor, storage and networking
  packages.
- Do not vendor third-party code or assets without recording origin and
  license (see `docs/THIRD_PARTY_LICENSES.md` and `NOTICE.md`). In
  particular, do not copy code from other diabetes projects into this
  repository without a license review.

## Licensing of contributions

GlucoFree is distributed under **GPL-3.0-only** (see `LICENSE`). By
submitting a contribution you agree that it is licensed under the same
terms (inbound = outbound). There is currently **no CLA** and no copyright
assignment. Only contribute code and assets you have the right to license
this way; if your employer or another party holds rights in your work,
make sure you are allowed to contribute it.

## Reporting bugs and requesting features

Use GitHub issues. Include: app version/commit, platform and device,
sensor/integration involved, steps to reproduce with synthetic data, and
expected vs. actual behaviour. Remove personal and health data from logs
and screenshots before attaching them.

**Security vulnerabilities do not belong in public issues** — follow
`SECURITY.md` for private reporting.

## Questions

For project questions, open an issue or contact
**glucofree.project@gmail.com**. Please do not send personal health data
or credentials by email.
