import 'package:insulink/src/analysis/averages/glucose_summary.dart';
import 'package:insulink/src/analysis/ranges/glucose_band.dart';
import 'package:insulink/src/profile/glucose/profile_glucose_state.dart';
import 'package:insulink/src/theme/glucose_colors.dart';

/// The glucose side of one week: the coarse time in range split and the key
/// figures, as plain numbers so two weeks can be compared.
///
/// Nothing is computed here that the analysis tabs do not already compute: the
/// split comes from [TimeInRangeBands] and the figures from [GlucoseSummary],
/// so the weekly page and the analysis tabs cannot disagree on a definition.
class WeeklyGlucose {
  WeeklyGlucose._({
    required this.inRange,
    required this.below,
    required this.above,
    required this.mean,
    required this.gmi,
    required this.cv,
    required this.lows,
  });

  /// The figures over [values] (mg/dL), or null for a week without readings.
  /// [lows] is the number of low alarms logged in that week.
  static WeeklyGlucose? of(
    List<int> values,
    ProfileGlucoseState glucose,
    int lows,
  ) {
    if (values.isEmpty) {
      return null;
    }
    final bands = TimeInRangeBands(
      values: values,
      glucose: glucose,
      colors: GlucoseColors.standard,
      coarse: true,
    ).build();
    final summary = GlucoseSummary(values, glucose);
    return WeeklyGlucose._(
      above: bands[0].fraction * 100,
      inRange: bands[1].fraction * 100,
      below: bands[2].fraction * 100,
      mean: summary.mean,
      gmi: summary.gmi,
      cv: summary.cv,
      lows: lows,
    );
  }

  /// Shares of the readings in percent.
  final double inRange;
  final double below;
  final double above;

  /// The mean in mg/dL.
  final double mean;

  /// Glucose management indicator and coefficient of variation, in percent.
  final double gmi;
  final double cv;

  final int lows;
}
