import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insulink/src/injection/meal_analysing_label.dart';
import 'package:insulink/src/injection/meal_analysis_progress.dart';
import 'package:insulink/src/localization/locales.dart';
import 'package:insulink/src/theme/app_theme.dart';

import '../support/locale_pump.dart';
import '../support/secure_storage_mock.dart';

/// The analysis bar spans the full width it is given.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('stretches the bar over the full width', (tester) async {
    installSecureStorageMock();
    await Locales.init(['de', 'en']);
    final progress = MealAnalysisProgress();
    addTearDown(progress.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        locale: const Locale('en'),
        localizationsDelegates: Locales.delegates,
        supportedLocales: Locales.supportedLocales,
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 300,
              height: 44,
              child: MealAnalysingLabel(progress: progress),
            ),
          ),
        ),
      ),
    );
    await settleLocalized(tester);
    final bar = tester.getSize(find.byType(LinearProgressIndicator));
    expect(bar.width, 300 - 28);
  });
}
