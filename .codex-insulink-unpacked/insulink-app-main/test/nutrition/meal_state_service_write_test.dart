import 'package:flutter_test/flutter_test.dart';
import 'package:insulink/src/nutrition/meal/meal.dart';
import 'package:insulink/src/nutrition/meal/meal_state.dart';
import 'package:insulink/src/nutrition/meal/meal_store.dart';
import 'package:insulink/src/nutrition/nutrition_sync.dart';

import '../support/secure_storage_mock.dart';

/// The service isolate appends to the stored meal log on its own (a bolus from
/// a notification, a split bolus part). The UI's [MealState] saves its whole
/// list on every change, so a change made before it reloaded used to write
/// over what the service had just logged.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(installSecureStorageMock);
  tearDown(NutritionSync.cancelPending);

  Meal mealAt(int minute) => Meal(
    time: DateTime(2026, 11, 29, 12, minute),
    carbs: 0,
    glucoseMgdl: 150,
    bolus: 1,
    entries: const [],
  );

  Future<MealState> stateBehindAServiceWrite() async {
    const store = MealStore();
    await store.saveMeals([mealAt(0)]);
    final state = await MealState.load();
    await store.saveMeals([mealAt(0), mealAt(15)]);
    return state;
  }

  test('a meal logged in the UI keeps the one the service logged', () async {
    final state = await stateBehindAServiceWrite();
    await state.addMeal(mealAt(30));
    final stored = await const MealStore().loadMeals();
    expect(stored.map((meal) => meal.time.minute), [0, 15, 30]);
  });

  test('an edit keeps the meal the service logged', () async {
    final state = await stateBehindAServiceWrite();
    await state.updateMeal(mealAt(0), mealAt(0).copyWith(carbs: 20));
    final stored = await const MealStore().loadMeals();
    expect(stored.map((meal) => meal.time.minute), [0, 15]);
  });
}
