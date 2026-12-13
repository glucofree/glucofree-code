import 'package:flutter_test/flutter_test.dart';
import 'package:insulink/src/nutrition/meal/meal.dart';
import 'package:insulink/src/nutrition/meal/meal_state.dart';
import 'package:insulink/src/nutrition/meal/meal_store.dart';
import 'package:insulink/src/nutrition/nutrition_sync.dart';

import '../support/http_mock.dart';
import '../support/secure_storage_mock.dart';

/// The account replaces only the meals a push names, so a deleted meal reaches
/// it only as an explicit removed log key, even the oldest or the last one.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    installSecureStorageMock()['authentication_token'] = 'token';
    NutritionSync.cancelPending();
  });
  tearDown(NutritionSync.cancelPending);

  Meal mealAt(int minute) => Meal(
    time: DateTime(2026, 11, 29, 12, minute),
    carbs: 0,
    glucoseMgdl: 150,
    bolus: 1,
    entries: const [],
  );

  Future<FakeHttp> deleteTheOnlyMealAndPush() async {
    await const MealStore().saveMeals([mealAt(0)]);
    final state = await MealState.load();
    final http = FakeHttp({
      '/nutrition/meals/sync/': {'success': true},
    });
    await http.run(() async {
      await state.removeMeal(mealAt(0));
      await Future<void>.delayed(const Duration(milliseconds: 3200));
    });
    return http;
  }

  test('the push names the deleted meal', () async {
    final http = await deleteTheOnlyMealAndPush();
    final body = http.lastTo('/nutrition/meals/sync/')!;
    expect(body['meals'], isEmpty);
    expect(body['removed'], [mealAt(0).logKey]);
  });

  test('an accepted push forgets the removed key', () async {
    await deleteTheOnlyMealAndPush();
    expect(await const MealStore().loadRemovedKeys(), isEmpty);
  });

  test('a pull does not bring back an unconfirmed deletion', () async {
    await const MealStore().changeRemovedKeys(removed: [mealAt(0).logKey]);
    final http = FakeHttp({
      '/nutrition/meals/find/': {
        'success': true,
        'meals': [mealAt(0).toJson(), mealAt(15).toJson()],
      },
    });
    await http.run(() => NutritionSync().pull(null));
    final kept = await const MealStore().loadMeals();
    expect(kept.map((meal) => meal.logKey), [mealAt(15).logKey]);
  });

  test('the store keeps only the newest meals', () async {
    await const MealStore().saveMeals([
      for (var minute = 0; minute < MealStore.cap + 5; minute++) mealAt(minute),
    ]);
    final kept = await const MealStore().loadMeals();
    expect(kept.length, MealStore.cap);
    expect(kept.first.logKey, mealAt(5).logKey);
  });
}
