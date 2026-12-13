// SPDX-License-Identifier: GPL-3.0-only

import 'package:cgm_app/care_data.dart';
import 'package:cgm_app/care_report.dart';
import 'package:cgm_app/glucose.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('GMI uses the last 7, 14, 30 and 90 full days independently', () {
    final end = DateTime(2026, 12, 1, 16, 25);
    final readings = [
      for (var steps = 90 * 288; steps >= 0; steps--)
        GlucoseReading(
          end.subtract(Duration(minutes: steps * 5)),
          switch (steps) {
            > 30 * 288 => 220,
            > 14 * 288 => 180,
            > 7 * 288 => 140,
            _ => 100,
          },
        ),
      GlucoseReading(end.add(const Duration(minutes: 5)), 390),
    ];
    // Readings label the following interval. At each cutoff use the older value
    // just before it and the new value starting exactly at the cutoff.
    final report = analyzeCareReport(
      end: end,
      readings: readings,
      events: const [],
      profiles: const [],
      source: 'Test',
      simulated: false,
      low: 70,
      high: 180,
    );
    final means = {7: 100, 14: 120, 30: 152, 90: 17760 / 90};
    expect(report.gmiEstimates.keys, [7, 14, 30, 90]);
    for (final entry in means.entries) {
      final estimate = report.gmiEstimates[entry.key]!;
      expect(estimate.coveragePercent, 100);
      expect(estimate.gmiPercent, closeTo(3.31 + 0.02392 * entry.value, 1e-8));
    }
  });

  test(
    'GMI skips long gaps and out-of-range markers instead of extrapolating',
    () {
      final end = DateTime(2026, 12, 1, 16, 25);
      final readings = [
        for (var steps = 5 * 288; steps >= 0; steps--)
          if (steps != 20)
            GlucoseReading(
              end.subtract(Duration(minutes: steps * 5)),
              steps == 21
                  ? 390
                  : steps == 1
                  ? 401
                  : 150,
            ),
        GlucoseReading(end.subtract(const Duration(days: 6)), 300),
      ];
      final report = analyzeCareReport(
        end: end,
        readings: readings,
        events: const [],
        profiles: const [],
        source: 'Test',
        simulated: false,
        low: 70,
        high: 180,
      );
      final sevenDays = report.gmiEstimates[7]!;
      expect(
        sevenDays.coveragePercent,
        closeTo(100 * (5 * 1440 - 15) / (7 * 1440), 1e-9),
      );
      expect(sevenDays.gmiPercent, closeTo(6.898, 1e-9));
      expect(report.gmiEstimates[14]!.gmiPercent, isNull);
      expect(report.gmiEstimates[30]!.gmiPercent, isNull);
      expect(report.gmiEstimates[90]!.gmiPercent, isNull);
    },
  );

  test(
    'hourly averages give each day equal weight and preserve empty hours',
    () {
      final readings = [
        for (final minute in [5, 10, 15])
          GlucoseReading(DateTime(2026, 11, 30, 8, minute), 100),
        GlucoseReading(DateTime(2026, 12, 1, 8, 15), 200),
        GlucoseReading(DateTime(2026, 12, 1, 8, 15), 200),
        GlucoseReading(DateTime(2026, 12, 1, 9), 135),
        GlucoseReading(DateTime(2026, 8, 30, 8, 15), 300),
      ];
      final report = analyzeCareReport(
        end: DateTime(2026, 12, 1, 11),
        readings: readings,
        events: const [],
        profiles: const [],
        source: 'Test',
        simulated: true,
        low: 70,
        high: 180,
      );
      expect(report.hourlyAverages, hasLength(24));
      expect(report.hourlyAverages[8], (mean: 150, days: 2));
      expect(report.hourlyAverages[9], (mean: 135, days: 1));
      expect(report.hourlyAverages[10], (mean: null, days: 0));
    },
  );

  test('90-day report counts coverage, repeated bands and dated context', () {
    final end = DateTime(2026, 12, 1, 12);
    final first = DateTime(2026, 11, 20);
    final readings = [
      for (var day = 0; day < 5; day++)
        for (var minute = 0; minute <= 180; minute += 5)
          GlucoseReading(
            DateTime(2026, 11, 20 + day, 0, minute),
            day < 3 ? 230 : 140,
          ),
      GlucoseReading(DateTime(2026, 11, 26, 4), 240),
      GlucoseReading(DateTime(2026, 11, 26, 4, 30), 240),
      GlucoseReading(DateTime(2026, 11, 29, 21), 65),
    ];
    final meal = CareEvent(
      id: 'meal',
      at: first.subtract(const Duration(hours: 2)),
      kind: 'meal',
      label: 'Pasta',
      carbs: 55,
      estimated: true,
    );
    final pen = TherapyProfile(
      id: 'a',
      effectiveAt: first,
      method: 'pen',
      insulin: 'Penna A',
    );
    final pump = TherapyProfile(
      id: 'b',
      effectiveAt: DateTime(2026, 11, 22, 1),
      method: 'pump',
      insulin: 'Infusore B',
    );

    final report = analyzeCareReport(
      end: end,
      readings: readings,
      events: [meal],
      profiles: [pen, pump],
      source: 'Test',
      simulated: true,
      low: 70,
      high: 180,
    );

    expect(report.days, hasLength(90));
    expect(report.days.first.date, DateTime(2026, 9, 3));
    expect(report.days.last.possibleMinutes, 12 * 60);
    expect(report.observedMinutes, 900);
    expect(report.aboveRangePercent, 60);
    expect(report.inRangePercent, 40);
    final gapDay = report.days.firstWhere(
      (day) => day.date.day == 26 && day.date.month == 11,
    );
    expect(gapDay.bands[1].readingCount, 2);
    expect(gapDay.bands[1].observedMinutes, 0);
    expect(gapDay.bands[1].mean, isNull);
    final pattern = report.patterns.single;
    expect(pattern.high, isTrue);
    expect(pattern.hour, 0);
    expect(pattern.eligibleDays, 5);
    expect(pattern.dates, [
      first,
      DateTime(2026, 11, 21),
      DateTime(2026, 11, 22),
    ]);
    expect(pattern.mealDays, 1);
    expect(pattern.therapyVersions, 2);
  });

  test(
    'empty report keeps time range and diary context without statistics',
    () {
      final event = CareEvent(
        id: 'x',
        at: DateTime(2026, 12, 1, 9),
        kind: 'glucose',
        label: 'Manuale',
        manualMgDl: 110,
      );
      final report = analyzeCareReport(
        end: DateTime(2026, 12, 1, 10),
        readings: const [],
        events: [event],
        profiles: const [],
        source: 'Nessun sensore',
        simulated: false,
        low: 70,
        high: 180,
      );
      expect(report.days.last.events.single.manualMgDl, 110);
      expect(report.observedMinutes, 0);
      expect(report.inRangePercent, isNull);
      expect(report.patterns, isEmpty);
    },
  );
}
