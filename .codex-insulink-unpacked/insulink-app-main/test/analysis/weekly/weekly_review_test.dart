import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insulink/src/analysis/weekly/stats_week.dart';
import 'package:insulink/src/analysis/weekly/weekly_figures.dart';
import 'package:insulink/src/analysis/weekly/weekly_review.dart';
import 'package:insulink/src/analysis/weekly/weekly_sources.dart';
import 'package:insulink/src/base/change_chip.dart';
import 'package:insulink/src/localization/locales.dart';
import 'package:insulink/src/nutrition/meal/meal.dart';
import 'package:insulink/src/profile/glucose/profile_glucose_state.dart';
import 'package:insulink/src/theme/app_theme.dart';
import 'package:provider/provider.dart';

import '../../support/locale_pump.dart';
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

/// One widget test on purpose: [Locales] keeps global singletons (see
/// glucose_hero_test.dart).
void main() {
  testWidgets('shows the lead figure, the sections with data and the change', (
    tester,
  ) async {
    installSecureStorageMock();
    await Locales.init(['de', 'en']);
    final sources = WeeklySources(
      glucose: _glucose,
      readings: (span) => span == _week ? [100, 100, 100, 200] : [100, 200],
      events: (span) => const [],
      meals: [
        Meal(
          time: DateTime(2026, 11, 24, 12),
          carbs: 50,
          glucoseMgdl: 110,
          bolus: 5,
          entries: const [],
        ),
      ],
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<ProfileGlucoseState>.value(
        value: _glucose,
        child: MaterialApp(
          theme: AppTheme.dark,
          locale: const Locale('en'),
          localizationsDelegates: Locales.delegates,
          supportedLocales: Locales.supportedLocales,
          home: Scaffold(
            body: SingleChildScrollView(
              child: WeeklyReview(
                current: WeeklyFigures(_week, sources),
                previous: WeeklyFigures(_week.previous, sources),
              ),
            ),
          ),
        ),
      ),
    );
    await settleLocalized(tester);

    expect(find.text('75 %'), findsOneWidget);
    expect(find.text('Glucose'), findsOneWidget);
    expect(find.text('Insulin and food'), findsOneWidget);
    expect(find.text('Activity'), findsNothing);
    expect(find.text('50 g'), findsOneWidget);
    final inRangeChip = tester.widget<ChangeChip>(
      find.byType(ChangeChip).first,
    );
    expect(inRangeChip.up, isTrue);
    expect(inRangeChip.bad, isFalse);
    expect(inRangeChip.label, '25 %');
  });
}
