import 'package:flutter_test/flutter_test.dart';
import 'package:insulink/src/nutrition/meal/meal.dart';
import 'package:insulink/src/nutrition/meal/meal_store.dart';
import 'package:insulink/src/nutrition/nutrition_sync.dart';
import 'package:insulink/src/request/sync_ledger.dart';

import '../support/http_mock.dart';
import '../support/secure_storage_mock.dart';

/// A pull while the meal log holds a change the account has not confirmed yet
/// merges the two copies. The account still has the meal as it was first pushed;
/// the phone has it edited since (the bolus the pod confirmed afterwards). The
/// merge has to recognise both as the same meal, or it keeps both and pushes
/// the doubled log back up.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    installSecureStorageMock()['authentication_token'] = 'token';
    NutritionSync.cancelPending();
  });
  tearDown(NutritionSync.cancelPending);

  final logged = Meal(
    time: DateTime.fromMillisecondsSinceEpoch(1795950000000),
    carbs: 60,
    glucoseMgdl: 140,
    bolus: 0,
    entries: const [],
  );
  final dosed = logged.copyWith(bolus: 4.5);

  Future<List<Meal>> pullWithUnconfirmedEdit() async {
    const store = MealStore();
    await store.saveMeals([dosed]);
    await const SyncLedger().mark('nutrition.meals');
    final http = FakeHttp({
      '/nutrition/meals/find/': {
        'success': true,
        'meals': [logged.toJson()],
      },
    });
    await http.run(() => NutritionSync().pull(null));
    return store.loadMeals();
  }

  test('an edited meal is kept once, not next to its older copy', () async {
    final meals = await pullWithUnconfirmedEdit();
    expect(meals, hasLength(1));
  });

  test('the local edit wins over the account copy', () async {
    final meals = await pullWithUnconfirmedEdit();
    expect(meals.single.bolus, 4.5);
  });
}
