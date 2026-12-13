# Offline and without an account

The app reads sensors, raises alarms and drives the pod over Bluetooth only, so
it keeps working for days without a network. What needed care is what happens
to the data in the meantime, and getting it to the account afterwards.

## Guest mode (no account)

"Continue without an account" on the sign-in page sets `guest_mode`
(`auth/guest_mode.dart`) and `AuthGate` lets the app open. Everything is
recorded locally as usual. `Request.send` does not even attempt an endpoint that
needs a session (anything but `/signin/`, `/signup/`, `/refresh/`): its 403 would
clear the session and throw the guest back to the sign-in page.

The profile shows `ProfileGuestBox` instead of the account card, with "Sign in
or sign up". Signing in from there runs `OfflineHandover` around the usual
sign-in pull:

1. `prepare` marks every replace-all collection unconfirmed in the
   `SyncLedger`, so the pull MERGES the account's copy with the local one and
   pushes the union, instead of replacing what was recorded offline.
2. `AccountSync.pullAll` runs as on any sign-in.
3. `finish` pushes what merges on pull but has no ledger (settings, HbA1c,
   Google Health days, pulse, events) and ends guest mode.

Glucose needs nothing here: the backlog below uploads the whole archive. The
pod and sensor mirror themselves on the next resume or reading; the basal
queue is persisted already.

## Changes that never reached the account (`SyncLedger`)

The nutrition, sport and inventory pulls replace a collection with the
account's copy. Each sync only guarded a push still in flight, in memory, so a
push that failed (offline, or no account) was forgotten and the next pull
reverted the change. Every collection push now marks `sync_dirty.<collection>`
on disk and clears it only when the account answers `success`. A pull of a
marked collection merges (local wins on the same key) and pushes the union.

The key has to be the item's identity, never its whole content: trainings and
inventory merge by id, meals by `Meal.logKey` (the millisecond they were
logged). Meals used to merge by their full JSON, so a meal edited since its last
confirmed push (the bolus the pod confirmed after logging, corrected photo
nutrients) did not match its own older copy on the account. Both were kept and
the doubled meal, carbs and insulin included, went back up
(`test/nutrition/meal_pull_merge_test.dart`).

Two more ways a meal change went missing:

- A change made while the previous push of the same collection was still on
  its way is not in that push. When that push was answered, it released the
  guard and cleared the ledger mark that the newer change had set, so a pull
  in the next three seconds replaced the change with the account's older copy.
  `NutritionSync` now releases only when no newer push was armed since
  (`test/nutrition/meal_push_guard_test.dart`).
- The service isolate appends meals straight to the store (a bolus from a
  notification, split bolus parts), while the UI's `MealState` saved its whole
  in-memory list on every change and wrote over them. `MealState` now takes in
  the meals the store has and it lacks before each change
  (`test/nutrition/meal_state_service_write_test.dart`).

The meal log keeps only the newest 200 meals on the phone (`MealStore.cap`,
applied on every save, pulls included); the account keeps the older ones. A
deleted meal is therefore not told to the account by its absence: `MealStore`
keeps its log key (`nutrition.meals_removed`) until a push carrying it as
`removed` is accepted, and the account replaces only the meals a push names
(insulink-api `docs/REPLACE_ALL_SYNC.md`). A meal whose time is edited gets a
new log key, so its old one is noted as removed. A pull leaves out meals whose
removal is still pending, so they cannot merge back
(`test/nutrition/meal_removed_keys_test.dart`).

`SportSync` had the same early guard release as the meal push and releases now
only when no newer push was armed (`test/sport/sport_push_guard_test.dart`).

Known cost: any other item deleted while offline comes back once on that merge.

## Glucose uploads (`GlucoseBacklog`)

`GlucoseSync.queue` holds unsent readings in memory and caps them at 5000, so a
long outage plus a service restart lost them for the account (the device kept
them). The backlog keeps `glucose_sync.uploaded_through`, the newest epoch minute
the account accepted, and every 15 min (from the service watchdog) sends the
archive past it oldest first in chunks of 500, moving the mark per accepted
chunk. Without a mark it starts at the archive's 90 day retention.

## Still needs a network

The forecast line, barcode lookups (OpenFoodFacts), map tiles behind a route,
and the data backup's account part.
