# Weekly review

A page with one calendar week at a time (`lib/src/analysis/weekly/`), opened
from the calendar button beside the analysis title and from the Monday morning
notification.

## What a week is

Monday 00:00 up to the next Monday 00:00, local time (`StatsWeek`). Both ends
are rebuilt from the calendar date, never by adding `Duration(days: 7)`: the
week holding a daylight saving change is 167 or 169 hours long, and an
absolute step would push every later week off midnight by that hour
(`docs/DAYLIGHT_SAVING.md`). `test/analysis/weekly/stats_week_test.dart`
covers the changeover weeks; run it with `TZ=Europe/Berlin` like CI does.

The page opens on the last COMPLETED week and steps back at most 12 weeks:
the glucose archive keeps 90 days.

## Where each figure comes from

No new maths. Every figure reuses what the rest of the app computes, so the
weekly page cannot disagree with the analysis tabs on a definition.

| Figure | Source |
|---|---|
| In / below / above range | `TimeInRangeBands` (coarse) over the archive |
| Average, GMI, CV | `GlucoseSummary` |
| Lows | low alarms in the event log (`glucose_low*`), as the events tab counts them |
| Bolus, carbs | the meal log (pump boluses are written there too) |
| Basal | the pod's hourly ledger (`PodStore.basalHours`, three weeks deep) |
| Steps, sleep | the daily activity and Google Health archives, averaged over the days that recorded any |
| Trainings | cardio trainings plus strength sessions started that week |

A figure without data that week is null and its row is left out, rather than
showing a zero nobody measured. The page applies the night compression filter
like every analysis tab.

Micro boluses of the automation are NOT in the insulin total: their ledger
only reaches back 24 hours.

## The comparison

Every row carries a `ChangeChip` against the week before: green where the
change went the good way, amber where not, muted where neither applies
(insulin, carbs). No chip without a week before to compare with, nor for a
change that rounds away in the figure's own precision.

## The notification

`WeeklySummaryNotice` runs on the service watchdog (no alarm, no scheduled
notification), so it needs a running service: a sensor or a workout. From
08:00 on the weekday the user picked (`WeeklySummaryDay`, Monday by default,
in the notification settings and synced) until the end of the day after, but
never past Sunday, it posts the week before once (a phone off for longer, or a
fresh install midweek, waits for the next week): time in range, average and
lows, plus the week before's time in range. When the settings suggestions
would change something it adds one sentence saying so, and the page ends in a
link to them (`docs/SETTINGS_SUGGESTIONS.md`); there is no second weekly
notification. The announced week is persisted, so a
restarted service does not post it twice. Silent mode holds it back without
marking it; switched off in the settings, the week is marked so turning it on
midweek posts nothing stale.

The notification line reads the raw archive, because the compression filter
needs the pulse store and the meal log the service does not search. The page
then shows the filtered figure, which can be a point or two higher.

A tap on it opens the page through `NotificationBodyTap`, the one router for
notification body taps (the detected training uses it too): it records the
request in `WeeklyStatsTap`, and `main.dart` pushes the page once a navigator
exists, also for a tap that launched the app.
