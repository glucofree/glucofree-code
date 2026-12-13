# Stuck sensor

A failing sensor can freeze: it keeps sending readings, but every one carries
the same number. The chart then shows a perfectly flat line that looks like a
calm, stable glucose. Real interstitial glucose is never that still. Even a
quiet night drifts by a unit or two between five-minute readings, so a long run
of bit-identical values means the sensor, not the body, has stopped moving.

## The rule

`StuckValueDetector` (`lib/src/cgm/stuck_value/`) looks at the newest end of
the session history (seconds since sensor start to mg/dL) and calls it stuck
when

1. at least **10 readings** in a row carry **exactly the same mg/dL value**,
2. the first and the newest of them are at least **45 minutes** apart, and
3. no two of them are more than **15 minutes** apart (a value that happens to
   match across an outage is not a run).

At the G7's five-minute cadence both limits meet at 10 readings. The Libre 3
reads every minute, so for it the 45 minutes decide. The limits are
deliberately conservative: a false warning teaches people to ignore warnings.

**Values at the display edges are never judged** (40 mg/dL and below, 400 and
above). That is where a sensor pins "LO" or "HI" for real, and calling a real
low a sensor fault would be the dangerous mistake.

Because the rule reads the history rather than a counter of its own, it covers
backfilled readings too, and it survives a service restart: the history is
persisted and reloaded with the connection.

## The warning

- **Notification** (id 108, the plain warning channel, `alarm.stuck_value`):
  posted by `StuckValueAlarm` in the service isolate after every valid reading,
  so it works with the app closed. **Once per episode**: an episode is one run of
  the frozen value, and backfill that stretches the same run further back does
  not warn again. Withdrawn as soon as the newest reading differs. Silent mode
  holds it back without counting it as given, so it still comes when silent
  mode ends, like the expiry warning. The episode is kept in memory, so a
  service restart in the middle of one warns once more.
- **Overview and sensor page**: `CgmController.stuckValue` runs the same
  detector over the same session history. While it holds, `StuckValueNotice`
  stands above the overview chart, next to the other notices, and under the
  sensor head in `SensorStatusBox`. It is not dismissible: it states what is
  true now. It also leaves once the headline value goes stale (no reading for
  10 min): a sensor that stopped sending is a connection problem, not a frozen
  value, and the stale headline already says so.

## The loop stands down

The automated delivery may not dose on a frozen value. `LoopGlucose` runs the
same detector over its archive and refuses the input as `frozenValue`; the loop
then records `LoopReason.sensorFrozen`, cancels its temporary rate and leaves
the pod on the scheduled basal (no micro bolus, no suspend decision). It
resumes on its own with the first cycle after the value changes. Details in
`docs/LOOP.md`, "The trust boundary".

The warning texts give the span as hours and minutes (`StuckValueRun.spanLabel`:
"45 min", "2 h 5 min").

## What it does not do

It never touches the glucose alarms or the pre-warning. A frozen value inside an
alarm zone still alarms exactly as before. Suppressing an alarm
because the sensor *might* be wrong would trade a possible false alarm for a
possibly missed real one.

There is no settings toggle. If false warnings turn up in practice, raise the
limits before adding a way to switch it off.
