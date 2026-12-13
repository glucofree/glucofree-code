import 'package:flutter/foundation.dart';

import 'package:insulink/src/trash/trash_entry.dart';
import 'package:insulink/src/trash/trash_store.dart';
import '../nutrition_sync.dart';
import 'meal.dart';
import 'meal_store.dart';

/// The meal log: meals the user logged when delivering a bolus. Pattern like
/// [FoodState] — static [load], mutate → [notifyListeners] → persist. Capped
/// ([MealStore.cap]) so the stored list can't grow unbounded.
class MealState extends ChangeNotifier {
  final MealStore _store;
  final List<Meal> _meals;

  MealState(this._store, this._meals);

  static Future<MealState> load() async {
    const store = MealStore();
    return MealState(store, await store.loadMeals());
  }

  /// Re-read the store into THIS instance, so a pull that replaced the stored
  /// meals reaches the UI. Reuses [load] and adopts its list rather than reading
  /// the store twice; the provider keeps this instance, so listeners just rebuild.
  Future<void> reload() async {
    final fresh = await MealState.load();
    _meals
      ..clear()
      ..addAll(fresh._meals);
    notifyListeners();
  }

  /// Meals newest first.
  List<Meal> get meals => _meals.reversed.toList();

  /// Meals logged since local midnight.
  List<Meal> get todayMeals {
    final now = DateTime.now();
    final since = DateTime(now.year, now.month, now.day);
    return _meals.where((meal) => meal.time.isAfter(since)).toList();
  }

  int get todayCount => todayMeals.length;

  double get todayCarbs => todayMeals.fold(0, (sum, meal) => sum + meal.carbs);

  double get todayBolus => todayMeals.fold(0, (sum, meal) => sum + meal.bolus);

  double get todayProtein =>
      todayMeals.fold(0, (sum, meal) => sum + meal.protein);

  /// Today's fat and energy, counting a meal without known values as 0.
  double get todayFat =>
      todayMeals.fold(0, (sum, meal) => sum + (meal.fat ?? 0));

  double get todayKcal =>
      todayMeals.fold(0, (sum, meal) => sum + (meal.kcal ?? 0));

  /// Logs a meal, kept in time order so a meal restored from the trash lands
  /// where it belongs rather than as the newest.
  Future<void> addMeal(Meal meal) async {
    await _absorbStored();
    _meals
      ..add(meal)
      ..sort((first, second) => first.time.compareTo(second.time));
    if (_meals.length > MealStore.cap) {
      _meals.removeRange(0, _meals.length - MealStore.cap);
    }
    notifyListeners();
    await _store.changeRemovedKeys(restored: [meal.logKey]);
    await _store.saveMeals(_meals);
    NutritionSync().pushMeals();
  }

  /// Replaces a logged meal in place (edit-after-the-fact), reporting whether it
  /// landed on anything. A changed time is a new [Meal.logKey], so the old key
  /// is noted as removed for the account.
  ///
  /// Matched by [Meal.logKey], NOT by object identity. Identity looked safe and
  /// was not: [reload] rebuilds the list from storage on every sync pull, so any
  /// caller holding a meal from before that pull silently wrote into nothing. The
  /// bolus dispatcher is the one that mattered — it holds its meal for as long as
  /// the pod takes to answer, and a pull in that window left a confirmed dose off
  /// the meal it belonged to. The meal then read 0 U with the pump's own log
  /// showing the delivery, the chart drew no bolus, and the loop, which takes its
  /// insulin on board from the meal log, dosed on top of insulin already given.
  Future<bool> updateMeal(Meal old, Meal updated) async {
    await _absorbStored();
    final index = _meals.indexWhere((meal) => meal.logKey == old.logKey);
    if (index < 0) {
      return false;
    }
    _meals[index] = updated;
    notifyListeners();
    if (old.logKey != updated.logKey) {
      await _store.changeRemovedKeys(
        removed: [old.logKey],
        restored: [updated.logKey],
      );
    }
    await _store.saveMeals(_meals);
    NutritionSync().pushMeals();
    return true;
  }

  /// Drops a logged meal, matched by [Meal.logKey] for the same reason
  /// [updateMeal] is: a delete issued from a sheet opened before a pull would
  /// otherwise leave the meal on screen and in storage.
  Future<void> removeMeal(Meal meal) async {
    await _absorbStored();
    _meals.removeWhere((logged) => logged.logKey == meal.logKey);
    await const TrashStore().keep(TrashKind.meal, meal.toJson());
    notifyListeners();
    await _store.changeRemovedKeys(removed: [meal.logKey]);
    await _store.saveMeals(_meals);
    NutritionSync().pushMeals();
  }

  /// Takes in the meals the service isolate appended to the store since this
  /// list was read (a bolus given from a notification, a split bolus part), so
  /// the save that follows a UI change does not write over them. The service
  /// only ever appends, so a stored meal this list lacks is always one of
  /// those; the instances this list already holds are kept as they are.
  Future<void> _absorbStored() async {
    final held = {for (final meal in _meals) meal.logKey};
    final appended = (await _store.loadMeals()).where(
      (meal) => !held.contains(meal.logKey),
    );
    if (appended.isEmpty) {
      return;
    }
    _meals
      ..addAll(appended)
      ..sort((first, second) => first.time.compareTo(second.time));
  }
}
