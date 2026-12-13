// SPDX-License-Identifier: GPL-3.0-only

import 'package:cgm_app/care_data.dart';
import 'package:cgm_app/care_visit_page.dart';
import 'package:cgm_app/care_report.dart';
import 'package:cgm_app/glucose.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final start = DateTime(2026, 12, 1, 13);
  CareVisitEpisode episode(int index) => CareVisitEpisode(
    id: 'episode-$index',
    title: 'Episodio $index',
    start: start,
    end: start.add(const Duration(hours: 1)),
    source: 'Sensore di prova',
    note: List.filled(6, 'Nota per la visita').join(' '),
    readings: [
      GlucoseReading(start, 115),
      GlucoseReading(start.add(const Duration(minutes: 5)), 130),
    ],
  );

  test(
    'keeps favorites and the visit draft through reload from older storage',
    () async {
      FlutterSecureStorage.setMockInitialValues({
        'care.data.v1': '{"events":[],"recipes":[],"profiles":[]}',
      });
      final first = CareStore();
      addTearDown(first.dispose);
      await first.load();
      expect(first.favorites, isEmpty);
      expect(first.visitEpisodes, isEmpty);
      await Future.wait([
        first.putVisitEpisode(episode(1)),
        first.putVisitQuestions('Quali episodi rivediamo?'),
        first.putFavorite(
          const CareFavorite(
            id: 'one',
            name: 'Bevanda',
            items: [
              CareMealItem(
                name: 'Bevanda',
                portionUnit: 'ml',
                grams: 250,
                carbsPer100g: 8,
              ),
            ],
          ),
        ),
      ]);

      final restored = CareStore();
      addTearDown(restored.dispose);
      await restored.load();
      expect(restored.favorites.single.items.single.portionUnit, 'ml');
      expect(restored.visitQuestions, 'Quali episodi rivediamo?');
      expect(restored.visitEpisodes.single.readings.last.mgDl, 130);
      await restored.putVisitEpisode(episode(2));
      await restored.putVisitEpisode(episode(3));
      await expectLater(restored.putVisitEpisode(episode(4)), throwsStateError);
      await restored.removeVisitEpisode('episode-2');
      await restored.putVisitEpisode(episode(4));
      expect(restored.visitEpisodes.map((item) => item.title), [
        'Episodio 1',
        'Episodio 3',
        'Episodio 4',
      ]);
    },
  );

  CareReport visitReport() => analyzeCareReport(
    end: DateTime(2026, 12, 1, 16),
    readings: [
      for (var day = 25; day <= 29; day++)
        for (var minute = 0; minute <= 180; minute += 5)
          GlucoseReading(DateTime(2026, 11, day, 0, minute), 215),
    ],
    events: const [],
    profiles: const [],
    source: 'Sensore di prova',
    simulated: false,
    low: 70,
    high: 180,
  );

  testWidgets('reuses the current report and adds its latest recurring curve', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    final store = CareStore();
    addTearDown(store.dispose);
    await store.load();
    final report = visitReport();
    await tester.pumpWidget(
      MaterialApp(
        home: CareVisitPage(
          store: store,
          unit: GlucoseUnit.mgDl,
          initialReport: report,
          loadReport: () async =>
              throw StateError('The report is already available'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Riepilogo 90 giorni'), findsOneWidget);
    expect(find.textContaining('Copertura '), findsOneWidget);
    expect(find.text('Sopra fascia · 00:00–03:00'), findsOneWidget);
    final curve = find.text('Aggiungi curva del 29/11');
    await tester.ensureVisible(curve);
    await tester.tap(curve);
    await tester.pumpAndSettle();
    final episode = store.visitEpisodes.single;
    expect(episode.start, DateTime(2026, 11, 29));
    expect(episode.end, DateTime(2026, 11, 29, 3));
    expect(episode.readings, hasLength(36));
    expect(episode.readings.every((reading) => reading.mgDl == 215), isTrue);
    expect(tester.takeException(), isNull);
  });

  test(
    'the PDF fits the report summary, three curves and questions on one page',
    () async {
      final bytes = await buildCareVisitPdf(
        List.generate(careVisitLimit, episode),
        List.filled(16, 'Domanda per la visita').join(' '),
        GlucoseUnit.mmolL,
        report: visitReport(),
      );
      final raw = String.fromCharCodes(bytes);
      expect(raw, startsWith('%PDF'));
      expect(RegExp(r'/Type\s*/Page\b').allMatches(raw), hasLength(1));
    },
  );
}
