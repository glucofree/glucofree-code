import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:insulink/src/nutrition/nutrition_sync.dart';
import 'package:insulink/src/request/sync_ledger.dart';

import '../support/http_mock.dart';
import '../support/secure_storage_mock.dart';

/// A meal change made while the previous meal push is still on its way is not
/// in that push. When that push is answered, the newer change must stay
/// guarded, or a pull in the next three seconds replaces it with the account's
/// older copy (the bolus written onto a meal after the pod confirmed it).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    installSecureStorageMock()['authentication_token'] = 'token';
    NutritionSync.cancelPending();
  });
  tearDown(NutritionSync.cancelPending);

  Future<void> pushTwiceWhileTheFirstIsInFlight() async {
    final answer = Completer<void>();
    final http = FakeHttp({
      '/nutrition/meals/sync/': {'success': true},
    })..holdAnswers = answer.future;
    await http.run(() async {
      NutritionSync().pushMeals();
      await Future<void>.delayed(const Duration(milliseconds: 3200));
      NutritionSync().pushMeals();
      answer.complete();
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
  }

  test('the newer push keeps the local copy winning', () async {
    await pushTwiceWhileTheFirstIsInFlight();
    expect(NutritionSync().localWins('meals'), isTrue);
  });

  test('the newer push keeps its ledger mark', () async {
    await pushTwiceWhileTheFirstIsInFlight();
    expect(await const SyncLedger().isDirty('nutrition.meals'), isTrue);
  });
}
