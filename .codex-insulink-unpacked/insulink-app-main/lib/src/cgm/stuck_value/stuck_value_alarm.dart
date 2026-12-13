import 'dart:collection';

import 'stuck_value_detector.dart';

/// Posts the stuck-value warning; false when it was held back (silent mode), so
/// the episode is not counted as warned and the warning still comes later.
typedef StuckValueNotify = Future<bool> Function(StuckValueRun run);

/// Turns [StuckValueDetector] runs into one warning per episode.
///
/// Runs in the service isolate after every valid reading, next to (never in
/// place of) the glucose alarms. An episode is one run of a frozen value: it is
/// warned once, and withdrawn as soon as the newest reading differs. Backfill
/// that extends the same run further into the past is the same episode and
/// does not warn again. The episode lives in memory, so a service restart in
/// the middle of one warns once more (the same trade-off as the glucose zone,
/// `docs/ALARMS.md`).
class StuckValueAlarm {
  StuckValueAlarm({
    required this.notify,
    required this.clear,
    this.detector = const StuckValueDetector(),
  });

  final StuckValueNotify notify;
  final Future<void> Function() clear;
  final StuckValueDetector detector;

  StuckValueRun? _warned;

  /// Evaluate the newest end of [history] and warn or withdraw accordingly.
  Future<void> check(SplayTreeMap<int, int> history) async {
    final run = detector.detect(history);
    if (run == null) {
      await _endEpisode();
      return;
    }
    if (_sameEpisode(run)) {
      return;
    }
    if (await notify(run)) {
      _warned = run;
    }
  }

  /// Whether [run] continues the episode already warned about: same value and
  /// begun no later than it (a later start means the value changed in between).
  bool _sameEpisode(StuckValueRun run) {
    final warned = _warned;
    return warned != null &&
        warned.mgdl == run.mgdl &&
        run.startSecs <= warned.startSecs;
  }

  Future<void> _endEpisode() async {
    if (_warned == null) {
      return;
    }
    _warned = null;
    await clear();
  }
}
