import 'package:insulink/src/profile/bolus/factor_schedule.dart';
import 'package:insulink/src/profile/bolus/profile_bolus_state.dart';

/// Where one bolus factor's schedule is stored, and the bounds it is held to.
///
/// Two keys, on purpose. The hourly schedule lives under [scheduleKey]; the
/// single value every older reader knows (an older app on another phone, the
/// panel) keeps being written under [legacyKey] as the daily average. Reading
/// prefers the schedule, and falls back to the single value when there is no
/// schedule, which is the migration: a stored single value becomes a flat
/// schedule. A schedule whose legacy value was changed from outside since (it
/// no longer matches the daily average) takes that newer value: a flat one
/// becomes exactly it, a shaped one is scaled to average it with its shape
/// kept, so an edit made by a client that only knows the single number is not
/// silently lost. See `docs/FACTOR_SCHEDULE.md`.
class FactorScheduleSetting {
  const FactorScheduleSetting({
    required this.scheduleKey,
    required this.legacyKey,
    required this.fallback,
    required this.lowest,
    required this.highest,
    required this.step,
  });

  static const correction = FactorScheduleSetting(
    scheduleKey: 'bolus_correction_schedule',
    legacyKey: 'bolus_correction_factor',
    fallback: ProfileBolusState.defCorrection,
    lowest: ProfileBolusState.minCorrection,
    highest: ProfileBolusState.maxCorrection,
    step: ProfileBolusState.correctionStep,
  );

  static const carb = FactorScheduleSetting(
    scheduleKey: 'bolus_carb_schedule',
    legacyKey: 'bolus_carb_factor',
    fallback: ProfileBolusState.defCarb,
    lowest: ProfileBolusState.minCarb,
    highest: ProfileBolusState.maxCarb,
    step: ProfileBolusState.carbStep,
  );

  final String scheduleKey;
  final String legacyKey;
  final int fallback;
  final int lowest;
  final int highest;
  final int step;

  /// The schedule in [stored] (secure storage, read whole), held to the
  /// editor's bounds: the values also arrive from the account.
  FactorSchedule read(Map<String, String> stored) {
    final legacy = int.tryParse(stored[legacyKey] ?? '');
    final schedule = FactorSchedule.decode(stored[scheduleKey]);
    if (schedule == null ||
        (legacy != null &&
            schedule.isFlat &&
            schedule.values.first != legacy)) {
      return FactorSchedule.flat(legacy ?? fallback).clamped(lowest, highest);
    }
    if (legacy != null && schedule.average != legacy) {
      return adopted(schedule, legacy.clamp(lowest, highest));
    }
    return schedule.clamped(lowest, highest);
  }

  /// [schedule] with the stretch of the day at [hours] moved to average
  /// [target], on this factor's grid and inside its bounds.
  FactorSchedule adopted(
    FactorSchedule schedule,
    int target, {
    Iterable<int>? hours,
  }) => schedule.scaledTo(
    target,
    hours: hours ?? FactorSchedule.allHours,
    step: step,
    lowest: lowest,
    highest: highest,
  );

  /// The two stored values for [schedule]: what is written to storage and what
  /// the settings sync pushes.
  Map<String, String> entries(FactorSchedule schedule) => {
    scheduleKey: schedule.encode(),
    legacyKey: '${schedule.average}',
  };
}
