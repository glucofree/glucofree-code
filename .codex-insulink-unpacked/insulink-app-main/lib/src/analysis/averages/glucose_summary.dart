import 'dart:math' as math;

import '../../profile/glucose/profile_glucose_state.dart';
import '../../sport/sport_format.dart';

/// One computed summary statistic, formatted for display as a tile.
class GlucoseStat {
  const GlucoseStat(this.labelKey, this.value, this.unit);
  final String labelKey;
  final String value;
  final String unit;
}

/// Computes the summary glucose statistics (average, GMI, CV, SD, extremes)
/// over a set of mg/dL [values], formatted in the user's display unit. UI-free
/// so the maths stays testable.
class GlucoseSummary {
  GlucoseSummary(this.values, this.glucose);

  final List<int> values;
  final ProfileGlucoseState glucose;

  /// The six stat tiles in display order. [values] must not be empty.
  List<GlucoseStat> build() {
    final unit = glucose.unit.label;
    return [
      GlucoseStat('analysis.avg.mean', glucose.format(mean.round()), unit),
      GlucoseStat('analysis.avg.gmi', sportDecimal(gmi, 1), '%'),
      GlucoseStat('analysis.avg.cv', sportDecimal(cv, 1), '%'),
      GlucoseStat(
        'analysis.avg.sd',
        glucose.format(standardDeviation.round()),
        unit,
      ),
      GlucoseStat(
        'analysis.avg.max',
        glucose.format(values.reduce(math.max)),
        unit,
      ),
      GlucoseStat(
        'analysis.avg.min',
        glucose.format(values.reduce(math.min)),
        unit,
      ),
    ];
  }

  /// The mean in mg/dL. [values] must not be empty.
  double get mean => values.reduce((sum, value) => sum + value) / values.length;

  double get standardDeviation => math.sqrt(_variance(mean));

  /// Coefficient of variation in percent.
  double get cv => mean == 0 ? 0.0 : standardDeviation / mean * 100;

  /// Standard CGM GMI formula (estimated A1c), always a percentage.
  double get gmi => 3.31 + 0.02392 * mean;

  double _variance(double mean) =>
      values.fold<double>(0, (sum, value) => sum + math.pow(value - mean, 2)) /
      values.length;
}
