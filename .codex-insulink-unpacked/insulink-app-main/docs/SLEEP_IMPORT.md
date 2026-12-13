# Sleep import from Health Connect

Sleep, resting pulse and breathing rate reach the app through Health Connect,
written there by the Google Health app (Fitbit Air). `GoogleHealthImporter`
re-reads the last 30 days on every import; the result is folded into the day
archive and `GoogleHealthSync` mirrors the whole archive to the account (full
replace).

## Who imports, and when

- **The UI** (`GoogleHealthState.refreshIfConnected`): on a cold start and every
  resume (`main.dart`), on opening the Sport page and every 5 min while it is
  open, and on pull to refresh. Only with the app on screen.
- **The service** (`BackgroundSleepImport`, from the 30 s watchdog tick): at
  most every 30 min, with the app closed too. It reads only the last three days
without the pulse (`importRecent`), keeps yesterday and today, and uploads only
when the archive changed. It needs Health Connect's
  "read in the background" grant (`READ_HEALTH_DATA_IN_BACKGROUND`), which
  `HealthPermissions.request` asks for together with everything else when the
  user connects. Without it the service does not read, and the UI's import on
  the next open stays the only one.

Both share one stamp (`google_health.last_import`): automatic imports skip when
either isolate imported within their window (UI 15 min, service 30 min).

## The service never writes the archive

The UI holds the archive in memory and persists it on every live pulse sample,
so anything the service wrote there would be overwritten within a second. The
service puts what it read into an inbox (`google_health.background_days`,
`GoogleHealthHandoff`) instead. The UI folds the inbox in at the start of every
refresh and when it loads, then empties it, unless the service added to it meanwhile (the next adoption
takes that). The service still uploads at once:
it sends the stored archive with the inbox merged on top.

## Merging per metric

The `health` plugin catches every exception on the native side and answers with
an empty list, so a missing metric in a fresh read is not evidence that it is
gone. `GoogleHealthArchiveMerge` merges per metric: a value only replaces a
value, never a gap. Fresh reads win where they have a value; a pulled account
copy only fills what this device lacks.

## Uploads that do not land

`GoogleHealthSync.send` sets `google_health.upload_pending` before the request
and clears it only on an API success. Every service import tick resends the
stored archive while the mark is set, so a night read offline still reaches the
account and the web panel without waiting for the next import.

## Access problems are shown, not swallowed

A permission withdrawn in Health Connect used to stop every import silently,
with the old values on screen as if they were current. Now each import's result
is kept (`connectFailure`) and the device page shows it above the values
(`GoogleHealthAccessNotice`): a danger notice when a permission is missing, a
warning notice when only the background grant is missing. Both carry an
"Allow" pill that runs the connect prompt again.

## The morning summary

After a background import, `SleepSummaryNotice` posts "Last night: You slept
7 h 12 min." once per night: only for a night that ended today, at least 2 h
long (a nap is not the night), and only once per wake day
(`sleep_summary_told`). It stays quiet when the app's own archive already
holds the night (the user saw it there), and when the night ended before 04:00
(likely its first half, cut by waking up). Quiet channel, no sound or vibration. Silent mode
"everything" holds it back without marking it told. A tap opens the sleep page
(`SleepNotificationTap`, wired in `main.dart` like `DetectedTrainingTap`). The
switch is `NotificationSetting.sleepSummary` (`sleep_summary_alert`, default
on), under Notifications, Sleep, and synced with the account settings.

## Why sleep used to go missing for days

Reported: sleep sometimes did not show up for several days. The user's export
backed it up: the account's health days stopped eight days before the export
while the pulse curve kept syncing, and one day held a nap's 37 minutes next to
a six-hour night timeline.

- **A failed read looked like no data**, and the old merge replaced whole days,
  so one failed sleep read erased stored nights; the push carried that to the
  account. Fixed by the per-metric merge.
- **The account pull overwrote this device.** A night whose push had not landed
  was replaced by the older account copy on the next cold start.
- **Runs that read nothing stamped the throttle.** A refresh that met a running
  import, or the Sport page's timer firing in the background, reported success
  and wrote the stamp, so the next resume skipped its import. A thrown import
  left `busy` set for the life of the UI isolate, turning every later refresh
  into such a no-op. Now a busy or backgrounded refresh returns false without a
  stamp, and `busy` is reset in a `finally`.
- **A nap could replace the night's minutes.** Two sessions ending on one day
  now keep the longer one, as the stage timeline already did.

## What still delays sleep

- The Google Health app writes a night into Health Connect only when it syncs
  the band, which can be hours later. Nothing on this side can make it earlier.
- A partial stage read (one of the five stage types failing alone) cannot be
  told from an empty one. `GoogleHealthArchiveMerge` keeps the archived night
  when the fresh one overlaps it, lacks a stage it had and is shorter in all;
  a first read that is already partial has nothing to fall back on.
- The background import rides the CGM foreground service, like the band. With
  no sensor and no workout running there is no service, and sleep waits for the
  app to be opened.
