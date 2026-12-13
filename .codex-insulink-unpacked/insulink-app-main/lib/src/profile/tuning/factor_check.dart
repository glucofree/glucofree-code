import 'package:insulink/src/profile/bolus/profile_bolus_state.dart';
import 'package:insulink/src/profile/tuning/day_block.dart';
import 'package:insulink/src/profile/tuning/factor_suggestion.dart';
import 'package:insulink/src/profile/tuning/settled_factors.dart';
import 'package:insulink/src/profile/tuning/tuning_dose.dart';
import 'package:insulink/src/profile/tuning/tuning_model.dart';
import 'package:insulink/src/profile/tuning/tuning_sources.dart';

/// One proposed bolus setting, for the whole day ([period] null) or for one
/// stretch of it.
class FactorProposal {
  const FactorProposal({
    required this.setting,
    required this.suggestion,
    this.period,
  });

  /// `correction`, `carb` or `duration`, as in the bolus settings' keys.
  final String setting;
  final FactorSuggestion suggestion;
  final DayBlock? period;

  /// Unique per row, for the card's bookkeeping.
  String get id => '$setting.${period?.name ?? 'day'}';
}

/// The bolus analysis over [sources], per stretch of the day.
///
/// The correction factor and the carbohydrate factor are time-of-day schedules
/// (`docs/FACTOR_SCHEDULE.md`), so each [DayBlock] is solved on its own: only
/// the windows whose dose fell inside it, measured against the schedule's
/// average over its hours. A factor no stretch has enough windows for falls
/// back to the whole day, which is what the analysis offered before. The
/// insulin duration is one setting for the whole day and is solved over all
/// windows.
///
/// Shared by the factor card and the weekly check in the service isolate.
class FactorCheck {
  FactorCheck({required this.sources, required this.bolus});

  final TuningSources sources;
  final ProfileBolusState bolus;

  static const _dayFactors = ['correction', 'carb'];

  /// The windows per insulin duration. Building them walks the whole month, and
  /// every stretch asks for the same ones.
  final Map<int, List<TuningDose>> _windows = {};

  /// Every proposal the data supports, changed or not.
  List<FactorProposal> proposals() {
    final wholeDay = _solve(null);
    return [
      for (final setting in _dayFactors) ..._byPeriod(setting, wholeDay),
      if (wholeDay['duration'] case final duration?)
        FactorProposal(setting: 'duration', suggestion: duration),
    ];
  }

  /// The stretches that answered for [setting], or the whole day when none did.
  List<FactorProposal> _byPeriod(
    String setting,
    Map<String, FactorSuggestion> wholeDay,
  ) {
    final periods = [
      for (final period in DayBlock.values)
        if (_solve(period)[setting] case final suggestion?)
          FactorProposal(
            setting: setting,
            suggestion: suggestion,
            period: period,
          ),
    ];
    if (periods.isNotEmpty) {
      return periods;
    }
    final day = wholeDay[setting];
    return [if (day != null) FactorProposal(setting: setting, suggestion: day)];
  }

  /// [SettledFactors] over the windows of [period] (all of them when null),
  /// against the schedules' average over its hours.
  Map<String, FactorSuggestion> _solve(DayBlock? period) {
    final hours = period?.hours;
    return SettledFactors(
      windowsFor: (durationH) => _windowsIn(period, durationH),
      correctionFactor: hours == null
          ? bolus.correctionSchedule.average
          : bolus.correctionSchedule.averageOver(hours),
      carbFactor: hours == null
          ? bolus.carbSchedule.average
          : bolus.carbSchedule.averageOver(hours),
      insulinDurationH: bolus.insulinDurationH,
    ).solve();
  }

  List<TuningDose> _windowsIn(DayBlock? period, int durationH) {
    final all = _windows.putIfAbsent(durationH, () => _find(durationH));
    if (period == null) {
      return all;
    }
    return [
      for (final dose in all)
        if (period.contains(dose.at)) dose,
    ];
  }

  List<TuningDose> _find(int durationH) {
    return TuningDoseFinder(
      model: TuningModel(insulinDuration: Duration(hours: durationH)),
    ).find(
      from: sources.from,
      to: sources.now,
      meals: sources.meals,
      glucoseAt: sources.glucoseAt,
      automationExcessAt: sources.automationExcessAt,
    );
  }
}
