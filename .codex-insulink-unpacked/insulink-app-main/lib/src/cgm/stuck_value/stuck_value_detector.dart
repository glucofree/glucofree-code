import 'dart:collection';

/// A run of bit-identical glucose readings at the newest end of the history,
/// long enough that the sensor is most likely frozen (`docs/STUCK_SENSOR.md`).
class StuckValueRun {
  const StuckValueRun({
    required this.mgdl,
    required this.startSecs,
    required this.endSecs,
    required this.readings,
  });

  /// The value the sensor keeps repeating, in mg/dL.
  final int mgdl;

  /// Session clock (seconds since sensor start) of the first identical reading.
  /// Identifies the episode: a new run starts at a new second.
  final int startSecs;

  /// Session clock of the newest identical reading.
  final int endSecs;

  /// How many readings in a row carry [mgdl].
  final int readings;

  /// Time from the first to the newest identical reading.
  Duration get span => Duration(seconds: endSecs - startSecs);

  /// [span] for the warning text: "45 min", "2 h 5 min" or "3 h". The unit
  /// symbols read the same in German and English.
  String get spanLabel {
    final hours = span.inHours;
    final minutes = span.inMinutes % Duration.minutesPerHour;
    if (hours == 0) {
      return '$minutes min';
    }
    return minutes == 0 ? '$hours h' : '$hours h $minutes min';
  }
}

/// Finds a sensor that keeps reporting the exact same mg/dL value.
///
/// Real interstitial glucose drifts by at least a unit within minutes, so a run
/// of [minReadings] identical readings spanning [minSpan] is a frozen sensor,
/// not a flat line. Works on the session history (seconds since sensor start →
/// mg/dL) that both sensors keep, so it is sensor-agnostic, includes backfill
/// and survives a service restart. Readings more than [maxGap] apart do not
/// count as consecutive. Values at the sensors' display edges are never judged:
/// a sensor pins LO/HI there legitimately, and calling a real low a fault
/// would be the dangerous mistake.
class StuckValueDetector {
  const StuckValueDetector({
    this.minReadings = 10,
    this.minSpan = const Duration(minutes: 45),
    this.maxGap = const Duration(minutes: 15),
  });

  final int minReadings;
  final Duration minSpan;
  final Duration maxGap;

  /// At or below this a sensor reports "LO" rather than a measured value.
  static const _lowEdgeMgdl = 40;

  /// At or above this a sensor reports "HI" rather than a measured value.
  static const _highEdgeMgdl = 400;

  /// The stuck run at the newest end of [history], or null when the newest
  /// readings are not frozen.
  StuckValueRun? detect(SplayTreeMap<int, int> history) {
    final run = trailingRun(history);
    if (run == null || !_judgeable(run.mgdl)) {
      return null;
    }
    if (run.readings < minReadings || run.span < minSpan) {
      return null;
    }
    return run;
  }

  /// The run of identical, gap-free readings ending at the newest one,
  /// whatever its length; null for an empty history.
  StuckValueRun? trailingRun(SplayTreeMap<int, int> history) {
    final endSecs = history.lastKey();
    if (endSecs == null) {
      return null;
    }
    final mgdl = history[endSecs]!;
    var startSecs = endSecs;
    var readings = 1;
    for (
      var earlier = history.lastKeyBefore(startSecs);
      earlier != null && _continues(history, earlier, startSecs, mgdl);
      earlier = history.lastKeyBefore(startSecs)
    ) {
      startSecs = earlier;
      readings++;
    }
    return StuckValueRun(
      mgdl: mgdl,
      startSecs: startSecs,
      endSecs: endSecs,
      readings: readings,
    );
  }

  /// Whether the reading at [earlierSecs] extends a run of [mgdl] that
  /// currently begins at [startSecs].
  bool _continues(
    SplayTreeMap<int, int> history,
    int earlierSecs,
    int startSecs,
    int mgdl,
  ) {
    return history[earlierSecs] == mgdl &&
        startSecs - earlierSecs <= maxGap.inSeconds;
  }

  bool _judgeable(int mgdl) => mgdl > _lowEdgeMgdl && mgdl < _highEdgeMgdl;
}
