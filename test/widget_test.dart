// SPDX-License-Identifier: GPL-3.0-only

import 'package:cgm_app/glucose.dart';
import 'package:cgm_app/main.dart';
import 'package:cgm_app/monitor_notifications.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
    'Alert rows keep independent settings and use Android vibration',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 780));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      SharedPreferences.setMockInitialValues({
        'tone.low': 'chime',
        'tone.high': 'silent',
      });
      final prefs = await SharedPreferences.getInstance();
      final messenger = tester.binding.defaultBinaryMessenger;
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(MonitorNotifications.channel, (
        call,
      ) async {
        calls.add(call);
        if (call.method == 'pickSound') {
          return {'uri': 'content://fixtures/audio', 'name': 'dent.wav'};
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(
          MonitorNotifications.channel,
          null,
        ),
      );
      final source = DemoGlucoseSource(DateTime(2026, 11, 26, 10));
      await tester.pumpWidget(CgmApp(preferences: prefs, source: source));

      await tester.tap(find.text('12 h'));
      await tester.pumpAndSettle();
      expect(prefs.getInt('hours'), 12);
      await tester.tap(
        find.widgetWithText(NavigationDestination, 'Preferenze'),
      );
      await tester.pumpAndSettle();

      final row = find.widgetWithText(ListTile, DemoAlert.low.label);
      await _tap(tester, row);
      final mode = find.byType(DropdownButton<AlertMode>);
      final tone = find.byType(DropdownButton<AlertTone>);
      expect(
        tester.widget<DropdownButton<AlertMode>>(mode).value,
        AlertMode.soundAndVibration,
      );
      expect(
        tester.widget<DropdownButton<AlertTone>>(tone).value,
        AlertTone.chime,
      );

      await _tap(tester, find.text('Scegli file audio'));
      expect(prefs.getString('tone.low'), 'local');
      expect(prefs.getString('alertFileName.low'), 'dent.wav');
      tester.widget<DropdownButton<AlertMode>>(mode).onChanged!(
        AlertMode.vibrationOnly,
      );
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Prova avviso'));
      expect(calls.where((call) => call.method == 'vibrate'), hasLength(1));
      expect(find.text(DemoAlert.low.message), findsOneWidget);

      await _tap(tester, find.text('Attiva avviso'));
      expect(prefs.getBool('alert.low'), isFalse);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Prova avviso'),
            )
            .onPressed,
        isNull,
      );

      await tester.tap(find.byTooltip('Indietro'));
      await tester.pumpAndSettle();
      await _tap(tester, find.widgetWithText(ListTile, DemoAlert.high.label));
      expect(
        tester.widget<DropdownButton<AlertMode>>(mode).value,
        AlertMode.visualOnly,
      );
      expect(prefs.getString('alertMode.low'), 'vibrationOnly');
    },
  );

  testWidgets(
    'Guided profile locks preset settings until advanced is confirmed',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'alertsAdvanced': false,
        'low': 85,
        'high': 160,
      });
      final prefs = await SharedPreferences.getInstance();
      await tester.pumpWidget(
        CgmApp(
          preferences: prefs,
          source: DemoGlucoseSource(DateTime(2026, 11, 26, 10)),
        ),
      );
      await tester.tap(
        find.widgetWithText(NavigationDestination, 'Preferenze'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Fascia preimpostata · 70–180 mg/dL'), findsOneWidget);
      await _tap(
        tester,
        find.widgetWithText(ListTile, DemoAlert.urgentLow.label),
      );
      final enabled = find.widgetWithText(SwitchListTile, 'Attiva avviso');
      expect(tester.widget<SwitchListTile>(enabled).onChanged, isNull);
      final tone = find.byType(DropdownButton<AlertTone>);
      expect(
        tester.widget<DropdownButton<AlertTone>>(tone).value,
        AlertTone.urgent,
      );
      expect(tester.widget<DropdownButton<AlertTone>>(tone).onChanged, isNull);
      expect(find.textContaining('Volume della prova'), findsNothing);
      await tester.tap(find.byTooltip('Indietro'));
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Utente avanzato'));
      await _tap(tester, find.text('Passa ad avanzato'));
      expect(prefs.getBool('alertsAdvanced'), isTrue);
      expect(
        find.text('Fascia del grafico · minimo · 85 mg/dL'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Advanced urgent alert ignores earlier mute settings and posts a test notification',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'alertsAdvanced': true,
        'alerts': false,
        'alert.urgentLow': false,
        'alertMode.urgentLow': 'visualOnly',
        'monitorUrgentLow': 40,
        'alertVolume': 0.0,
      });
      final preferences = await SharedPreferences.getInstance();
      final calls = <MethodCall>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(MonitorNotifications.channel, (
        call,
      ) async {
        calls.add(call);
        return call.method == 'requestPermission' ? true : null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(
          MonitorNotifications.channel,
          null,
        ),
      );
      await tester.pumpWidget(
        CgmApp(
          preferences: preferences,
          source: DemoGlucoseSource(DateTime(2026, 11, 30)),
        ),
      );
      await _tap(
        tester,
        find.widgetWithText(NavigationDestination, 'Preferenze'),
      );
      await _tap(
        tester,
        find.widgetWithText(ListTile, DemoAlert.urgentLow.label),
      );
      final enabled = tester.widget<SwitchListTile>(
        find.widgetWithText(SwitchListTile, 'Attiva avviso'),
      );
      expect(enabled.value, isTrue);
      expect(enabled.onChanged, isNull);
      final mode = tester.widget<DropdownButton<AlertMode>>(
        find.byType(DropdownButton<AlertMode>),
      );
      expect(mode.value, AlertMode.soundAndVibration);
      expect(mode.onChanged, isNull);
      expect(find.byType(Slider), findsNothing);
      expect(
        tester
            .widget<DropdownButton<AlertTone>>(
              find.byType(DropdownButton<AlertTone>),
            )
            .onChanged,
        isNotNull,
      );
      await _tap(tester, find.text('Prova notifica Android'));
      final notification = calls.singleWhere((call) => call.method == 'notify');
      expect(notification.arguments['tone'], 'urgent');
      expect(notification.arguments['vibrate'], isTrue);
      expect(notification.arguments['simulation'], isTrue);
    },
  );

  test('Only new current samples produce glucose alerts and end differs from disconnect', () {
    final tracker = SensorAlertTracker();
    final start = DateTime(2026, 11, 30, 10);
    List<DemoAlert> update({
      int? value,
      int minute = 0,
      bool active = true,
      bool ended = false,
    }) {
      return tracker.update(
        hasSession: active,
        sessionEnded: ended,
        current: value == null
            ? null
            : GlucoseReading(start.add(Duration(minutes: minute)), value),
        low: 70,
        high: 180,
      );
    }

    expect(update(), isEmpty);
    expect(update(value: 65), [DemoAlert.started, DemoAlert.low]);
    expect(update(value: 50), isEmpty);
    expect(update(value: 51, minute: 1), isEmpty);
    expect(update(value: 50, minute: 2), [DemoAlert.urgentLow]);
    expect(update(value: 48, minute: 3), isEmpty);
    expect(update(), [DemoAlert.signal]);
    expect(update(), isEmpty);
    expect(update(value: 190, minute: 4), [DemoAlert.high]);
    expect(update(ended: true), [DemoAlert.sensor]);
    expect(update(ended: true), isEmpty);
    expect(update(active: false), isEmpty);
    expect(update(value: 115, minute: 5), [DemoAlert.started]);
    expect(update(active: false), [DemoAlert.stopped]);
  });
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}
