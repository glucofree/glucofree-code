// SPDX-License-Identifier: GPL-3.0-only

import 'package:cgm_app/glucose.dart';
import 'package:cgm_app/trend_chart.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('keeps the graph at 400 and announces an above-range reading', (
    tester,
  ) async {
    final start = DateTime(2026, 12, 2, 9);
    Future<void> check(
      GlucoseUnit unit,
      int reading,
      String top,
      String maximum,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TrendChart(
              readings: [
                GlucoseReading(start, 110),
                GlucoseReading(start.add(const Duration(minutes: 5)), reading),
              ],
              start: start,
              duration: const Duration(hours: 3),
              unit: unit,
              low: 70,
              high: 180,
              showTarget: true,
            ),
          ),
        ),
      );
      expect(
        find.bySemanticsLabel(
          RegExp(
            'Scala fino a $top ${unit.label}.*massimo $maximum ${unit.label}',
          ),
        ),
        findsOneWidget,
      );
      final canvas = find.descendant(
        of: find.byType(TrendChart),
        matching: find.byType(CustomPaint),
      );
      expect(
        canvas,
        paintsExactlyCountTimes(#drawCircle, 1),
      ); // Only the latest-reading ring; samples are joined by the line.
      expect(canvas, paintsExactlyCountTimes(#drawPath, 1));
      expect(tester.takeException(), isNull);
    }

    await check(GlucoseUnit.mgDl, 160, '400', '160');
    await check(GlucoseUnit.mgDl, 401, '400', '>400');
    await check(GlucoseUnit.mmolL, 401, '22,2', '>22,2');
  });
}
