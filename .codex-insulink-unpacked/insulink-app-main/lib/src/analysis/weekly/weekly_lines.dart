import 'package:flutter/widgets.dart';
import 'package:insulink/src/analysis/weekly/weekly_figure_line.dart';
import 'package:insulink/src/analysis/weekly/weekly_figures.dart';
import 'package:insulink/src/analysis/weekly/weekly_glucose.dart';
import 'package:insulink/src/localization/locales.dart';
import 'package:insulink/src/profile/glucose/profile_glucose_state.dart';
import 'package:insulink/src/sport/sport_format.dart';

/// The figures of the weekly review, grouped the way the page shows them, each
/// paired with the same figure of the week before.
class WeeklyLines {
  WeeklyLines(this.context, this.current, this.previous, this.glucose);

  final BuildContext context;
  final WeeklyFigures current;
  final WeeklyFigures previous;
  final ProfileGlucoseState glucose;

  /// Time in range, the headline figure.
  WeeklyFigureLine get inRange => _glucoseLine(
    'analysis.range.in_range',
    (week) => week.inRange,
    _percent,
    WeeklyDirection.upIsGood,
  );

  List<WeeklyFigureLine> get glucoseLines => [
    _glucoseLine('analysis.weekly.below', (week) => week.below, _percent),
    _glucoseLine('analysis.weekly.above', (week) => week.above, _percent),
    _glucoseLine('analysis.avg.mean', (week) => week.mean, _glucoseValue),
    _glucoseLine('analysis.avg.gmi', (week) => week.gmi, _decimalPercent),
    _glucoseLine('analysis.avg.cv', (week) => week.cv, _decimalPercent),
    _glucoseLine('analysis.events.count_low', (week) => week.lows, _count),
  ];

  List<WeeklyFigureLine> get insulinLines => [
    _line('analysis.weekly.total_insulin', (week) => week.totalInsulin, _units),
    if (current.basal != null)
      _line('pump.log.kind.basal', (week) => week.basal, _units),
    _line('pump.log.kind.bolus', (week) => week.bolus, _units),
    _line('nutrition.stats.carbs', (week) => week.carbs, _grams),
  ];

  List<WeeklyFigureLine> get activityLines => [
    _line(
      'analysis.weekly.steps',
      (week) => week.stepsPerDay,
      _count,
      WeeklyDirection.upIsGood,
    ),
    _line(
      'analysis.weekly.sleep',
      (week) => week.sleepPerNight,
      (minutes) => sportHoursMinutes(minutes.round()),
      WeeklyDirection.upIsGood,
    ),
    _line(
      'analysis.weekly.trainings',
      (week) => _trainedAtAll ? week.trainings : null,
      _count,
      WeeklyDirection.upIsGood,
    ),
  ];

  /// Whether either week holds a training, so a user who does not log any is
  /// not shown a row of zeros.
  bool get _trainedAtAll => current.trainings + previous.trainings > 0;

  /// A glucose figure; less is better unless [direction] says otherwise.
  WeeklyFigureLine _glucoseLine(
    String labelKey,
    num Function(WeeklyGlucose week) read,
    String Function(num value) format, [
    WeeklyDirection direction = WeeklyDirection.downIsGood,
  ]) {
    num? pick(WeeklyFigures figures) {
      final week = figures.glucose;
      return week == null ? null : read(week);
    }

    return _line(labelKey, pick, format, direction);
  }

  WeeklyFigureLine _line(
    String labelKey,
    num? Function(WeeklyFigures figures) read,
    String Function(num value) format, [
    WeeklyDirection direction = WeeklyDirection.neutral,
  ]) => WeeklyFigureLine(
    labelKey: labelKey,
    current: read(current),
    previous: previous.isEmpty ? null : read(previous),
    format: format,
    direction: direction,
  );

  String _percent(num value) => '${sportDecimal(value, 0)} %';

  String _decimalPercent(num value) => '${sportDecimal(value, 1)} %';

  String _count(num value) => sportDecimal(value, 0);

  String _grams(num value) => '${sportDecimal(value, 0)} g';

  String _glucoseValue(num mgdl) =>
      '${glucose.format(mgdl.round())} ${glucose.unit.label}';

  String _units(num units) => Locales.string(
    context,
    'injection.bolus.value',
    params: [sportDecimal(units, 1)],
  );
}
