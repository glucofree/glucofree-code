import 'dart:collection';

import 'package:flutter_test/flutter_test.dart';
import 'package:insulink/src/cgm/stuck_value/stuck_value_alarm.dart';
import 'package:insulink/src/cgm/stuck_value/stuck_value_detector.dart';

/// Records what [StuckValueAlarm] posts and withdraws.
class RecordingNotifier {
  final List<(int, Duration)> shown = [];
  int cleared = 0;
  bool muted = false;

  Future<bool> notify(StuckValueRun run) async {
    if (muted) {
      return false;
    }
    shown.add((run.mgdl, run.span));
    return true;
  }

  Future<void> clear() async {
    cleared++;
  }
}

void main() {
  late RecordingNotifier notifier;
  late StuckValueAlarm alarm;
  late SplayTreeMap<int, int> history;
  var nextSecs = 0;

  Future<void> read(int mgdl) async {
    history[nextSecs] = mgdl;
    nextSecs += 300;
    await alarm.check(history);
  }

  Future<void> readAll(int mgdl, int count) async {
    for (var reading = 0; reading < count; reading++) {
      await read(mgdl);
    }
  }

  setUp(() {
    notifier = RecordingNotifier();
    alarm = StuckValueAlarm(notify: notifier.notify, clear: notifier.clear);
    history = SplayTreeMap();
    nextSecs = 3600;
  });

  test('warns once per episode, however long it lasts', () async {
    await readAll(120, 9);
    expect(notifier.shown, isEmpty);
    await readAll(120, 20);
    expect(notifier.shown, [(120, const Duration(minutes: 45))]);
  });

  test('withdraws the warning when the value changes', () async {
    await readAll(120, 12);
    await read(122);
    expect(notifier.cleared, 1);
    await read(123);
    expect(notifier.cleared, 1);
  });

  test('a new frozen episode after a change warns again', () async {
    await readAll(120, 12);
    await read(122);
    await readAll(120, 10);
    expect(notifier.shown.length, 2);
  });

  test('backfill extending the same run does not warn again', () async {
    await readAll(120, 12);
    history[3600 - 300] = 120;
    await alarm.check(history);
    expect(notifier.shown.length, 1);
  });

  test('a warning held back by silent mode still comes later', () async {
    notifier.muted = true;
    await readAll(120, 12);
    expect(notifier.shown, isEmpty);
    notifier.muted = false;
    await read(120);
    expect(notifier.shown.length, 1);
  });

  test('nothing to withdraw when no warning was given', () async {
    await readAll(120, 3);
    await read(121);
    expect(notifier.cleared, 0);
  });
}
