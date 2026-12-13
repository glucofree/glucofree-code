import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:insulink/src/profile/bolus/factor_schedule.dart';
import 'package:insulink/src/profile/bolus/factor_schedule_setting.dart';

/// User-tunable bolus-calculator settings. Two linear factors drive the
/// suggested dose, each a time-of-day [FactorSchedule] (one value per hour, like
/// the basal profile, see `docs/FACTOR_SCHEDULE.md`):
///   * [correctionSchedule]: mg/dL of glucose lowered per 1 unit of insulin
///     (insulin-sensitivity factor). Default 35 mg/dL per unit.
///   * [carbSchedule]: grams of carbohydrate covered per 1 unit of insulin
///     (carb ratio). Default 15 g per unit.
///
/// Plus two safety/behaviour limits:
///   * [maxBolus] — the largest dose the injection sheet accepts, so a slipped
///     decimal point can't be logged. Default 10 units.
///   * [insulinDurationH] — how long a bolus keeps acting, driving the active
///     insulin (IOB) readout. Default 3 hours.
///
/// Provided above the page tree (see `main.dart`) so the injection sheet and
/// profile page can observe it; persisted in secure storage.
class ProfileBolusState extends ChangeNotifier {
  static const _kMaxBolus = 'bolus_max';
  static const _kInsulinDuration = 'bolus_insulin_duration_h';

  // Defaults — mirror the factors requested for the calculator.
  static const defCorrection = 35; // mg/dL per unit
  static const defCarb = 15; // g per unit
  static const defMaxBolus = 10; // units
  static const defInsulinDuration = 3; // hours

  /// Allowed adjustment range + step for the sliders.
  static const minCorrection = 10;
  static const maxCorrection = 100;
  static const correctionStep = 5;

  static const minCarb = 5;
  static const maxCarb = 30;
  static const carbStep = 1;

  static const minMaxBolus = 1;
  static const maxMaxBolus = 50;
  static const maxBolusStep = 1;

  static const minInsulinDuration = 2;
  static const maxInsulinDuration = 8;
  static const insulinDurationStep = 1;

  FactorSchedule _correctionSchedule;
  FactorSchedule _carbSchedule;
  int _maxBolus;
  int _insulinDurationH;

  ProfileBolusState({
    required this._correctionSchedule,
    required this._carbSchedule,
    required this._maxBolus,
    required this._insulinDurationH,
  });

  FactorSchedule get correctionSchedule => _correctionSchedule;

  FactorSchedule get carbSchedule => _carbSchedule;

  /// mg/dL one unit lowers at [moment]'s hour of day.
  int correctionFactorAt(DateTime moment) => _correctionSchedule.at(moment);

  /// Grams one unit covers at [moment]'s hour of day.
  int carbFactorAt(DateTime moment) => _carbSchedule.at(moment);

  /// Upper bound for a single logged bolus, in units.
  int get maxBolus => _maxBolus;

  /// How many hours a bolus stays active, as a [Duration] for the active-insulin
  /// calculation.
  Duration get insulinDuration => Duration(hours: _insulinDurationH);

  int get insulinDurationH => _insulinDurationH;

  static const _storage = FlutterSecureStorage();

  Future<void> setCorrectionSchedule(FactorSchedule schedule) async {
    final bounded = schedule.clamped(minCorrection, maxCorrection);
    if (bounded == _correctionSchedule) {
      return;
    }
    _correctionSchedule = bounded;
    notifyListeners();
    await _writeSchedule(FactorScheduleSetting.correction, bounded);
  }

  Future<void> setCarbSchedule(FactorSchedule schedule) async {
    final bounded = schedule.clamped(minCarb, maxCarb);
    if (bounded == _carbSchedule) {
      return;
    }
    _carbSchedule = bounded;
    notifyListeners();
    await _writeSchedule(FactorScheduleSetting.carb, bounded);
  }

  Future<void> _writeSchedule(
    FactorScheduleSetting setting,
    FactorSchedule schedule,
  ) async {
    for (final entry in setting.entries(schedule).entries) {
      await _storage.write(key: entry.key, value: entry.value);
    }
  }

  Future<void> setMaxBolus(int v) async {
    v = v.clamp(minMaxBolus, maxMaxBolus);
    if (v == _maxBolus) {
      return;
    }
    _maxBolus = v;
    notifyListeners();
    await _storage.write(key: _kMaxBolus, value: '$v');
  }

  Future<void> setInsulinDurationH(int v) async {
    v = v.clamp(minInsulinDuration, maxInsulinDuration);
    if (v == _insulinDurationH) {
      return;
    }
    _insulinDurationH = v;
    notifyListeners();
    await _storage.write(key: _kInsulinDuration, value: '$v');
  }

  /// Suggested bolus (units) for [carbs] g of carbohydrate at the current
  /// [glucoseMgdl], correcting toward [targetMgdl], less the [iobUnits] of
  /// insulin still active from earlier boluses (see [ActiveInsulin]). Both
  /// factors are the ones in force at [at], now when left out.
  ///
  /// [iobUnits] is REQUIRED rather than defaulting to 0 on purpose: a caller that
  /// forgets it would silently get the old stacking-prone dose, and there are
  /// only two call sites (the injection sheet and the predictive high advisory) —
  /// both of which must agree on the number they show.
  ///
  /// [cobGrams] (see `CarbsOnBoard`) may default to 0: leaving it out only keeps
  /// the full negative correction, which is the cautious direction.
  double suggestedBolus({
    required double carbs,
    required int glucoseMgdl,
    required int targetMgdl,
    required double iobUnits,
    double cobGrams = 0,
    DateTime? at,
  }) {
    final moment = at ?? DateTime.now();
    final carbFactor = carbFactorAt(moment);
    final meal = carbs / carbFactor;
    final correction = (glucoseMgdl - targetMgdl) / correctionFactorAt(moment);
    final suggestion = correction > 0
        ? meal + _correctionAfterIob(correction, iobUnits)
        : meal +
              _lowCorrectionAfterCob(
                correction,
                cobGrams / carbFactor,
                iobUnits,
              );
    return suggestion > 0 ? suggestion : 0;
  }

  /// [correction] with the active insulin taken off it.
  ///
  /// Active insulin is already working on the CURRENT glucose, so laying a second
  /// full correction on top of it is the classic stacking hypo — hence the
  /// subtraction. It never goes below zero, and it never touches the meal part of
  /// the dose: those carbs are new and still need covering, so letting residual
  /// insulin swallow a meal bolus would only trade a hypo for a spike.
  ///
  /// Only for a POSITIVE correction; under target see [_lowCorrectionAfterCob].
  double _correctionAfterIob(double correction, double iobUnits) {
    final remaining = correction - iobUnits;
    return remaining > 0 ? remaining : 0;
  }

  /// A NEGATIVE [correction] (glucose under target) with the carbs already on
  /// their way up taken off it.
  ///
  /// Under target the correction reduces the meal dose — a real "you are low,
  /// take less". But it used to be charged in FULL on every meal logged while
  /// low: the carbs eaten to treat the low were still being absorbed, yet the
  /// next meal lost the whole deficit again, so repeated meals in one low got
  /// almost no insulin. Only carbs NOT already covered by active insulin count
  /// ([cobUnits], the carbs on board as units, minus [iobUnits], never below
  /// 0), so a meal that was fully bolused before the low lifts nothing. It never
  /// turns positive: pending carbs can cancel the low, never add a correction
  /// on top.
  double _lowCorrectionAfterCob(
    double correction,
    double cobUnits,
    double iobUnits,
  ) {
    final uncoveredCarbs = cobUnits - iobUnits;
    final lifted = correction + (uncoveredCarbs > 0 ? uncoveredCarbs : 0);
    return lifted < 0 ? lifted : 0;
  }

  /// Grams of fast carbs to raise [glucoseMgdl] up to [targetMgdl]. Derived from
  /// the same two factors in force at [at] (now when left out): 1 unit covers
  /// the carb factor's grams AND lowers glucose by the correction factor, so
  /// those grams raise glucose by about that much. One-sided (0 at/above
  /// target).
  double suggestedRescueCarbs({
    required int glucoseMgdl,
    required int targetMgdl,
    DateTime? at,
  }) {
    final moment = at ?? DateTime.now();
    final rise = targetMgdl - glucoseMgdl;
    final grams = rise * carbFactorAt(moment) / correctionFactorAt(moment);
    return grams > 0 ? grams : 0;
  }

  // ---- Persistence ----

  static int _readInt(String? raw, int fallback) =>
      raw == null ? fallback : (int.tryParse(raw) ?? fallback);

  /// Read all persisted settings (defaults applied per field), held to the
  /// same bounds the editors allow. The values also arrive from the account,
  /// and a correction factor of 1 or a maximum bolus of 500 must not reach the
  /// calculator or the automation just because they were stored.
  static Future<ProfileBolusState> load() async {
    final all = await _storage.readAll();
    return ProfileBolusState(
      correctionSchedule: FactorScheduleSetting.correction.read(all),
      carbSchedule: FactorScheduleSetting.carb.read(all),
      maxBolus: _readInt(
        all[_kMaxBolus],
        defMaxBolus,
      ).clamp(minMaxBolus, maxMaxBolus),
      insulinDurationH: _readInt(
        all[_kInsulinDuration],
        defInsulinDuration,
      ).clamp(minInsulinDuration, maxInsulinDuration),
    );
  }
}
