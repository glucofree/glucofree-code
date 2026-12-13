import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:insulink/src/request/sync_ledger.dart';
import 'package:insulink/src/sport/sport_sync.dart';

import '../support/http_mock.dart';
import '../support/secure_storage_mock.dart';

/// A training change made while the previous training push is still on its
/// way must stay guarded once that push is answered, or the next pull replaces
/// it with the account's older copy.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    installSecureStorageMock()['authentication_token'] = 'token';
    SportSync.cancelPending();
  });
  tearDown(SportSync.cancelPending);

  Future<void> pushTwiceWhileTheFirstIsInFlight() async {
    final answer = Completer<void>();
    final http = FakeHttp({
      '/sport/trainings/sync/': {'success': true},
    })..holdAnswers = answer.future;
    await http.run(() async {
      SportSync().pushTrainings();
      await Future<void>.delayed(const Duration(milliseconds: 3200));
      SportSync().pushTrainings();
      answer.complete();
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
  }

  test('the newer push keeps the local copy winning', () async {
    await pushTwiceWhileTheFirstIsInFlight();
    expect(SportSync().localWins('trainings'), isTrue);
  });

  test('the newer push keeps its ledger mark', () async {
    await pushTwiceWhileTheFirstIsInFlight();
    expect(await const SyncLedger().isDirty('sport.trainings'), isTrue);
  });
}
