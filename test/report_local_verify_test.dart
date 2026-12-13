import 'package:cgm_app/care_data.dart';
import 'package:cgm_app/care_report.dart';
import 'package:cgm_app/care_report_page.dart';
import 'package:cgm_app/glucose.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

CareReport report(int coveredDays) {
  return analyzeCareReport(
    end: DateTime(2026, 12, 1, 16),
    readings: [
      for (var day = 0; day < coveredDays; day++)
        for (var minute = 0; minute <= 180; minute += 5)
          GlucoseReading(
            DateTime(2026, 12, 1 - day, 0, minute),
            day.isEven ? 194 : 116,
          ),
      GlucoseReading(DateTime(2026, 12, 1, 13), 90),
    ],
    events: [
      CareEvent(
        id: 'one',
        at: DateTime(2026, 11, 30, 23),
        kind: 'meal',
        label: 'Pane',
        carbs: 10,
      ),
    ],
    profiles: [
      TherapyProfile(
        id: 'p',
        effectiveAt: DateTime(2026, 9),
        method: 'pen',
        insulin: 'Esempio',
        basal: 'Orario registrato',
      ),
    ],
    source: 'Sensore di prova',
    simulated: false,
    low: 70,
    high: 180,
  );
}

void main() {
  testWidgets('generates and opens day details on narrow screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 680);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    CareReportDay? sentToVisit;
    CareReport? openedForVisit;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(useMaterial3: true),
        home: Scaffold(
          body: CareReportPage(
            loadReport: () async => report(10),
            unit: GlucoseUnit.mmolL,
            onVisitDay: (report, day) => sentToVisit = day,
            onPrepareVisit: (report) => openedForVisit = report,
          ),
        ),
      ),
    );
    await tester.tap(find.text('Genera report'));
    await tester.pumpAndSettle();
    expect(find.text('Scarica PDF'), findsOneWidget);
    final prepare = find.text('Prepara la visita');
    await tester.ensureVisible(prepare);
    await tester.tap(prepare);
    await tester.pumpAndSettle();
    expect(openedForVisit?.readings, isNotEmpty);
    expect(find.text('Andamenti ricorrenti'), findsOneWidget);
    expect(find.text('Glicemia media per ora'), findsOneWidget);
    expect(find.text('Glicata stimata (GMI)'), findsOneWidget);
    final week = find.widgetWithText(ChoiceChip, '7 giorni');
    await tester.ensureVisible(week);
    await tester.tap(week);
    await tester.pumpAndSettle();
    expect(tester.widget<ChoiceChip>(week).selected, isTrue);
    expect(find.textContaining('negli ultimi 7 giorni'), findsOneWidget);
    expect(
      find.textContaining('A 7 giorni il dato è indicativo'),
      findsOneWidget,
    );
    final hourlyChart = find.byKey(const ValueKey('hourly-report-chart'));
    await tester.ensureVisible(hourlyChart);
    await tester.pumpAndSettle();
    final rect = tester.getRect(hourlyChart);
    final firstPoint = rect.topLeft + const Offset(40, 77);
    await tester.tapAt(firstPoint);
    await tester.pumpAndSettle();
    final firstValue = find.text('00:00 · 8,6 mmol/L');
    expect(firstValue, findsOneWidget);
    expect(find.text('10 giorni con letture'), findsOneWidget);
    expect(tester.getBottomLeft(firstValue).dy, lessThan(firstPoint.dy));
    final nextPoint =
        rect.topLeft + Offset(40 + (rect.width - 55) * 13 / 23, 188);
    await tester.tapAt(nextPoint);
    await tester.pumpAndSettle();
    expect(firstValue, findsNothing);
    expect(find.text('13:00 · 5,0 mmol/L'), findsOneWidget);
    expect(find.text('1 giorno con letture'), findsOneWidget);
    await tester.tapAt(nextPoint);
    await tester.pumpAndSettle();
    expect(find.text('13:00 · 5,0 mmol/L'), findsNothing);
    final values = find.text('Valori orari e giorni con letture');
    await tester.ensureVisible(values);
    await tester.tap(values);
    await tester.pumpAndSettle();
    expect(find.textContaining(RegExp(r' · 10 giorni$')), findsWidgets);
    expect(find.textContaining(RegExp(r' · 1 giorno$')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(values);
    await tester.tap(values);
    await tester.pumpAndSettle();
    final day = find.text('01/12');
    await tester.ensureVisible(day);
    await tester.pumpAndSettle();
    await tester.tap(day);
    await tester.pumpAndSettle();
    expect(find.text('Terapia registrata'), findsOneWidget);
    final toVisit = find.text('Porta alla visita');
    await tester.ensureVisible(toVisit);
    await tester.tap(toVisit);
    await tester.pumpAndSettle();
    expect(sentToVisit?.date, DateTime(2026, 12, 1));
    expect(tester.takeException(), isNull);
  });
  test('builds a multi-page PDF with and without selective details', () async {
    final fixture = report(90);
    final defaultPdf = await buildCareReportPdf(fixture, GlucoseUnit.mgDl);
    final morePdf = await buildCareReportPdf(
      fixture,
      GlucoseUnit.mgDl,
      includeDiary: true,
      includeTherapy: true,
    );
    expect(String.fromCharCodes(defaultPdf.take(4)), '%PDF');
    expect(morePdf.length, greaterThan(defaultPdf.length));
  });
}
