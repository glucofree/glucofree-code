# Privacy notice (technical draft)

> **Status: draft.** This document describes, as accurately as we can, what
> the current alpha code actually does with data. GlucoFree is not yet
> distributed as a finished commercial product: the legal form of the
> operator, distribution countries and business model are not yet decided,
> and this draft must be reviewed by a qualified privacy/legal professional
> before any commercial distribution. It is not legal advice and does not
> claim GDPR, MDR or any other regulatory compliance.
>
> Items marked `[DA COMPLETARE: ...]` are decisions or facts that still have
> to be supplied. Do not publish this notice to users while placeholders
> remain.

Last updated: [DA COMPLETARE: date of the reviewed, publishable version]

## Who is responsible

GlucoFree is an open-source (GPL-3.0-only) diabetes-care project founded in
Italy by Paolo Giangregorio. Project contact: **glucofree.project@gmail.com**.

[DA COMPLETARE: legal name and form of the data controller (individual,
sole proprietorship or company), registered address, and privacy contact.
Whether a data protection officer is required, and their contact details if
so.]

Because GlucoFree is open source, other people can build and run their own
copies. This notice describes the project as developed in this repository
and the services operated by the project; a self-hosted or forked copy is
the responsibility of whoever operates it.

## Overview

- GlucoFree has **no user account system** of its own, **no advertising**,
  **no analytics** and **no crash-reporting SDK** in the current code.
- Most data stays **on the device**. Data leaves the device only for the
  optional features described below: Dexcom cloud connection, meal-photo
  recognition, optional clinical sync/sharing, and opening external links.
- Features that send data are off or inactive until the user configures or
  explicitly uses them, except for the technical data any server necessarily
  receives when the app or website connects to it (see "Logs and technical
  data").

## Data processed, by category

### Glucose and diary data (on device)

The app stores locally, in the platform secure storage
(`flutter_secure_storage`):

- Glucose readings received from a directly connected Bluetooth sensor
  (for example AiDEX/LinX or Dexcom G7 direct integrations where available).
  Direct-sensor history is pruned automatically: readings older than about
  91 days are deleted by the app.
- Diary entries the user creates: meals and carbohydrate estimates, insulin
  doses, manual glucose readings, activity/symptom notes and free-text
  notes, recipes and favourite meals.
- Therapy profiles (insulin type, delivery method, basal information and
  free-text details) and their change history.
- "Visit preparation" episodes and questions, including copied glucose
  readings for the selected episodes.
- Alert thresholds and related settings are kept in ordinary app
  preferences (`shared_preferences`), together with appearance, unit,
  chart, widget and sensor-model preferences. On Android, a small widget
  snapshot (latest glucose value, trend, recent points, today's diary
  summary and colours) is stored in app-private preferences so home-screen
  widgets can display it; on iOS the equivalent snapshot is kept in the app
  group container. Anyone who can see the home screen can see widget data.

Diary, recipe, therapy and visit data currently have **no automatic expiry**
in the app; they remain until the user deletes the entries or removes the
app data. Android backups of app data are disabled
(`android:allowBackup="false"`). [DA COMPLETARE: confirm backup behaviour
on iOS and in release builds, and state it accurately.]

### Sensor connection data

- **Direct Bluetooth sensors:** the app scans for and connects to nearby
  CGM sensors over Bluetooth Low Energy and receives readings directly.
  Sensor identifiers and signal information are processed on the device to
  maintain the connection. For the Dexcom G7 direct integration, receiver
  certificates and a private key supplied by the user are stored in secure
  storage on the device; they are never hard-coded in the app.
- A BLE diagnostics screen exists only in debug builds with an explicit
  build flag. Its in-memory log (adapter state, advertisement signal
  strength, connection events) is shown on screen and can be copied by the
  user; it is not uploaded by the app.

### Dexcom cloud connection (optional)

If the user connects a Dexcom account, sign-in happens through Dexcom's
OAuth pages in the browser; GlucoFree never sees the user's Dexcom
password. The GlucoFree server exchanges the authorisation code using
server-side credentials and keeps the resulting Dexcom access and refresh
tokens in a server-side session. The app stores only an opaque GlucoFree
session identifier in secure storage (on mobile) or a `Secure; HttpOnly`
cookie (on web).

The server requests estimated glucose values (EGVs) from the Dexcom API
(sandbox or EU environment, depending on configuration) and returns
timestamps, values, trend and transmitter model to the app. The server does
not persist glucose readings from this flow; it processes them in memory to
answer the request. Session lifetime is about 8 hours with the in-memory
store, or up to 30 days (renewed while in use) when the persistent
encrypted session store is configured. Disconnecting in the app deletes the
server session and the locally stored identifier.

[DA COMPLETARE: confirm the production Dexcom environment, the exact
scopes requested, and the contractual basis/partnership status before
offering this connection to users. No Dexcom partnership approval is
claimed by this draft.]

### Meal-photo recognition (optional, per use)

When the user asks for carbohydrate estimation from a photo:

1. The photo is resized (max 1280 px) and re-encoded as JPEG on the device,
   which removes the original file metadata. The user can add a short
   free-text note about the meal (max 500 characters).
2. Photo and note are sent over HTTPS to the GlucoFree server. The server
   additionally strips image metadata chunks before forwarding.
3. The server sends the image and note to **Cloudflare Workers AI**
   (currently the `@cf/google/gemma-4-26b-a4b-it` model) for recognition.
   The request asks the provider not to store the completion
   (`store: false`); the provider's own terms and retention apply.
   [DA COMPLETARE: verify Cloudflare Workers AI data-processing terms,
   retention and region for the account actually used.]
4. Up to four recognised food names (not the photo) are looked up in
   **Open Food Facts** and **USDA FoodData Central** to cross-check
   carbohydrate values. Those services receive the food-name query and the
   server's IP address.
5. The result (food items, estimated portions and carbohydrates, sources)
   is returned to the app. The photo itself is **not stored** by the
   GlucoFree server code and is not saved into the diary; if the user saves
   the meal, only the resulting diary entry is kept on the device.

The app warns the user before sending and asks them to check the photo does
not show people or documents. Meal estimates are approximate.

Nutrition-label OCR is different: on Android it runs **on the device** with
Google ML Kit Text Recognition; on iOS it uses Apple's on-device Vision
framework. Label photos are not uploaded by this feature. [DA COMPLETARE:
verify current ML Kit terms, including any diagnostics data the SDK itself
may collect, before distribution.]

### Optional clinical sync and sharing

Some builds can be configured with a private GlucoFree clinical-sync
server. This is off by default and requires a personal sync key issued by
the operator; there is no self-service registration in the code.

If the user activates it with their key:

- Glucose readings (timestamp and mg/dL value, from the direct-sensor
  session) are uploaded automatically over HTTPS to the configured server
  and stored in its SQLite database under a pseudonymous owner identifier.
  The upload key itself is stored on the device in secure storage and only
  as a SHA-256 hash on the server.
- While offline, pending readings (up to 7 days / 12,000 readings) are kept
  in secure storage on the device and retried automatically.
- The server deletes readings older than **90 days** automatically
  (checked hourly and at startup).
- The user can pause uploads at any time. Pausing does not delete readings
  already on the server and does not revoke an active share code.
- The user can generate a **share code** so a clinician (or anyone given
  the code) can view readings in a web page, in 24-hour slices over the
  last 14 days. Share codes are bearer credentials: whoever has the code
  can view the data until it expires (**7 days**) or the user revokes or
  replaces it. Only the hash of the code is stored on the server.
- There is currently **no self-service deletion** of the server-side
  profile from the app. The operator can delete a profile, its readings
  and its share code with an administrative command.
  [DA COMPLETARE: user-facing deletion/export process and response times.]

Readings in the clinical database are currently stored in plaintext at
rest on the server volume; see `SECURITY.md` for this and other known
limitations. [DA COMPLETARE: hosting provider, region, volume/backup
encryption and retention for the clinical server actually operated.]

### Reports and export

The app can generate PDF reports (90-day summary, optional diary entries
and therapy profiles, visit-preparation report) entirely on the device.
The user chooses where to save the file through the system file picker.
GlucoFree does not upload reports; once saved or shared by the user, the
file is outside GlucoFree's control and contains health data, so it should
be handled accordingly. There is currently no full data-export (for
example JSON/CSV of the whole diary) in the app.
[DA COMPLETARE: decide and document the data-portability/export offer.]

### External links and portals

The Connections section can open external websites and apps (for example
Dexcom Clarity, Abbott LibreView, Medtronic CareLink, MicroTech Pancares,
app-store pages, nutrition-source pages and a scientific reference). These
open in the browser or the respective app; GlucoFree does not send diary or
glucose data to them, but the destination receives the usual technical
data of a web visit and its own privacy notice applies.

### Logs and technical data

The server code in this repository does not write application logs
containing health data, photos, tokens or request bodies. However, the
hosting and network providers necessarily process technical data such as IP
addresses, timestamps, requested paths and user-agent strings, and may
keep access logs under their own policies. The meal-recognition endpoint
keeps short-lived in-memory counters keyed by an HMAC of the client IP
address (IPv6 addresses are truncated to a /64 prefix first) to enforce
rate limits and quotas; these counters reset per minute/day and are not
persisted. [DA COMPLETARE: list the actual hosting/log setup for each
operated service, log retention, and who can access logs.]

## Third-party services actually used by the code

Depending on build configuration and which optional features are used:

| Service | What it receives | When |
| --- | --- | --- |
| Dexcom API (sandbox/EU) | OAuth authorisation flow; server requests EGVs with the user's tokens | Only if the user connects Dexcom |
| GlucoFree server (project-operated; deployed on Render at glucofree.onrender.com from the `glucofree/glucofree` repository, together with the public website) | Session identifiers; meal photo + note; clinical readings if sync is activated | Optional features above |
| Upstash Redis | AES-256-GCM-encrypted Dexcom session payloads under hashed keys | Only if persistent sessions are configured |
| Cloudflare Workers AI | Meal photo and note | Only when the user requests photo recognition |
| Open Food Facts | Recognised food names (queries) | During photo recognition cross-check |
| USDA FoodData Central | Recognised food names (queries) | During photo recognition cross-check |
| Google ML Kit (Android) | Nutrition-label image, processed on device | Only when the user scans a label |
| Apple Vision (iOS) | Nutrition-label image, processed on device | Only when the user scans a label |
| GitHub | Repository, issues, pull requests (contributor data) | Development only, not app use |

[DA COMPLETARE: for each service actually operated in production, confirm
the provider entity, processing region, data-processing agreement and
international-transfer mechanism. Remove rows for services not used in the
distributed build, and add any that are.]

## Permissions and why they are requested

Android:

- **Bluetooth scan/connect** (and, on Android 11 and earlier, coarse/fine
  location, which older Android versions require for BLE scanning; the app
  declares `neverForLocation` for modern Bluetooth scanning): to find and
  connect to CGM sensors. The app does not use location for tracking.
- **Camera**: to scan the code on a sensor and to photograph meals or
  nutrition labels. Sensor-code scans are not saved.
- **Notifications, vibration**: glucose alerts and monitoring status.
- **Foreground service (connected device / data sync), receive boot
  completed**: keep sensor monitoring and scheduled Dexcom history refresh
  running and restore them after restart.
- **Internet / network state**: the optional online features above.

iOS:

- **Bluetooth**: to detect/connect to sensors.
- **Camera**: to read the code on a sensor.
- **Photo library**: to choose a meal photo.

Permissions can be revoked in system settings; features that need them
will stop working, but locally stored data is not deleted by revoking a
permission.

## Purposes and legal bases

Data is processed to provide the functions the user asks for: displaying
and alerting on glucose values, keeping a diary and therapy history,
estimating carbohydrates, producing reports, and — only if activated —
syncing/sharing readings for a clinical visit. Technical data is processed
to operate and secure the services.

[DA COMPLETARE: legal basis for each purpose, in particular for health
data (for example explicit consent and/or another Article 9 GDPR
condition), how consent is captured and withdrawn in the app, and whether
any processing is mandatory. This must be settled with a professional
before distribution.]

## Retention summary

| Data | Retention in current code |
| --- | --- |
| Direct-sensor history on device | Pruned after about 91 days |
| Diary / recipes / therapy / visit data on device | Until the user deletes entries or app data |
| Preferences and widget snapshot | Until changed, app data removed, or widget removed |
| Dexcom server session | ~8 hours (memory store) or up to 30 days renewed (persistent store); deleted on disconnect |
| Meal photo and note | Not stored by GlucoFree server code; provider retention per its terms [DA COMPLETARE: verify] |
| Clinical-sync readings on server | Deleted automatically after 90 days |
| Clinical share code | Expires after 7 days, or on revoke/replace |
| Rate-limit counters | In memory; reset per minute/day |
| Hosting access logs | [DA COMPLETARE: provider and retention] |

## Your choices and rights

In the app today, users can: disconnect Dexcom (deleting the server
session), pause clinical uploads, revoke or replace a share code, delete
individual diary entries, export PDF reports, revoke system permissions,
and delete all local data by removing the app's data/uninstalling.

[DA COMPLETARE: how users exercise applicable rights (access, rectification,
erasure, restriction, portability, objection, withdrawal of consent),
identity verification for server-side data given there are no accounts,
response times, and the competent supervisory authority / complaint route
for the distribution countries.]

## Children

[DA COMPLETARE: minimum age / whether the app is offered to minors, and how
parental consent would work if so. Until decided, the app should not be
marketed to children.]

## Security measures and limitations

See `SECURITY.md` for the current measures (secure on-device storage,
server-side Dexcom credentials, encrypted persistent sessions, hashed
clinical credentials, metadata stripping for meal photos, CI secret
scanning) and the known limitations (meal endpoint without per-user
authentication, clinical database plaintext at rest). No system is
perfectly secure; users should protect their device, sync key and share
codes like passwords.

## Changes to this notice

[DA COMPLETARE: how changes will be announced (in-app, website, version
history) and how material changes to optional data flows will be
consented to.]

## Contact

Project contact: **glucofree.project@gmail.com**.
[DA COMPLETARE: controller and, if applicable, DPO contact details.]

## Da completare prima della pubblicazione/distribuzione

- [ ] Legal form/name/address of the controller; DPO assessment.
- [ ] Distribution countries and competent supervisory authority.
- [ ] Legal bases, especially for health data; in-app consent flows.
- [ ] Production service inventory: hosting, regions, DPAs, transfers,
      log retention and access for Dexcom, Render (or actual host),
      Upstash, Cloudflare, Open Food Facts and USDA.
- [ ] Cloudflare Workers AI retention/terms verification; ML Kit terms.
- [ ] Clinical-sync: volume/backup encryption, operator access, deletion
      and export process, response times.
- [ ] Full data export/portability decision; iOS backup behaviour.
- [ ] Children/minimum-age decision.
- [ ] Align the website privacy page (in `glucofree/glucofree`) and any in-app
      privacy text with this notice; provide the user-facing version in
      the language(s) of distribution.
- [ ] Professional privacy/legal review, and regulatory (for example MDR)
      assessment, before commercial distribution.
