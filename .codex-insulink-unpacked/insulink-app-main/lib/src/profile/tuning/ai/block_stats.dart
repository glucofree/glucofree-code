import 'package:insulink/src/nutrition/meal/meal.dart';
import 'package:insulink/src/profile/tuning/day_block.dart';
import 'package:insulink/src/profile/tuning/tuning_dose.dart';
import 'package:insulink/src/profile/tuning/tuning_sources.dart';

/// What glucose did in one stretch of the day over the analysis window, as
/// the AI suggestion request sends it (`docs/AI_SUGGESTIONS.md`). Plain
/// counts and means, so the model reasons over the same numbers the
/// deterministic suggestions came from rather than over raw readings.
class BlockStats {
  BlockStats({
    required this.period,
    required this.sources,
    required this.doses,
  });

  static const lowMgdl = 70;
  static const highMgdl = 180;
  static const postMealWindow = Duration(hours: 2);

  final DayBlock period;
  final TuningSources sources;

  /// The dose windows of the whole analysis, for the correction outcomes.
  final List<TuningDose> doses;

  late final List<int> _readings = [
    for (final entry in sources.archive.entries)
      if (period.contains(_minute(entry.key))) entry.value,
  ];

  DateTime _minute(int epochMinute) => DateTime.fromMillisecondsSinceEpoch(
    epochMinute * Duration.millisecondsPerMinute,
  );

  Map<String, Object?> toJson() => {
    'mean_mgdl': _mean(_readings.map((value) => value.toDouble())),
    'tir': _share((value) => value >= lowMgdl && value <= highMgdl),
    'tbr': _share((value) => value < lowMgdl),
    'tar': _share((value) => value > highMgdl),
    'lows': _lowEpisodes(),
    'post_meal_rise_mgdl': _mean(_postMealRises()),
    'corrections': _corrections(),
    'samples': {
      'readings': _readings.length,
      'meals': _meals().length,
      'corrections': _correctionDoses().length,
    },
  };

  /// Percent of readings matching [test], one decimal, or null without any.
  double? _share(bool Function(int value) test) {
    if (_readings.isEmpty) {
      return null;
    }
    final percent = _readings.where(test).length * 100 / _readings.length;
    return (percent * 10).round() / 10;
  }

  /// Dips below [lowMgdl], counted where the reading before was not low.
  int _lowEpisodes() {
    var episodes = 0;
    var previousLow = false;
    for (final value in _readings) {
      final low = value < lowMgdl;
      if (low && !previousLow) {
        episodes++;
      }
      previousLow = low;
    }
    return episodes;
  }

  Iterable<Meal> _meals() => sources.meals.where(
    (meal) => meal.carbs > 0 && period.contains(meal.time),
  );

  /// Highest reading within [postMealWindow] after each meal, less the reading
  /// at the meal.
  Iterable<double> _postMealRises() sync* {
    for (final meal in _meals()) {
      final start = sources.glucoseAt(meal.time);
      final peak = _peakAfter(meal.time);
      if (start != null && peak != null) {
        yield (peak - start).toDouble();
      }
    }
  }

  int? _peakAfter(DateTime moment) {
    final from =
        moment.millisecondsSinceEpoch ~/ Duration.millisecondsPerMinute;
    final to = from + postMealWindow.inMinutes;
    final window = sources.archive.entries.where(
      (entry) => entry.key > from && entry.key <= to,
    );
    return window.isEmpty
        ? null
        : window
              .map((entry) => entry.value)
              .reduce((high, value) => value > high ? value : high);
  }

  List<TuningDose> _correctionDoses() => [
    for (final dose in doses)
      if (dose.isCorrection && period.contains(dose.at)) dose,
  ];

  Map<String, Object?> _corrections() {
    final drops = [
      for (final dose in _correctionDoses())
        if (dose.insulinActing > 0)
          (dose.startMgdl - dose.endMgdl) / dose.insulinActing,
    ];
    return {'count': drops.length, 'mean_drop_per_unit_mgdl': _mean(drops)};
  }

  double? _mean(Iterable<double> values) {
    if (values.isEmpty) {
      return null;
    }
    final mean = values.reduce((sum, value) => sum + value) / values.length;
    return (mean * 10).round() / 10;
  }
}
