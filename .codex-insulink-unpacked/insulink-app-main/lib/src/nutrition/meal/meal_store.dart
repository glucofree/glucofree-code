import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'meal.dart';

/// Persistence for the meal log: a JSON list in secure storage, loaded once into
/// [MealState]. Same shape as the food-product store.
///
/// Holds only the newest [cap] meals; the account keeps the older ones, since a
/// meal sync touches only the meals it names. A deleted meal is therefore not
/// told to the account by its absence: its [Meal.logKey] waits in the removed
/// keys until a push that carried it is accepted.
class MealStore {
  static const cap = 200;
  static const _kMeals = 'nutrition.meals';
  static const _kRemoved = 'nutrition.meals_removed';

  /// The key a NutritionSync pull rewrites here — watched by [SyncReload].
  static const syncedKeys = <String>[_kMeals];

  final FlutterSecureStorage _storage;

  const MealStore([this._storage = const FlutterSecureStorage()]);

  Future<List<Meal>> loadMeals() async {
    final raw = await _storage.read(key: _kMeals);
    if (raw == null || raw.isEmpty) {
      return [];
    }
    return (jsonDecode(raw) as List)
        .cast<Map<String, dynamic>>()
        .map(Meal.fromJson)
        .toList();
  }

  /// Saves the newest [cap] of [meals], which are kept in time order.
  Future<void> saveMeals(List<Meal> meals) {
    final kept = meals.length > cap ? meals.sublist(meals.length - cap) : meals;
    return _storage.write(
      key: _kMeals,
      value: jsonEncode(kept.map((meal) => meal.toJson()).toList()),
    );
  }

  /// The log keys of deleted meals the account has not confirmed yet.
  Future<Set<int>> loadRemovedKeys() async {
    final raw = await _storage.read(key: _kRemoved);
    if (raw == null || raw.isEmpty) {
      return {};
    }
    return (jsonDecode(raw) as List).cast<int>().toSet();
  }

  /// Notes [removed] as deleted and [restored] as logged again.
  Future<void> changeRemovedKeys({
    Iterable<int> removed = const [],
    Iterable<int> restored = const [],
  }) async {
    final keys = (await loadRemovedKeys())
      ..addAll(removed)
      ..removeAll(restored);
    await _storage.write(key: _kRemoved, value: jsonEncode(keys.toList()));
  }
}
