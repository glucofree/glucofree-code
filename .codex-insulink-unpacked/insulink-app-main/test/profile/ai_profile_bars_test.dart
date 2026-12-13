import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insulink/src/profile/tuning/ai/ai_profile_bars.dart';
import 'package:insulink/src/theme/app_theme.dart';

/// The mini profile draws both profiles, hour by hour.
void main() {
  testWidgets('draws a bar pair for every hour', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: AiProfileBars(
            before: List.filled(24, 1.0),
            after: [...List.filled(12, 1.0), ...List.filled(12, 1.2)],
          ),
        ),
      ),
    );
    expect(find.byType(FractionallySizedBox), findsNWidgets(24));
    expect(find.text('12'), findsOneWidget);
  });
}
