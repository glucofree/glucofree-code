import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insulink/src/localization/locales.dart';
import 'package:insulink/src/pump/pod_setup_steps.dart';
import 'package:insulink/src/theme/app_theme.dart';

import '../support/locale_pump.dart';
import '../support/secure_storage_mock.dart';

/// The empty pump box lists the preparation steps.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('shows the preparation steps', (tester) async {
    installSecureStorageMock();
    await Locales.init(['de', 'en']);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        locale: const Locale('en'),
        localizationsDelegates: Locales.delegates,
        supportedLocales: Locales.supportedLocales,
        home: const Scaffold(body: PodSetupSteps()),
      ),
    );
    await settleLocalized(tester);
    expect(find.text('Fill the pod with insulin'), findsOneWidget);
    expect(find.text('Keep it off your body for now'), findsOneWidget);
  });
}
