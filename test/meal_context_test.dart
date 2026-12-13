// SPDX-License-Identifier: GPL-3.0-only

import 'package:cgm_app/care_data.dart';
import 'package:cgm_app/meal_context.dart';
import 'package:cgm_app/glucose.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final today = DateTime(2026, 12, 1, 18);
  final pumpSince = today.subtract(const Duration(days: 30));
  const names = [
    'Pizza margherita',
    'Pizza bianca',
    'Margherita napoletana STG',
  ];

  CareEvent meal(int days, String label, {int hours = 0}) => CareEvent(
    id: '$days-$hours',
    at: today.subtract(Duration(days: days, hours: hours)),
    kind: 'meal',
    label: label,
  );

  List<GlucoseReading> readings(CareEvent meal, int baseline) => [
    GlucoseReading(meal.at.subtract(const Duration(minutes: 5)), baseline),
    GlucoseReading(meal.at.add(const Duration(hours: 2)), baseline + 30),
    GlucoseReading(meal.at.add(const Duration(hours: 4)), baseline + 60),
  ];

  test(
    'compares only real complete and isolated meals under current therapy',
    () async {
      final comparable = [
        for (var index = 0; index < names.length; index++)
          meal(index + 1, names[index]),
      ];
      final oldTherapy = meal(40, 'Pizza');
      final overlaps = meal(5, 'Pizza');
      final snack = meal(5, 'Merenda', hours: -2);
      final missing = meal(6, 'Pasto', hours: 1);
      final missingPizza = CareEvent(
        id: missing.id,
        at: missing.at,
        kind: missing.kind,
        label: missing.label,
        mealItems: const [CareMealItem(name: 'Pizza')],
      );
      final recent = meal(0, 'Pizza', hours: 2);
      final result = await analyzeMealContext(
        now: today,
        food: 'Pizza',
        source: 'Sensore',
        events: [
          ...comparable,
          oldTherapy,
          overlaps,
          snack,
          missingPizza,
          recent,
          meal(91, 'Pizza'),
          meal(7, 'Gusto pizza'),
        ],
        profiles: [
          TherapyProfile(
            id: 'pen',
            effectiveAt: today.subtract(const Duration(days: 120)),
            method: 'pen',
            insulin: '',
          ),
          TherapyProfile(
            id: 'pump',
            effectiveAt: pumpSince,
            method: 'pump',
            insulin: '',
          ),
          TherapyProfile(
            id: 'later',
            effectiveAt: today.add(const Duration(days: 1)),
            method: 'pen',
            insulin: '',
          ),
        ],
        read: (start, end) async => [
          ...readings(comparable[1], 120),
          ...readings(oldTherapy, 300),
          ...readings(comparable[0], 100),
          ...readings(overlaps, 300),
          ...readings(comparable[2], 110),
          GlucoseReading(missing.at, 100),
          GlucoseReading(missing.at.add(const Duration(hours: 2)), 155),
          GlucoseReading(missing.at.add(const Duration(hours: 4)), 401),
        ],
      );
      expect(result.method, 'pump');
      expect(result.matched, 7);
      expect(result.compared, 3);
      expect(result.averages, (before: 110, twoHours: 140, fourHours: 170));
      expect(result.curves.map((curve) => curve.title), names);
      expect(result.curves.first.points.last.fraction, 1);
      expect(result.curves.first.points.last.mgDl, 160);
    },
  );

  test('names work with older labels and sparse or unavailable data stay descriptive', () async {
    final historical = meal(1, 'Banana');
    Future<MealContext> compare(
      String food,
      String? source, {
      bool fail = false,
    }) => analyzeMealContext(
      now: today,
      food: food,
      source: source,
      events: [historical],
      profiles: const [],
      read: (start, end) async {
        if (fail) throw StateError('offline');
        return readings(historical, 100);
      },
    );
    final sparse = await compare('Banana fresca', 'Sensore');
    expect(sparse.matched, 1);
    expect(sparse.compared, 1);
    expect(sparse.averages, isNull);
    final noSource = await compare('Banana fresca', null, fail: true);
    expect(noSource.matched, 1);
    expect(noSource.compared, 0);
    expect(noSource.readingsUnavailable, isFalse);
    final failed = await compare('Banana fresca', 'Sensore', fail: true);
    expect(failed.readingsUnavailable, isTrue);
    final unrelated = await compare('Pane', 'Sensore', fail: true);
    expect(unrelated.matched, 0);
    expect(unrelated.readingsUnavailable, isFalse);
  });
}
