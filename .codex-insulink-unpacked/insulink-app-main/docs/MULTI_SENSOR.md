# Several sensors at once

The app can hold more than one CGM sensor: a new sensor warming up while the old
one still runs, or a Dexcom G7 and a FreeStyle Libre 3 worn together. Each can be
stopped on its own.

## One primary, the rest held

Exactly one sensor is the **primary**. Only its readings reach the long-term
archive, the account (`GlucoseSync`), the alarms, the forecast, the ongoing
notification and the home-screen widget. Two sensors feeding the same history
would interleave two calibrations minute by minute, so the others are held,
read and shown on the sensor page, and nothing more.

The primary lives in the original single-sensor keys of `CgmStore`
(`cgm.type`, `g7.resolved_key`, `g7.pairing_code`). Everything that reads them
(the sensor page, expiry, `SensorSync`, restore) is unchanged. The additional
sensors are a JSON list of `SensorSlot`s under `cgm.secondary`, managed by
`SensorSlots`. Per-sensor data was always keyed by the sensor key, so switching
the primary only rewrites the identity keys and moves no data.

## Who is primary

- The sensor already delivering stays primary.
- A sensor added while another is held carries `takeover`. With its first glucose
  value, i.e. once its warm-up is over, the service promotes it
  (`CgmTaskHandler.onLinkReading`). The old one stays held until it expires
  (forgotten like the primary, `CgmController._stopExpiredCompanions`) or the
  user stops it.
- The user can make any held sensor the primary from the sensor page. That drops
  every pending takeover: the choice wins.
- Stopping the primary promotes the oldest held sensor, and the service keeps
  running for it.

## The archive takes the primary from the moment it took over

Both connections re-offer their whole in-memory session on every delivery, which
is what makes reporting restart-safe. After a switch, that would write the new
primary's past over the minutes the old one had already archived, and the two
sensors' readings would alternate in the history. So every promotion stamps
`cgm.primary_since`, and `PrimaryArchive` keeps only minutes from then on. A
store that never saw a switch has no stamp and keeps everything, as before.

The connections therefore no longer write the archive themselves: they hand the
readings to `onArchive`, and the host writes them for the primary only.

## The service isolate

`CgmTaskHandler` holds a `SensorLinkSet`: one `HeldSensorLink` per sensor, each
with its own `CgmConnection` and its own connect, backoff, stuck and stale clocks
(`HeldSensorLink.tick`). The set is reconciled against the store at start and
whenever the UI sends `sensors` (added, stopped or switched a sensor), so a
change never restarts the service or drops another sensor's link.

The service-wide escalation (restart the service, then the process) fires only
when NO held sensor has delivered for its window: a sensor that still delivers
proves the BLE stack is alive. The connection-lost alarm follows the primary.

## BLE contention

- **Scans are serialized** through `BleScanGate`. flutter_blue_plus runs one scan
  at a time and a second `startScan` silently ends the first, which then reports
  "no sensor found".
- **A broad G7 scan excludes the sensors already held.** A G7 is keyed by its BLE
  id, so a new G7's pairing scan skips those ids and cannot pick up the old G7
  (the "key-confirmation mismatch" trap of pairing the wrong sensor).
- Only one sensor may wait for its first scan at a time: "Add another sensor" is
  dimmed until every held sensor has been found.
- The Fitbit band and the pod never scan in the service and are unaffected.
  The band's pairing scan in the UI isolate is outside the gate (per isolate).

## Every held sensor is in the account

`SensorSync.syncSlot` registers each held sensor, not only the primary, as soon as
its identity is complete: a Libre 3 right after its NFC scan (the service syncs
all sensors when the UI reports a change), a G7 with its first reading, which is
the first moment its session key exists. Stopping an additional sensor stamps its
record as discarded, like stopping the primary does. So the device history lists
a sensor that was only ever worn alongside.

The account history handles the overlap (`docs/DEVICE_HISTORY.md`): a sensor
ends at the start of the first device begun after its LAST REPORT (blob
`sensor_start` + `latest.secs`), so one still reporting once its successor
started reads as running until it expires or is stopped. A reinstall restores
every sensor the history counts as running (`SensorRestoreSet`, read off
`/sensor/history/`): the most recently reporting one becomes the primary, the
other G7s are held next to it again. A Libre 3 needs its own NFC scan and is
restored only as the primary.

## Races handled
- Reconciles run serialized; a held link takes the stored takeover flag, so a
  primary the user picked is never overridden by a late first reading.
- A takeover re-reads the store and feeds the primary pipeline only if it stood.
- `_ensureReady` joins a bring-up in flight instead of building a second set.
- "Add another sensor" needs the primary found too: two broad G7 scans could
  pick up the same new sensor. The scan exclusion uses each sensor's BLE id.

## Not done
- No per-sensor alarms and no combined value.
- Two Libre 3 at once share the one native security channel; untested.
