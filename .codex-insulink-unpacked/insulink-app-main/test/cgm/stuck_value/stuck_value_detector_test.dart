import 'dart:collection';

import 'package:flutter_test/flutter_test.dart';
import 'package:insulink/src/cgm/stuck_value/stuck_value_detector.dart';

/// Builds a session history of [values] read every [stepSecs] seconds.
SplayTreeMap<int, int> historyOf(List<int> values, {int stepSecs = 300}) {
  return SplayTreeMap.of({
    for (var index = 0; index < values.length; index++)
      3600 + index * stepSecs: values[index],
  });
}

void main() {
  const detector = StuckValueDetector();

  test('ten identical readings over 45 min are a stuck sensor', () {
    final run = detector.detect(historyOf([118, 119, ...List.filled(10, 120)]));
    expect(run, isNotNull);
    expect(run!.mgdl, 120);
    expect(run.readings, 10);
    expect(run.span, const Duration(minutes: 45));
  });

  test('nine identical readings are not enough', () {
    expect(detector.detect(historyOf(List.filled(9, 120))), isNull);
  });

  test('a single different reading at the end breaks the run', () {
    expect(detector.detect(historyOf([...List.filled(12, 120), 121])), isNull);
  });

  test('a flat but moving trace is not stuck', () {
    final wobble = [for (var index = 0; index < 20; index++) 100 + index % 2];
    expect(detector.detect(historyOf(wobble)), isNull);
  });

  test('the one-minute Libre cadence needs the full 45 min span', () {
    expect(
      detector.detect(historyOf(List.filled(40, 130), stepSecs: 60)),
      isNull,
    );
    expect(
      detector.detect(historyOf(List.filled(46, 130), stepSecs: 60)),
      isNotNull,
    );
  });

  test('readings across a gap longer than 15 min are not consecutive', () {
    final history = historyOf(List.filled(5, 120))
      ..addAll({for (var step = 0; step < 6; step++) 9000 + step * 300: 120});
    expect(detector.detect(history), isNull);
  });

  test('values pinned at the LO and HI edges are never judged', () {
    expect(detector.detect(historyOf(List.filled(12, 40))), isNull);
    expect(detector.detect(historyOf(List.filled(12, 400))), isNull);
    expect(detector.detect(historyOf(List.filled(12, 41))), isNotNull);
  });

  test('a long run reads as hours and minutes', () {
    StuckValueRun lasting(int minutes) => StuckValueRun(
      mgdl: 120,
      startSecs: 0,
      endSecs: minutes * 60,
      readings: 10,
    );
    expect(lasting(45).spanLabel, '45 min');
    expect(lasting(125).spanLabel, '2 h 5 min');
    expect(lasting(180).spanLabel, '3 h');
  });

  test('an empty history has no run', () {
    expect(detector.detect(SplayTreeMap()), isNull);
  });
}
