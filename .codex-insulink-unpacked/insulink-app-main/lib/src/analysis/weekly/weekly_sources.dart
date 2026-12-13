import 'package:insulink/src/google_health/google_health_models.dart';
import 'package:insulink/src/nutrition/meal/meal.dart';
import 'package:insulink/src/profile/glucose/profile_glucose_state.dart';
import 'package:insulink/src/pump/pod_store.dart';
import 'package:insulink/src/sport/sport_models.dart';
import 'package:insulink/src/analysis/weekly/stats_week.dart';

/// Everything a weekly review is computed from, as this phone holds it.
///
/// Glucose and the event log are asked for per week, because the archive is
/// read by range; the rest are whole local logs that [WeeklyFigures] filters
/// itself. Each log is optional, so the service isolate can build the glucose
/// line from the CGM store alone.
class WeeklySources {
  const WeeklySources({
    required this.glucose,
    required this.readings,
    required this.events,
    this.meals = const [],
    this.basalHours = const [],
    this.activity = const [],
    this.health = const [],
    this.trainingStarts = const [],
  });

  /// The user's target range and unit.
  final ProfileGlucoseState glucose;

  /// The archived readings (mg/dL) of a week.
  final List<int> Function(StatsWeek week) readings;

  /// The event types logged in a week (`glucose_low`, `signal_loss`, ...).
  final List<String> Function(StatsWeek week) events;

  final List<Meal> meals;

  /// The pod's hourly basal ledger; empty without a pump.
  final List<PodBasalHour> basalHours;

  /// Daily steps.
  final List<DailyActivity> activity;

  /// Daily sleep, from Google Health.
  final List<GoogleHealthDay> health;

  /// When each training (cardio or strength) started.
  final List<DateTime> trainingStarts;
}
