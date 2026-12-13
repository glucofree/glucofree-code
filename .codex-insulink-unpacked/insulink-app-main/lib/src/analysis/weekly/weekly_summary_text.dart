import 'package:insulink/src/analysis/weekly/weekly_figures.dart';
import 'package:insulink/src/localization/service_strings.dart';
import 'package:insulink/src/profile/glucose/profile_glucose_state.dart';
import 'package:insulink/src/sport/sport_format.dart';

/// The one line the weekly summary notification carries: time in range,
/// average and lows of the week, and the week before's time in range when
/// there is one to compare with. Resolved through [ServiceStrings], since it is
/// written in the service isolate.
class WeeklySummaryText {
  const WeeklySummaryText(this._strings, this._glucose);

  final ServiceStrings _strings;
  final ProfileGlucoseState _glucose;

  /// The line for [current], or null for a week without readings.
  Future<String?> body(WeeklyFigures current, WeeklyFigures previous) async {
    final week = current.glucose;
    if (week == null) {
      return null;
    }
    final summary = await _strings
        .formatAll('analysis.weekly.notification.body', [
          sportDecimal(week.inRange, 0),
          _glucose.formatWithUnit(week.mean.round()),
          week.lows,
        ]);
    final before = previous.glucose;
    if (before == null) {
      return summary;
    }
    final comparison = await _strings.format(
      'analysis.weekly.notification.before',
      sportDecimal(before.inRange, 0),
    );
    return '$summary $comparison';
  }
}
