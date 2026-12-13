import 'package:insulink/src/profile/basal/basal_profile.dart';
import 'package:insulink/src/profile/basal/profile_basal_state.dart';
import 'package:insulink/src/profile/bolus/factor_schedule.dart';
import 'package:insulink/src/profile/bolus/factor_schedule_setting.dart';
import 'package:insulink/src/profile/bolus/profile_bolus_state.dart';
import 'package:insulink/src/profile/tuning/ai/ai_suggestion_check.dart';
import 'package:insulink/src/profile/tuning/day_block.dart';

/// Writes checked AI suggestions into the settings, only with a number
/// [AiSuggestionCheck] let through. One suggestion or every suggestion for a
/// profile at once ([hourlyAfter] is the preview of exactly what [adopt]
/// writes). The bolus factors scale each stretch of the day to its proposal,
/// the shape of the schedule kept (`docs/FACTOR_SCHEDULE.md`); basal scales
/// the active profile's hours of each stretch by the proposal's ratio, on the
/// pod's 0.05 U/h grid; the insulin duration takes the whole hour. The target
/// has no single number and stays with its editor.
class AiSuggestionAdopter {
  const AiSuggestionAdopter({required this.bolus, required this.basal});

  final ProfileBolusState bolus;
  final ProfileBasalState basal;

  static const adoptable = {
    'basal',
    'carb_ratio',
    'correction_factor',
    'insulin_duration',
  };

  /// The settings drawn as a 24 hour profile.
  static const hourly = {'basal', 'carb_ratio', 'correction_factor'};

  bool canAdopt(CheckedAiSuggestion checked) =>
      adoptable.contains(checked.suggestion.setting) &&
      _number(checked.proposed) != null &&
      _number(checked.current) != null;

  /// The 24 hourly values of [setting] as they are now.
  List<double> hourlyNow(String setting) => switch (setting) {
    'basal' => List.of(basal.active.rates),
    'carb_ratio' => _doubles(bolus.carbSchedule),
    _ => _doubles(bolus.correctionSchedule),
  };

  /// The 24 hourly values of [setting] once every adoptable suggestion in
  /// [all] for it is written. Whole-day suggestions go first, so a stretch
  /// suggestion refines them.
  List<double> hourlyAfter(String setting, Iterable<CheckedAiSuggestion> all) {
    final ordered = _ordered(setting, all);
    if (setting == 'basal') {
      return _basalAfter(ordered);
    }
    return _doubles(_factorAfter(setting, ordered));
  }

  Future<void> adopt(CheckedAiSuggestion checked) => adoptAll([checked]);

  /// Writes every adoptable suggestion in [all], one write per setting.
  Future<void> adoptAll(Iterable<CheckedAiSuggestion> all) async {
    final settings = {
      for (final checked in all)
        if (canAdopt(checked)) checked.suggestion.setting,
    };
    for (final setting in settings) {
      await _write(setting, _ordered(setting, all));
    }
  }

  Future<void> _write(String setting, List<CheckedAiSuggestion> ordered) async {
    switch (setting) {
      case 'carb_ratio':
        await bolus.setCarbSchedule(_factorAfter(setting, ordered));
      case 'correction_factor':
        await bolus.setCorrectionSchedule(_factorAfter(setting, ordered));
      case 'insulin_duration':
        await bolus.setInsulinDurationH(
          _number(ordered.last.proposed)!.round(),
        );
      case 'basal':
        final profile = basal.active.copy();
        final rates = _basalAfter(ordered);
        for (var hour = 0; hour < rates.length; hour++) {
          profile.setHour(hour, rates[hour]);
        }
        basal.updateProfile(basal.activeIndex, profile);
    }
  }

  List<CheckedAiSuggestion> _ordered(
    String setting,
    Iterable<CheckedAiSuggestion> all,
  ) => [
    for (final checked in all)
      if (checked.suggestion.setting == setting &&
          canAdopt(checked) &&
          _hours(checked.suggestion.block) == null)
        checked,
    for (final checked in all)
      if (checked.suggestion.setting == setting &&
          canAdopt(checked) &&
          _hours(checked.suggestion.block) != null)
        checked,
  ];

  FactorSchedule _factorAfter(
    String setting,
    List<CheckedAiSuggestion> ordered,
  ) {
    final factor = setting == 'carb_ratio'
        ? FactorScheduleSetting.carb
        : FactorScheduleSetting.correction;
    var schedule = setting == 'carb_ratio'
        ? bolus.carbSchedule
        : bolus.correctionSchedule;
    for (final checked in ordered) {
      schedule = factor.adopted(
        schedule,
        _number(checked.proposed)!.round(),
        hours: _hours(checked.suggestion.block),
      );
    }
    return schedule;
  }

  List<double> _basalAfter(List<CheckedAiSuggestion> ordered) {
    final rates = List.of(basal.active.rates);
    for (final checked in ordered) {
      final ratio = _number(checked.proposed)! / _number(checked.current)!;
      for (final hour in _hours(checked.suggestion.block) ?? _allHours) {
        final onGrid =
            (rates[hour] * ratio / BasalProfile.step).round() *
            BasalProfile.step;
        rates[hour] = onGrid.clamp(0, BasalProfile.maxRate).toDouble();
      }
    }
    return rates;
  }

  static final _allHours = List.generate(24, (hour) => hour);

  List<double> _doubles(FactorSchedule schedule) =>
      schedule.values.map((value) => value.toDouble()).toList();

  double? _number(String? text) =>
      double.tryParse((text ?? '').replaceAll(',', '.'));

  Iterable<int>? _hours(String? block) {
    for (final period in DayBlock.values) {
      if (period.name == block) {
        return period.hours;
      }
    }
    return null;
  }
}
