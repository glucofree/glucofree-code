import 'package:flutter_test/flutter_test.dart';
import 'package:insulink/src/analysis/weekly/stats_week.dart';
import 'package:insulink/src/analysis/weekly/weekly_figures.dart';
import 'package:insulink/src/analysis/weekly/weekly_sources.dart';
import 'package:insulink/src/google_health/google_health_models.dart';
import 'package:insulink/src/nutrition/meal/meal.dart';
import 'package:insulink/src/profile/glucose/profile_glucose_state.dart';
import 'package:insulink/src/pump/pod_store.dart';
import 'package:insulink/src/sport/sport_models.dart';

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

Meal _meal(DateTime time, {double carbs = 0, double bolus = 0}) => Meal(
  time: time,
  carbs: carbs,
  glucoseMgdl: 120,
  bolus: bolus,
  entries: const [],
);

WeeklySources _sources({
  List<int> readings = const [],
  List<String> events = const [],
  List<Meal> meals = const [],
  List<PodBasalHour> basalHours = const [],
  List<DailyActivity> activity = const [],
  List<GoogleHealthDay> health = const [],
  List<DateTime> trainingStarts = const [],
}) => WeeklySources(
  glucose: _glucose,
  readings: (span) => span == _week ? readings : const [],
  events: (span) => span == _week ? events : const [],
  meals: meals,
  basalHours: basalHours,
  activity: activity,
  health: health,
  trainingStarts: trainingStarts,
);

void main() {
  test('a week without anything recorded is empty, every figure null', () {
    final figures = WeeklyFigures(_week, _sources());
    expect(figures.isEmpty, isTrue);
    expect(figures.glucose, isNull);
    expect(figures.totalInsulin, isNull);
    expect(figures.carbs, isNull);
    expect(figures.stepsPerDay, isNull);
    expect(figures.sleepPerNight, isNull);
    expect(figures.trainings, 0);
  });

  test('glucose figures come from the shared analysis maths', () {
    final figures = WeeklyFigures(
      _week,
      _sources(
        readings: [60, 100, 100, 200],
        events: ['glucose_low', 'glucose_low_urgent', 'glucose_high'],
      ),
    );
    final glucose = figures.glucose!;
    expect(glucose.inRange, 50);
    expect(glucose.below, 25);
    expect(glucose.above, 25);
    expect(glucose.mean, 115);
    expect(glucose.gmi, closeTo(3.31 + 0.02392 * 115, 1e-9));
    expect(glucose.lows, 2);
  });

  test('meals and basal outside the week are left out', () {
    final figures = WeeklyFigures(
      _week,
      _sources(
        meals: [
          _meal(DateTime(2026, 11, 23), carbs: 40, bolus: 4),
          _meal(DateTime(2026, 11, 29, 23, 59), carbs: 20, bolus: 2),
          _meal(DateTime(2026, 11, 30), carbs: 99, bolus: 9),
          _meal(DateTime(2026, 11, 22, 23, 59), carbs: 99, bolus: 9),
        ],
        basalHours: [
          PodBasalHour(hour: DateTime(2026, 11, 24, 3), units: 0.8),
          PodBasalHour(hour: DateTime(2026, 11, 30), units: 5),
        ],
      ),
    );
    expect(figures.carbs, 60);
    expect(figures.bolus, 6);
    expect(figures.basal, 0.8);
    expect(figures.totalInsulin, closeTo(6.8, 1e-9));
  });

  test('a week without a pump ledger has no basal, only bolus', () {
    final figures = WeeklyFigures(
      _week,
      _sources(meals: [_meal(DateTime(2026, 11, 24), bolus: 3)]),
    );
    expect(figures.basal, isNull);
    expect(figures.totalInsulin, 3);
  });

  test('steps and sleep average over the days that recorded any', () {
    DailyActivity steps(String dateKey, int count) => DailyActivity(
      dateKey: dateKey,
      steps: count,
      distanceKm: 0,
      calories: 0,
    );
    final figures = WeeklyFigures(
      _week,
      _sources(
        activity: [
          steps('2026-11-23', 4000),
          steps('2026-11-24', 0),
          steps('2026-11-29', 8000),
          steps('2026-11-30', 20000),
        ],
        health: const [
          GoogleHealthDay(dateKey: '2026-11-24', sleepMinutes: 420),
          GoogleHealthDay(dateKey: '2026-11-25', sleepMinutes: 480),
          GoogleHealthDay(dateKey: '2026-11-26'),
        ],
        trainingStarts: [DateTime(2026, 11, 23, 7), DateTime(2026, 11, 30, 7)],
      ),
    );
    expect(figures.stepsPerDay, 6000);
    expect(figures.sleepPerNight, 450);
    expect(figures.trainings, 1);
    expect(figures.isEmpty, isFalse);
  });
}
