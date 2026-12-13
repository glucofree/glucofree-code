import 'package:insulink/src/analysis/weekly/stats_week.dart';
import 'package:insulink/src/analysis/weekly/weekly_glucose.dart';
import 'package:insulink/src/analysis/weekly/weekly_sources.dart';
import 'package:insulink/src/nutrition/meal/meal.dart';

/// The key figures of one week. A figure the phone holds no data for in that
/// week is null, so the page can leave it out instead of showing a zero that
/// was never measured.
class WeeklyFigures {
  WeeklyFigures(this.week, this._sources);

  final StatsWeek week;
  final WeeklySources _sources;

  late final List<Meal> _weekMeals = [
    for (final meal in _sources.meals)
      if (week.contains(meal.time)) meal,
  ];

  late final WeeklyGlucose? glucose = WeeklyGlucose.of(
    _sources.readings(week),
    _sources.glucose,
    _sources.events(week).where(_isLow).length,
  );

  /// The insulin the user dosed, from the meal log (pump boluses included),
  /// or null without a meal logged that week.
  double? get bolus => _weekMeals.isEmpty
      ? null
      : _weekMeals.fold<double>(0, (sum, meal) => sum + meal.bolus);

  /// The basal the pod delivered, or null without a pump ledger for the week.
  double? get basal {
    final hours = _sources.basalHours.where((hour) => week.contains(hour.hour));
    if (hours.isEmpty) {
      return null;
    }
    return hours.fold<double>(0, (sum, hour) => sum + hour.units);
  }

  /// Bolus and basal together, or null when neither is known.
  double? get totalInsulin {
    if (bolus == null && basal == null) {
      return null;
    }
    return (bolus ?? 0) + (basal ?? 0);
  }

  /// Carbohydrates logged, in grams, or null without a meal logged that week.
  double? get carbs => _weekMeals.isEmpty
      ? null
      : _weekMeals.fold<double>(0, (sum, meal) => sum + meal.carbs);

  /// Mean steps over the days that counted any.
  int? get stepsPerDay => _dailyMean([
    for (final day in _sources.activity)
      if (week.containsDateKey(day.dateKey) && day.steps > 0) day.steps,
  ]);

  /// Mean sleep in minutes over the nights that recorded any.
  int? get sleepPerNight => _dailyMean([
    for (final day in _sources.health)
      if (week.containsDateKey(day.dateKey) && (day.sleepMinutes ?? 0) > 0)
        day.sleepMinutes!,
  ]);

  int get trainings => _sources.trainingStarts.where(week.contains).length;

  /// Whether anything at all was recorded this week.
  bool get isEmpty =>
      glucose == null &&
      totalInsulin == null &&
      _weekMeals.isEmpty &&
      stepsPerDay == null &&
      sleepPerNight == null &&
      trainings == 0;

  /// A low alarm of either level, counted like the analysis events tab does.
  bool _isLow(String eventType) => eventType.startsWith('glucose_low');

  int? _dailyMean(List<int> perDay) {
    if (perDay.isEmpty) {
      return null;
    }
    return (perDay.reduce((sum, value) => sum + value) / perDay.length).round();
  }
}
