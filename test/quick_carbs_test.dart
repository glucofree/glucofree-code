// SPDX-License-Identifier: GPL-3.0-only

import 'package:cgm_app/care_data.dart';
import 'package:cgm_app/care_page.dart';
import 'package:cgm_app/meal_context.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('a quick estimate only enters the diary after an explicit save', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final saved = <CareEvent>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: QuickCarbsPage(
            backend: null,
            saveMeal: (event) async => saved.add(event),
          ),
        ),
      ),
    );
    final add = find.text('Aggiungi alimento');
    await tester.tap(add);
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Pasta');
    await tester.enterText(fields.at(1), '150');
    await tester.tap(find.widgetWithText(FilledButton, 'Conferma'));
    await tester.pumpAndSettle();
    expect(find.text('Totale da completare'), findsOneWidget);
    expect(find.text('Salva nel diario'), findsNothing);
    final complete = find.text('Completa alimento');
    await tester.ensureVisible(complete);
    await tester.tap(complete);
    await tester.pumpAndSettle();
    await tester.enterText(fields.at(2), '30');
    await tester.tap(find.widgetWithText(FilledButton, 'Conferma'));
    await tester.pumpAndSettle();
    expect(find.text('45 g'), findsOneWidget);
    expect(saved, isEmpty);
    await tester.tap(find.text('Salva nel diario'));
    await tester.pumpAndSettle();
    expect(saved.single.carbs, 45);
    expect(saved.single.mealItems.single.name, 'Pasta');
    expect(find.text('Salvato nel diario'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final method in ['pump', 'pen']) {
    testWidgets(
      'shows meal history for $method with pump education when relevant',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(320, 568));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: QuickCarbsPage(
                backend: null,
                saveMeal: (_) async =>
                    fail('The comparison must not save a meal'),
                loadMealContext: (food) async {
                  expect(food, 'Pizza margherita');
                  return MealContext(
                    food: food,
                    matched: 4,
                    compared: 3,
                    method: method,
                    averages: (before: 110, twoHours: 140, fourHours: 170),
                    source: 'Sensore',
                  );
                },
              ),
            ),
          ),
        );
        await tester.tap(find.text('Aggiungi alimento'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byType(TextFormField).first,
          'Pizza margherita',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Conferma'));
        await tester.pumpAndSettle();
        final history = find.text('Pasti simili nel diario');
        await tester.ensureVisible(history);
        await tester.tap(history);
        await tester.pumpAndSettle();
        expect(find.text('Pasti simili nel tuo diario'), findsOneWidget);
        expect(find.text('3 con letture confrontabili su 4.'), findsOneWidget);
        expect(find.text('170'), findsOneWidget);
        expect(
          find.text('Bolo esteso e combinato'),
          method == 'pump' ? findsOneWidget : findsNothing,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
}
