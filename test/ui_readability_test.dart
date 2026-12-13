// SPDX-License-Identifier: GPL-3.0-only

import 'package:cgm_app/care_data.dart';
import 'package:cgm_app/glucose.dart';
import 'package:cgm_app/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _LocalSensor implements GlucoseSource {
  _LocalSensor()
    : history = List.generate(
        48,
        (index) => GlucoseReading(
          DateTime.now().subtract(Duration(minutes: (47 - index) * 5)),
          120 + index % 20,
        ),
      );
  @override
  final List<GlucoseReading> history;
  @override
  String get name => 'Sensore di prova';
  @override
  bool get isSimulated => false;
}

void main() {
  testWidgets(
    'main destinations remain readable on a narrow phone with large text',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      FlutterSecureStorage.setMockInitialValues({});
      final store = CareStore();
      addTearDown(store.dispose);
      await store.load();
      await store.putVisitEpisode(
        CareVisitEpisode(
          id: 'one',
          title: 'Episodio da discutere durante la prossima visita',
          start: DateTime(2026, 12, 1, 21),
          end: DateTime(2026, 12, 1, 23),
          source: 'Sensore locale',
          note: 'Una nota piuttosto lunga da mostrare per intero.',
          readings: [
            GlucoseReading(DateTime(2026, 12, 1, 21), 120),
            GlucoseReading(DateTime(2026, 12, 1, 21, 05), 135),
          ],
        ),
      );
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await tester.pumpWidget(
        CgmApp(preferences: prefs, source: _LocalSensor()),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'Andamento');

      Future<void> open(String title) async {
        await tester.tap(find.byType(DrawerButton));
        await tester.pumpAndSettle();
        final drawer = find.byType(Drawer);
        final destination = find.descendant(
          of: drawer,
          matching: find.text(title),
        );
        if (destination.evaluate().isEmpty) {
          await tester.scrollUntilVisible(
            destination,
            180,
            scrollable: find.descendant(
              of: drawer,
              matching: find.byType(Scrollable),
            ),
          );
        } else {
          await tester.ensureVisible(destination);
        }
        await tester.pumpAndSettle();
        await tester.tap(destination);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: title);
      }

      for (final (label, heading) in [
        ('Preferenze', 'Aspetto e letture'),
        ('Connessioni', 'Connessioni'),
        ('Diario', 'Diario vuoto'),
        ('Profilo terapeutico', 'Profilo terapeutico'),
        ('Ricette personali', 'Ricette personali'),
        ('Carboidrati', 'Calcolo rapido'),
        ('Report 90 giorni', 'Genera report'),
        ('Prepara la visita', 'Episodi da discutere'),
        ('Leggi etichetta', 'Usa valore'),
      ]) {
        await open(label);
        expect(find.text(heading), findsWidgets, reason: label);
      }
      await tester.tap(find.text('Annulla'));
      await tester.pumpAndSettle();
      await open('Pasti preferiti');
      expect(find.text('Pasti preferiti'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
