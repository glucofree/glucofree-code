import 'package:flutter_test/flutter_test.dart';
import 'package:insulink/src/injection/active_insulin.dart';
import 'package:insulink/src/injection/carbs_on_board.dart';
import 'package:insulink/src/nutrition/meal/meal.dart';
import 'package:insulink/src/pump/loop/loop_algorithm.dart';
import 'package:insulink/src/pump/loop/loop_decision.dart';
import 'package:insulink/src/pump/loop/loop_safety.dart';
import 'package:insulink/src/pump/protocol/pod_responses.dart';
import 'package:insulink/src/pump/split_bolus.dart';

import 'loop_input.dart';

/// The day that prompted it: glucose rising past 200 two hours after a meal
/// whose bolus is still on board. Counted as correction insulin, that bolus
/// had the loop predict a low and withhold even the scheduled basal.
void main() {
  final now = DateTime(2026, 10, 22, 16, 30);
  final running = PodStatusResponse(hex('1D1800A02800000463FF'));
  const schedule = 0.2;
  const mealIob = 2.3;

  LoopDecision decide({required double carbCovered, double maxIob = 5}) {
    final limits = limitsWith(
      targetMgdl: 127,
      suspendBelowMgdl: 100,
      correctionFactorMgdl: 80,
      maxUnitsPerHour: 1,
      maxIobUnits: maxIob,
    );
    final glucose = glucoseAt(now, mgdl: 206, trendPerMinute: 1);
    final uncovered = LoopSafety.uncoveredIob(mealIob, carbCovered);
    return LoopSafety(limits).decide(
      wantedUnitsPerHour: LoopAlgorithm(limits).wantedUnitsPerHour(
        glucose: glucose,
        iobUnits: uncovered,
        scheduledUnitsPerHour: schedule,
      ),
      glucose: glucose,
      iobUnits: mealIob,
      scheduledUnitsPerHour: schedule,
      status: running,
      automatedUnitsLastHour: 0,
      carbCoveredUnits: carbCovered,
    );
  }

  test('a meal bolus read as correction withholds all insulin', () {
    final decision = decide(carbCovered: 0);

    expect(decision.unitsPerHour, 0);
    expect(decision.reason, LoopReason.easingOff);
  });

  test('a meal bolus matched by its carbs leaves room to correct', () {
    final decision = decide(carbCovered: mealIob);

    expect(decision.unitsPerHour, 1);
    expect(decision.reason, LoopReason.correcting);
    expect(decision.eventualMgdl, greaterThan(200));
  });

  test('the insulin-on-board ceiling still counts the meal bolus', () {
    final decision = decide(carbCovered: mealIob, maxIob: 2);

    expect(decision.unitsPerHour, closeTo(schedule, 1e-9));
    expect(decision.boundBy, LoopBound.maxIob);
  });

  group('carb cover per meal', () {
    const insulin = ActiveInsulin(Duration(hours: 4));
    Meal mealAt(Duration ago, {required double carbs, required double bolus}) {
      return Meal(
        time: now.subtract(ago),
        carbs: carbs,
        glucoseMgdl: 100,
        bolus: bolus,
        entries: const [],
      );
    }

    double cover(List<Meal> meals) => const CarbsOnBoard().coverUnits(
      meals,
      carbFactorAt: (_) => 20,
      insulin: insulin,
      now: now,
    );

    test('a snack treating a low covers nothing it was not dosed with', () {
      expect(cover([mealAt(Duration.zero, carbs: 20, bolus: 0)]), 0);
    });

    test('a matched meal covers its bolus while the carbs absorb', () {
      final meal = mealAt(const Duration(hours: 1), carbs: 80, bolus: 4);

      expect(cover([meal]), closeTo(2, 1e-9));
    });

    test('once the carbs are absorbed the rest of the bolus counts', () {
      final meal = mealAt(
        const Duration(hours: 2, minutes: 30),
        carbs: 80,
        bolus: 4,
      );

      expect(cover([meal]), 0);
      expect(insulin.units([meal], now: now), greaterThan(0));
    });

    SplitBolusPlan restFor(Meal meal, {required int pulses}) =>
        SplitBolusPlan.spread(
          pulses,
          over: const Duration(minutes: 30),
          from: now,
          mealKey: meal.logKey,
        );

    double coverWith(List<Meal> meals, SplitBolusPlan split) =>
        const CarbsOnBoard().coverUnits(
          meals,
          carbFactorAt: (_) => 20,
          insulin: insulin,
          split: split,
          now: now,
        );

    test(
      'a split bolus covers its meal with the parts and the planned rest',
      () {
        final meal = mealAt(const Duration(minutes: 30), carbs: 80, bolus: 1);
        Meal partFor(int? splitOf) => Meal(
          time: now.subtract(const Duration(minutes: 15)),
          carbs: 0,
          glucoseMgdl: 100,
          bolus: 0.5,
          entries: const [],
          deliveredByPump: true,
          splitOf: splitOf,
        );
        final part = partFor(meal.logKey);

        final covered = coverWith([meal, part], restFor(meal, pulses: 30));

        expect(covered, closeTo(0.875 + 0.46875 + 1.5, 1e-9));
        expect(cover([meal, part]), closeTo(0.875 + 0.46875, 1e-9));
        expect(cover([meal, partFor(null)]), closeTo(0.875, 1e-9));
      },
    );

    test('a split bolus never covers more than its meal calls for', () {
      final meal = mealAt(const Duration(minutes: 30), carbs: 80, bolus: 1);

      expect(coverWith([meal], restFor(meal, pulses: 100)), closeTo(3, 1e-9));
    });

    test('the plan of another meal covers nothing here', () {
      final meal = mealAt(const Duration(minutes: 30), carbs: 80, bolus: 1);
      final other = mealAt(const Duration(hours: 3), carbs: 0, bolus: 0);

      expect(
        coverWith([meal], restFor(other, pulses: 30)),
        closeTo(0.875, 1e-9),
      );
    });
  });

  test('covered insulin never goes below zero', () {
    expect(LoopSafety.uncoveredIob(1, 3), 0);
    expect(LoopSafety.uncoveredIob(3, 1), 2);
  });
}
