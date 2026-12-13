import 'package:flutter_test/flutter_test.dart';
import 'package:insulink/src/pump/pod_activation_controller.dart';
import 'package:insulink/src/pump/pod_store.dart';
import 'package:insulink/src/pump/protocol/pod_activation_state.dart';

import '../support/secure_storage_mock.dart';
import 'fake_secure_storage.dart';

/// When the activation wizard may close by itself.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  installSecureStorageMock();

  late PodStore store;

  PodActivationController wizard() => PodActivationController(
    store: store,
    confirmCannulaInsertion: () async => true,
  );

  setUp(() {
    final backing = <String, String>{};
    store = PodStore(FakeSecureStorage(backing), backing);
  });

  group('the wizard closes by itself only when there is nothing to read', () {
    /// Only a run that brought the pod up counts down to closing; a pod found
    /// running when the wizard opened has no countdown on screen.
    test('a pod already running when the wizard opened stays', () async {
      await store.saveActivationStep(PodActivationStep.running.name);
      final controller = wizard()..restoreStage();
      expect(controller.stage, PodActivationStage.running);
      expect(controller.closesBySelf, isFalse);
    });

    test('a pod that is not running yet stays', () async {
      await store.saveActivationStep(PodActivationStep.primed.name);
      final controller = wizard()..restoreStage();
      expect(controller.closesBySelf, isFalse);
    });

    /// A refusal has to be read, so the wizard stays on screen for it.
    test('a failed attempt stays', () async {
      await store.saveActivationStep(PodActivationStep.insertingCannula.name);
      final controller = wizard();
      await controller.discardAttempt();
      expect(controller.failure, isNotNull);
      expect(controller.closesBySelf, isFalse);
    });
  });
}
