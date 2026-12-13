import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insulink/src/pump/pod_activation_controller.dart';
import 'package:insulink/src/pump/pod_priming_progress.dart';
import 'package:insulink/src/pump/pod_store.dart';
import 'package:insulink/src/theme/app_theme.dart';

import '../support/secure_storage_mock.dart';
import 'fake_secure_storage.dart';

/// The priming bar runs without a figure until the pod has started priming.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  installSecureStorageMock();

  testWidgets('the bar is indeterminate before the priming pulses start', (
    tester,
  ) async {
    final backing = <String, String>{};
    final controller = PodActivationController(
      store: PodStore(FakeSecureStorage(backing), backing),
      confirmCannulaInsertion: () async => true,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(body: PodPrimingProgress(controller: controller)),
      ),
    );
    final bar = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(controller.primingStartedAt, isNull);
    expect(bar.value, isNull);
  });
}
