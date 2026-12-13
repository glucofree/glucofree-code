import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insulink/src/localization/locales.dart';
import 'package:insulink/src/profile/tuning/ai/ai_suggestions_card.dart';
import 'package:insulink/src/profile/tuning/factor_tuning_card.dart';
import 'package:insulink/src/profile/tuning/settings_suggestions_section.dart';
import 'package:insulink/src/theme/app_theme.dart';

import '../support/locale_pump.dart';
import '../support/secure_storage_mock.dart';

/// The suggestions page holds the AI review and no computed suggestion.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('shows only the AI review', (tester) async {
    installSecureStorageMock();
    await Locales.init(['de', 'en']);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        locale: const Locale('en'),
        localizationsDelegates: Locales.delegates,
        supportedLocales: Locales.supportedLocales,
        home: const Scaffold(
          body: SingleChildScrollView(child: SettingsSuggestionsSection()),
        ),
      ),
    );
    await settleLocalized(tester);
    expect(find.byType(AiSuggestionsCard), findsOneWidget);
    expect(find.byType(FactorTuningCard), findsNothing);
  });
}
