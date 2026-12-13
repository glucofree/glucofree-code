import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insulink/src/cgm/stuck_value/stuck_value_detector.dart';
import 'package:insulink/src/cgm/stuck_value/stuck_value_notice.dart';
import 'package:insulink/src/localization/locales.dart';
import 'package:insulink/src/profile/glucose/profile_glucose_state.dart';
import 'package:insulink/src/theme/app_theme.dart';
import 'package:provider/provider.dart';

import '../../support/locale_pump.dart';
import '../../support/secure_storage_mock.dart';

/// The standing notice names the frozen value in the user's unit and how long
/// it has not moved.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('shows the frozen value and its duration', (tester) async {
    installSecureStorageMock();
    await Locales.init(['de', 'en']);
    await tester.pumpWidget(
      ChangeNotifierProvider<ProfileGlucoseState>(
        create: (_) => ProfileGlucoseState(
          unit: GlucoseUnit.mgdl,
          targetLow: 70,
          targetHigh: 180,
          urgentLow: 55,
          low: 70,
          high: 180,
          urgentHigh: 250,
        ),
        child: MaterialApp(
          theme: AppTheme.light,
          locale: const Locale('en'),
          localizationsDelegates: Locales.delegates,
          supportedLocales: Locales.supportedLocales,
          home: const Scaffold(
            body: StuckValueNotice(
              run: StuckValueRun(
                mgdl: 120,
                startSecs: 0,
                endSecs: 2700,
                readings: 10,
              ),
            ),
          ),
        ),
      ),
    );
    await settleLocalized(tester);

    expect(find.text('Sensor value unchanged'), findsOneWidget);
    expect(find.textContaining('120'), findsOneWidget);
    expect(find.textContaining('45 min'), findsOneWidget);
  });
}
