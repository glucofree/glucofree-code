import 'package:flutter_test/flutter_test.dart';
import 'package:insulink/src/analysis/weekly/stats_week.dart';
import 'package:insulink/src/analysis/weekly/weekly_figures.dart';
import 'package:insulink/src/analysis/weekly/weekly_sources.dart';
import 'package:insulink/src/analysis/weekly/weekly_summary_text.dart';
import 'package:insulink/src/localization/service_strings.dart';
import 'package:insulink/src/profile/glucose/profile_glucose_state.dart';

import '../../support/secure_storage_mock.dart';

final _glucose = ProfileGlucoseState(
  unit: GlucoseUnit.mgdl,
  targetLow: 70,
  targetHigh: 180,
  urgentLow: 55,
  low: 70,
  high: 180,
  urgentHigh: 250,
);

final _week = StatsWeek.containing(DateTime(2026, 11, 25));

/// Figures for [_week] and the week before, from the readings given for each.
(WeeklyFigures, WeeklyFigures) _figures(List<int> current, List<int> before) {
  final sources = WeeklySources(
    glucose: _glucose,
    readings: (span) => span == _week ? current : before,
    events: (span) => span == _week ? ['glucose_low'] : const [],
  );
  return (
    WeeklyFigures(_week, sources),
    WeeklyFigures(_week.previous, sources),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => installSecureStorageMock()['language'] = 'en');

  test('one line with the week before for comparison', () async {
    final (current, previous) = _figures([100, 100, 100, 200], [100, 200]);
    final body = await WeeklySummaryText(
      ServiceStrings(),
      _glucose,
    ).body(current, previous);
    expect(
      body,
      'Time in range 75 %, average 125 mg/dL, lows 1. Week before: 50 %.',
    );
  });

  test('no comparison without readings the week before', () async {
    final (current, previous) = _figures([100], const []);
    final body = await WeeklySummaryText(
      ServiceStrings(),
      _glucose,
    ).body(current, previous);
    expect(body, 'Time in range 100 %, average 100 mg/dL, lows 1.');
  });

  test('nothing to say for a week without readings', () async {
    final (current, previous) = _figures(const [], [100]);
    expect(
      await WeeklySummaryText(
        ServiceStrings(),
        _glucose,
      ).body(current, previous),
      isNull,
    );
  });
}
