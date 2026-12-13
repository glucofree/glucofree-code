import 'package:flutter_test/flutter_test.dart';
import 'package:insulink/src/profile/bolus/factor_schedule.dart';
import 'package:insulink/src/profile/bolus/factor_schedule_setting.dart';
import 'package:insulink/src/profile/bolus/profile_bolus_state.dart';

import '../../support/secure_storage_mock.dart';

/// A morning-strong carb ratio: 8 g per unit from 06:00 to 10:59, 15 g else.
FactorSchedule morningRatio() => FactorSchedule([
  for (var hour = 0; hour < 24; hour++) hour >= 6 && hour < 11 ? 8 : 15,
]);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Map<String, String> storage;

  setUp(() {
    storage = installSecureStorageMock();
  });

  group('reading what is stored', () {
    const carb = FactorScheduleSetting.carb;

    test('a single legacy value becomes a flat schedule', () {
      expect(carb.read({'bolus_carb_factor': '12'}), FactorSchedule.flat(12));
    });

    test('nothing stored is the default, flat', () {
      expect(carb.read({}), FactorSchedule.flat(ProfileBolusState.defCarb));
    });

    test('a schedule wins over the legacy average', () {
      final stored = carb.entries(morningRatio());
      expect(carb.read(stored), morningRatio());
    });

    test('a flat schedule takes a newer single value from outside', () {
      final stored = carb.entries(FactorSchedule.flat(15))
        ..['bolus_carb_factor'] = '12';
      expect(carb.read(stored), FactorSchedule.flat(12));
    });

    test('a shaped schedule is scaled to a newer single value', () {
      final stored = carb.entries(morningRatio())..['bolus_carb_factor'] = '28';
      final read = carb.read(stored);
      expect(read.values[7], lessThan(read.values[0]));
      expect(read.values[0], greaterThan(15));
    });

    test('a broken or partial schedule falls back to the single value', () {
      expect(
        carb.read({
          'bolus_carb_schedule': '[10, 11]',
          'bolus_carb_factor': '13',
        }),
        FactorSchedule.flat(13),
      );
      expect(
        carb.read({'bolus_carb_schedule': 'nope', 'bolus_carb_factor': '13'}),
        FactorSchedule.flat(13),
      );
    });

    test('every hour is held to the editor bounds', () {
      final wild = FactorSchedule.flat(15).withHour(3, 500).withHour(4, 0);
      final read = carb.read(carb.entries(wild));
      expect(read.values[3], ProfileBolusState.maxCarb);
      expect(read.values[4], ProfileBolusState.minCarb);
    });

    test('the legacy key carries the daily average', () {
      expect(carb.entries(morningRatio())['bolus_carb_factor'], '14');
    });
  });

  test('a saved schedule round-trips through storage', () async {
    final state = await ProfileBolusState.load();
    await state.setCarbSchedule(morningRatio());
    expect((await ProfileBolusState.load()).carbSchedule, morningRatio());
    expect(storage['bolus_carb_factor'], '14');
  });

  test('the calculator uses the factor of the hour it doses in', () {
    final state = ProfileBolusState(
      correctionSchedule: FactorSchedule.flat(35),
      carbSchedule: morningRatio(),
      maxBolus: 10,
      insulinDurationH: 3,
    );
    double mealDose(int hour) => state.suggestedBolus(
      carbs: 48,
      glucoseMgdl: 110,
      targetMgdl: 110,
      iobUnits: 0,
      at: DateTime(2026, 1, 1, hour, 30),
    );
    expect(mealDose(7), closeTo(6.0, 1e-9));
    expect(mealDose(19), closeTo(3.2, 1e-9));
  });

  group('adopting a suggestion keeps the shape', () {
    const correction = FactorScheduleSetting.correction;

    test('a flat schedule becomes the suggestion exactly', () {
      expect(
        correction.adopted(FactorSchedule.flat(35), 45),
        FactorSchedule.flat(45),
      );
    });

    test('a shaped schedule is scaled, only in the hours asked', () {
      final shaped = FactorSchedule.flat(40).withHour(5, 20).withHour(6, 30);
      final adopted = correction.adopted(shaped, 60, hours: [4, 5, 6]);
      expect(adopted.values[4], 80);
      expect(adopted.values[5], 40);
      expect(adopted.values[6], 60);
      expect(adopted.values[12], 40);
    });
  });
}
