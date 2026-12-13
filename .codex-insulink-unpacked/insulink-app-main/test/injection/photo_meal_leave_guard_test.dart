import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insulink/src/injection/pending_meal_bolus.dart';
import 'package:insulink/src/injection/photo_meal_leave_guard.dart';
import 'package:insulink/src/nutrition/meal/meal.dart';

import '../support/secure_storage_mock.dart';

/// Going back from the calculator drops the waiting photo meal.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> leave(WidgetTester tester, {required bool waiting}) async {
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(navigatorKey: navigator, home: const SizedBox()),
    );
    navigator.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => PhotoMealLeaveGuard(
          waiting: () => waiting,
          child: const SizedBox(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    navigator.currentState!.pop();
    await tester.pumpAndSettle();
  }

  Future<void> savePending() => const PendingMealBolusStore().save(
    PendingMealBolus(
      takenAt: DateTime.now(),
      meal: Meal(
        time: DateTime.now(),
        carbs: 40,
        glucoseMgdl: 120,
        bolus: 2,
        entries: const [],
      ),
    ),
  );

  testWidgets('a waiting photo meal is dropped on leaving', (tester) async {
    installSecureStorageMock();
    await tester.runAsync(savePending);
    await leave(tester, waiting: true);
    final pending = await tester.runAsync(const PendingMealBolusStore().load);
    expect(pending, isNull);
  });

  testWidgets('without a photo meal nothing is touched', (tester) async {
    installSecureStorageMock();
    await tester.runAsync(savePending);
    await leave(tester, waiting: false);
    final pending = await tester.runAsync(const PendingMealBolusStore().load);
    expect(pending, isNotNull);
  });
}
