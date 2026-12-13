// SPDX-License-Identifier: GPL-3.0-only

import 'care_data.dart';
import 'care_foods.dart';
import 'glucose.dart';
import 'glucose_curves.dart';

const _lookBack = Duration(days: 90);
const _beforeMeal = Duration(minutes: 20);
const _afterMeal = Duration(hours: 4, minutes: 15);
const _margin = Duration(minutes: 15);
const minimumComparedMeals = 3;
const mealCurveLength = Duration(hours: 4, minutes: 20);

typedef MealCurve = ({
  DateTime at,
  String title,
  double? carbs,
  List<CurvePoint> points,
});

typedef LoadMealContext = Future<MealContext> Function(String food);

class MealContext {
  const MealContext({
    required this.food,
    required this.matched,
    required this.compared,
    required this.method,
    this.averages,
    this.source,
    this.readingsUnavailable = false,
    this.curves = const [],
  });

  final String food;
  final int matched;
  final int compared;
  final String? method;
  final ({int before, int twoHours, int fourHours})? averages;
  final String? source;
  final bool readingsUnavailable;
  final List<MealCurve> curves;
}

String _foodKey(String name) {
  final canonical = findMealFood(name)?.name ?? name;
  return canonical
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-zà-öø-ÿ0-9]+'), ' ')
      .trim();
}

bool isPizza(String name) {
  final key = _foodKey(name);
  return key == 'pizza' ||
      key.startsWith('pizza ') ||
      key == 'pizze' ||
      key.startsWith('pizze ') ||
      key == 'margherita napoletana stg';
}

bool _similarFood(String food, String candidate) =>
    _foodKey(food) == _foodKey(candidate) ||
    (isPizza(food) && isPizza(candidate));

Future<MealContext> analyzeMealContext({
  required DateTime now,
  required String food,
  required Iterable<CareEvent> events,
  required Iterable<TherapyProfile> profiles,
  required Future<List<GlucoseReading>> Function(DateTime, DateTime) read,
  required String? source,
}) async {
  final start = now.subtract(_lookBack);
  final therapy = profiles.toList()
    ..sort((a, b) => b.effectiveAt.compareTo(a.effectiveAt));
  TherapyProfile? activeAt(DateTime at) =>
      therapy.where((profile) => !profile.effectiveAt.isAfter(at)).firstOrNull;
  final current = activeAt(now);
  final meals =
      events
          .where(
            (event) =>
                event.kind == 'meal' &&
                !event.at.isBefore(start.subtract(_beforeMeal)) &&
                !event.at.isAfter(now),
          )
          .toList()
        ..sort((a, b) => a.at.compareTo(b.at));
  var matched = 0;
  final candidates = <CareEvent>[];
  for (var index = 0; index < meals.length; index++) {
    final meal = meals[index];
    if (meal.at.isBefore(start) ||
        !_similarFood(food, meal.label) &&
            !meal.mealItems.any((item) => _similarFood(food, item.name))) {
      continue;
    }
    matched++;
    final from = meal.at.subtract(_beforeMeal);
    final until = meal.at.add(_afterMeal);
    // Compare isolated diary windows under the current version of therapy.
    if (until.isAfter(now) ||
        activeAt(from)?.id != current?.id ||
        activeAt(until)?.id != current?.id ||
        (index > 0 && !meals[index - 1].at.isBefore(from)) ||
        (index + 1 < meals.length && !meals[index + 1].at.isAfter(until))) {
      continue;
    }
    candidates.add(meal);
  }

  var compared = 0;
  var beforeSum = 0;
  var twoHourSum = 0;
  var fourHourSum = 0;
  var readingsUnavailable = false;
  var readings = <GlucoseReading>[];
  if (source != null && candidates.isNotEmpty) {
    try {
      final raw = await read(
        candidates.first.at.subtract(_beforeMeal),
        candidates.last.at.add(_afterMeal).add(const Duration(seconds: 1)),
      );
      // Prefer the latest copy when the live feed overlaps the local archive.
      final byTime = {
        for (final reading in raw)
          reading.timestamp.millisecondsSinceEpoch: reading,
      };
      readings = byTime.values.toList()
        ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
    } catch (_) {
      readingsUnavailable = true;
    }
  }
  final comparableMeals = <CareEvent>[];
  for (final meal in candidates) {
    final before = _closest(readings, meal.at, _beforeMeal, Duration.zero);
    final twoHours = _closest(
      readings,
      meal.at.add(const Duration(hours: 2)),
      _margin,
      _margin,
    );
    final fourHours = _closest(
      readings,
      meal.at.add(const Duration(hours: 4)),
      _margin,
      _margin,
    );
    if (before == null || twoHours == null || fourHours == null) continue;
    compared++;
    comparableMeals.add(meal);
    beforeSum += before;
    twoHourSum += twoHours;
    fourHourSum += fourHours;
  }

  return MealContext(
    food: food,
    matched: matched,
    compared: compared,
    method: current?.method,
    averages: compared < minimumComparedMeals
        ? null
        : (
            before: (beforeSum / compared).round(),
            twoHours: (twoHourSum / compared).round(),
            fourHours: (fourHourSum / compared).round(),
          ),
    source: source,
    readingsUnavailable: readingsUnavailable,
    curves: [
      for (final meal in comparableMeals.reversed.take(8))
        (
          at: meal.at,
          title: meal.label,
          carbs: meal.carbs,
          points: glucoseCurve(
            readings,
            meal.at.subtract(_beforeMeal),
            meal.at.add(const Duration(hours: 4)),
          ),
        ),
    ],
  );
}

int? _closest(
  List<GlucoseReading> readings,
  DateTime target,
  Duration before,
  Duration after,
) {
  int? value;
  Duration? best;
  final start = target.subtract(before);
  var low = 0;
  var high = readings.length;
  while (low < high) {
    final middle = (low + high) ~/ 2;
    if (readings[middle].timestamp.isBefore(start)) {
      low = middle + 1;
    } else {
      high = middle;
    }
  }
  for (var index = low; index < readings.length; index++) {
    final reading = readings[index];
    final offset = reading.timestamp.difference(target);
    if (offset > after) break;
    // The sensor's out-of-range markers cannot be averaged as exact values.
    if (reading.mgDl < 40 || reading.mgDl > 400) continue;
    final distance = offset.abs();
    if (best == null || distance < best) {
      best = distance;
      value = reading.mgDl;
    }
  }
  return value;
}
