# Bolus factors by time of day

The correction factor and the carbohydrate factor are **schedules**, one whole
number per hour of the day, exactly like the basal profile carries one rate per
hour. `lib/src/profile/bolus/factor_schedule.dart`.

> Not a medical device. The schedule changes what the calculator and the
> automation hand somebody, so read `docs/LOOP.md` before changing who reads it.

## Why per hour and not blocks

The basal profile is 24 hourly values with a 24-bar editor, and the factors
reuse both (`BasalBarChart` with its own value range, `HourValueStepper`). A
"block" is then simply a run of equal hours. A person who never changes their
factor has a flat schedule, and the editor's "use this value all day" turns any
schedule back into one.

The glucose target is deliberately NOT a schedule: it is a range that also
draws the chart band, the time-in-range statistics and the alarms' context, so
making it time-dependent is a larger change than the two dividing factors.

## Who reads which hour

| Reader | Hour |
|---|---|
| bolus calculator (`ProfileBolusState.suggestedBolus`), the injection sheet and both alarm suggestions | now (the `at` parameter, defaulting to now) |
| rescue carbs (`suggestedRescueCarbs`) | now |
| automation (`LoopLimits.load`) | now, re-read every cycle |
| carbs on board for the loop (`CarbsOnBoard.coverUnits`) | each meal's own time, the factor its bolus was sized with |
| basal suggestion (`BasalSuggestion`) | the hour being judged |
| factor suggestion (`FactorCheck`) | the average over each stretch of the day; adopting scales those hours (see below, and `docs/SETTINGS_SUGGESTIONS.md`) |

## Storage and sync

Two keys per factor (`FactorScheduleSetting`):

| Key | Holds |
|---|---|
| `bolus_correction_schedule`, `bolus_carb_schedule` | JSON list of 24 integers, index = local hour |
| `bolus_correction_factor`, `bolus_carb_factor` | the single value older readers know: the rounded daily average |

Both ride the account settings blob and both are held for confirmation when
they arrive from outside (`docs/REMOTE_SETTINGS.md`).

Reading:

1. No schedule stored, or one that is not exactly 24 numbers: the single value
   becomes a flat schedule. **This is the migration**, and it means nothing
   changes for anybody until they edit the schedule.
2. A flat schedule whose single value differs: the single value wins. Only a
   client that knows nothing of schedules writes one without the other (an
   older app, an older panel), and its edit is the newer one.
3. A shaped schedule whose daily average differs from the single value: the
   schedule is scaled (shape kept, on the grid, in bounds) to average the
   single value, for the same reason. Ignoring it would drop that edit unseen.
4. Otherwise the schedule, and the single value is ignored.

Every hour is clamped to the editor's bounds on read, like every other dosing
setting.

## Adopting a suggestion

A suggestion about a stretch of the day measures whether that stretch as a whole
is too strong or too weak, not how its hours relate to each other. So adopting
it **scales** those hours to the suggested average and keeps the shape the user
drew (`FactorSchedule.scaledTo`). On a flat schedule that is the same as setting
the suggested value.

## Tests

`test/profile/bolus/factor_schedule_test.dart`: migration, the legacy value
winning on a flat schedule, broken input, bounds, the round trip, the calculator
picking the hour, and scaling.
