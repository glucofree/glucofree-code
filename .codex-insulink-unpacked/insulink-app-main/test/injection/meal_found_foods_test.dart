import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insulink/src/injection/meal_analysing_label.dart';
import 'package:insulink/src/injection/meal_analysis_progress.dart';
import 'package:insulink/src/injection/meal_found_foods.dart';
import 'package:insulink/src/injection/photo_estimate_step.dart';
import 'package:insulink/src/theme/app_theme.dart';
import 'package:insulink/src/localization/locales.dart';

import '../support/locale_pump.dart';
import '../support/secure_storage_mock.dart';

/// Each food the model names shows as a chip as soon as it arrives, and the
/// second photo shows as an inset; the label follows upload then analysis.
void main() {
  PhotoEstimateStep estimating(String food) => PhotoEstimateStep(
    step: 'estimating',
    detail: food,
    elapsedMs: 0,
    expectedMs: 1000,
  );

  testWidgets('a named food appears as a chip', (tester) async {
    final progress = MealAnalysisProgress();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(body: MealFoundFoods(progress: progress)),
      ),
    );
    expect(find.text('Rice'), findsNothing);
    progress.receive(estimating('Rice'));
    await tester.pumpAndSettle();
    expect(find.text('Rice'), findsOneWidget);
  });

  testWidgets('the side view shows as an image', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: MealSideViewInset(photo: base64Decode(_onePixelPng)),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(Image), findsOneWidget);
  });

  testWidgets('the label goes from the upload to the analysis', (tester) async {
    installSecureStorageMock();
    await Locales.init(['en']);
    final progress = MealAnalysisProgress()..onUploaded(0.5);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        localizationsDelegates: Locales.delegates,
        supportedLocales: Locales.supportedLocales,
        home: Scaffold(body: MealAnalysingLabel(progress: progress)),
      ),
    );
    await settleLocalized(tester);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    progress
      ..onUploaded(1)
      ..receive(estimating('Rice'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
  });
}

const _onePixelPng =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==';
