// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';
import 'dart:convert';

import 'package:cgm_app/aidex_connection.dart';
import 'package:cgm_app/connections_page.dart';
import 'package:cgm_app/dexcom_connection.dart';
import 'package:cgm_app/glucose.dart';
import 'package:cgm_app/main.dart';
import 'package:cgm_app/monitor_notifications.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('A validated mobile session skips the account screen', (
    tester,
  ) async {
    const storage = FlutterSecureStorage();
    const key = 'dexcom.session.https://test.example';
    final id = List.filled(43, 'a').join();
    FlutterSecureStorage.setMockInitialValues({key: id});
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final paths = <String>[];
    final connection = DexcomConnection(
      Uri.parse('https://test.example'),
      sessionStorage: storage,
      client: MockClient((request) async {
        expect(request.headers['Authorization'], 'Bearer $id');
        expect(request.followRedirects, isFalse);
        paths.add(request.url.path);
        if (request.url.path.endsWith('/status')) {
          return http.Response('{"connected":true,"mode":"eu"}', 200);
        }
        return http.Response('', 204);
      }),
    );
    addTearDown(connection.dispose);
    await tester.runAsync(connection.restoreAccount);
    expect(connection.connected, isTrue);

    await tester.pumpWidget(
      CgmApp(
        preferences: preferences,
        source: const UnavailableGlucoseSource(),
        dexcom: connection,
        showAccountOnStart: true,
      ),
    );
    expect(find.text('Accedi al tuo account'), findsNothing);
    expect(find.text('Andamento del glucosio'), findsOneWidget);

    await tester.runAsync(() async {
      await connection.disconnect();
      expect(await storage.read(key: key), isNull);
    });
    expect(paths, ['/api/cgm/status', '/api/cgm/logout']);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test(
    'A saved Dexcom session is kept during a temporary backend outage',
    () async {
      const storage = FlutterSecureStorage();
      const key = 'dexcom.session.https://test.example';
      final id = List.filled(43, 'a').join();
      FlutterSecureStorage.setMockInitialValues({
        key: id,
        'dexcom.mode.https://test.example': 'sandbox',
      });
      final connection = DexcomConnection(
        Uri.parse('https://test.example'),
        sessionStorage: storage,
        client: MockClient((_) async => http.Response('{}', 503)),
      );
      addTearDown(connection.dispose);
      await connection.restoreAccount();
      expect(connection.connected, isTrue);
      expect(connection.sandbox, isTrue);
      expect(connection.message, isNotNull);
      expect(await storage.read(key: key), id);
    },
  );

  test('Cloud synchronization reads bounds and loses expired sessions without demo fallback', () async {
    var expired = false;
    final connection = DexcomConnection(
      Uri.parse('https://test.example'),
      client: MockClient((request) async {
        if (request.url.path.endsWith('/status')) {
          return http.Response('{"connected":true,"mode":"eu"}', 200);
        }
        if (expired) return http.Response('{}', 401);
        return http.Response(
          jsonEncode({
            'mode': 'eu',
            'readings': [
              {
                'timestamp': '2026-11-26T10:00:00Z',
                'mgDl': 39,
                'model': 'G7',
                'trend': 'flat',
              },
            ],
          }),
          200,
        );
      }),
    );
    addTearDown(connection.dispose);
    await connection.synchronize();
    expect(connection.connected, isTrue);
    expect(connection.history.single.display(GlucoseUnit.mgDl), '<40');
    expect(connection.history.single.model, 'G7');
    expired = true;
    await connection.synchronize();
    expect(connection.connected, isFalse);
    expect(connection.history, isEmpty);
    expect(connection.isSimulated, isFalse);
  });

  testWidgets('Dexcom shows only its own models, services and readings', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final calls = <MethodCall>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(MonitorNotifications.channel, (
      call,
    ) async {
      calls.add(call);
      return call.method == 'cloudStatus' ? true : null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(
        MonitorNotifications.channel,
        null,
      ),
    );
    final direct = AidexConnection(supported: true);
    final connection = DexcomConnection(
      Uri.parse('https://test.example'),
      client: MockClient(
        (request) async => request.url.path.endsWith('/logout')
            ? http.Response('', 204)
            : http.Response(
                request.url.path.endsWith('/status')
                    ? '{"connected":true,"mode":"sandbox"}'
                    : '{"mode":"sandbox","readings":[{"timestamp":"2026-11-26T10:00:00Z","mgDl":123,"model":"G7"}]}',
                200,
              ),
      ),
    );
    addTearDown(direct.dispose);
    addTearDown(connection.dispose);
    await connection.synchronize();
    await tester.pumpWidget(
      ListenableBuilder(
        listenable: connection,
        builder: (_, _) => CgmApp(
          preferences: preferences,
          source: direct,
          aidex: direct,
          dexcom: connection,
        ),
      ),
    );
    expect(find.text('123'), findsOneWidget);
    final notification = calls.singleWhere(
      (call) => call.method == 'cloudStatus',
    );
    expect(notification.arguments['sandbox'], isTrue);
    expect(notification.arguments['reading'], '123 mg/dL');
    expect(notification.arguments['points'], [
      [10800000, 123],
    ]);
    expect(calls.where((call) => call.method == 'notify'), isEmpty);
    expect(
      find.text('Ambiente di prova Dexcom · Dati simulati'),
      findsOneWidget,
    );
    expect(find.text('123'), findsOneWidget);
    expect(direct.history, isEmpty);
    expect(find.text('AiDEX / LinX'), findsNothing);
    await tester.tap(find.widgetWithText(NavigationDestination, 'Connessioni'));
    await tester.pumpAndSettle();
    expect(find.text('Dexcom Follow'), findsOneWidget);
    expect(find.text('Abbott LibreLinkUp'), findsNothing);
    expect(find.text('AiDEX / LinX'), findsNothing);
    expect(
      tester
          .widget<DropdownButton<SensorModel>>(
            find.byType(DropdownButton<SensorModel>),
          )
          .items!
          .every((item) => item.value!.dexcom),
      isTrue,
    );
    await tester.tap(find.widgetWithText(NavigationDestination, 'Andamento'));
    await tester.pumpAndSettle();
    await connection.disconnect();
    await tester.pumpAndSettle();
    expect(find.text('123'), findsNothing);
    expect(find.text('Nessuna lettura disponibile'), findsOneWidget);
    expect(calls.any((call) => call.method == 'stopCloudStatus'), isTrue);
  });

  testWidgets('Startup renders before Dexcom has returned glucose history', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final status = Completer<http.Response>();
    final readings = Completer<http.Response>();
    final connection = DexcomConnection(
      Uri.parse('https://test.example'),
      client: MockClient(
        (request) => request.url.path.endsWith('/status')
            ? status.future
            : readings.future,
      ),
    );
    addTearDown(connection.dispose);
    final restore = connection.restoreAccount(includeReadings: true);
    await tester.pumpWidget(
      ListenableBuilder(
        listenable: connection,
        builder: (_, _) => CgmApp(
          preferences: preferences,
          source: const UnavailableGlucoseSource(),
          dexcom: connection,
          showAccountOnStart: true,
        ),
      ),
    );
    expect(find.text('Ripristino accesso Dexcom…'), findsOneWidget);
    status.complete(http.Response('{"mode":"sandbox","connected":true}', 200));
    await tester.pump();
    expect(find.text('Andamento del glucosio'), findsOneWidget);
    expect(find.text('In attesa delle letture…'), findsOneWidget);
    readings.complete(http.Response('{"mode":"sandbox","readings":[]}', 200));
    await restore;
    await tester.pumpAndSettle();
  });

  testWidgets(
    'A selected external workspace remembers appearance after reopening',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'activeClinicalService': 'libreView',
        'sensorModel': 'g7',
      });
      final preferences = await SharedPreferences.getInstance();
      final connection = AidexConnection(supported: true);
      addTearDown(connection.dispose);
      Widget app() => CgmApp(
        preferences: preferences,
        source: connection,
        aidex: connection,
        showAccountOnStart: true,
      );
      await tester.pumpWidget(app());
      await tester.tap(
        find.widgetWithText(NavigationDestination, 'Preferenze'),
      );
      await tester.pumpAndSettle();
      final lightTheme = find.widgetWithText(ChoiceChip, 'Chiaro').first;
      await tester.tap(lightTheme);
      final unit = find.widgetWithText(ChoiceChip, 'mmol/L');
      await Scrollable.ensureVisible(tester.element(unit), alignment: .35);
      await tester.pumpAndSettle();
      await tester.tap(unit);
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox.shrink());
      await preferences.reload();
      await tester.pumpWidget(app());
      expect(
        find.text('Abbott LibreView · Accesso gestito nel browser.'),
        findsOneWidget,
      );
      await tester.tap(
        find.widgetWithText(NavigationDestination, 'Preferenze'),
      );
      await tester.pumpAndSettle();
      expect(preferences.getBool('light'), isTrue);
      expect(
        tester
            .widget<ChoiceChip>(
              find.widgetWithText(ChoiceChip, 'Chiaro').first,
            )
            .selected,
        isTrue,
      );
      expect(tester.widget<ChoiceChip>(unit).selected, isTrue);
      await tester.tap(
        find.widgetWithText(NavigationDestination, 'Connessioni'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Abbott LibreLinkUp'), findsOneWidget);
      expect(find.text('Dexcom Follow'), findsNothing);
      expect(find.text('AiDEX / LinX'), findsNothing);
    },
  );

  testWidgets('Dexcom activates Android status before the first reading', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'clinicalService': ClinicalService.clarity.name,
    });
    final preferences = await SharedPreferences.getInstance();
    final calls = <Map<Object?, Object?>>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(MonitorNotifications.channel, (
      call,
    ) async {
      if (call.method == 'cloudStatus') {
        calls.add(call.arguments as Map<Object?, Object?>);
        return true;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(
        MonitorNotifications.channel,
        null,
      ),
    );
    final connection = DexcomConnection(
      Uri.parse('https://test.example'),
      client: MockClient(
        (request) async => request.url.path.endsWith('/status')
            ? http.Response('{"connected":true,"mode":"sandbox"}', 200)
            : http.Response(
                '{"mode":"sandbox","readings":[{"timestamp":"2026-11-26T10:05:00Z","mgDl":122}]}',
                200,
              ),
      ),
    );
    addTearDown(connection.dispose);
    await connection.synchronize(includeReadings: false);
    await tester.pumpWidget(
      ListenableBuilder(
        listenable: connection,
        builder: (_, _) => CgmApp(
          preferences: preferences,
          source: const UnavailableGlucoseSource(),
          dexcom: connection,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(calls.single['origin'], 'https://test.example');
    expect(calls.single['reading'], isNull);
    expect(calls.single['checkedAt'], isNull);

    await connection.synchronize();
    await tester.pumpAndSettle();
    expect(calls.last['reading'], '122 mg/dL');
    expect(calls.last['checkedAt'], isA<int>());
    expect(
      calls.last['time'],
      DateTime.utc(2026, 11, 26, 10, 5).millisecondsSinceEpoch,
    );
  });

  testWidgets('Dexcom updates on a foreground interval and on resume', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    var downloads = 0;
    final connection = DexcomConnection(
      Uri.parse('https://test.example'),
      client: MockClient((request) async {
        if (request.url.path.endsWith('/status')) {
          return http.Response('{"connected":true,"mode":"sandbox"}', 200);
        }
        downloads++;
        return http.Response(
          '{"mode":"sandbox","readings":[{"timestamp":"2026-11-26T10:0$downloads:00Z","mgDl":${120 + downloads}}]}',
          200,
        );
      }),
    );
    addTearDown(connection.dispose);
    await connection.synchronize();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(
      ListenableBuilder(
        listenable: connection,
        builder: (_, _) => CgmApp(
          preferences: preferences,
          source: const UnavailableGlucoseSource(),
          dexcom: connection,
        ),
      ),
    );
    expect(find.text('121'), findsOneWidget);
    expect(find.textContaining('Ultimo controllo Dexcom'), findsOneWidget);
    await tester.pump(const Duration(minutes: 5));
    await tester.pumpAndSettle();
    expect(downloads, 2);
    expect(find.text('122'), findsOneWidget);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump(const Duration(minutes: 5));
    expect(downloads, 2);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(downloads, 3);
    expect(find.text('123'), findsOneWidget);
  });

  testWidgets('Sensor selection changes available services and persists', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      CgmApp(
        preferences: preferences,
        source: const UnavailableGlucoseSource(),
      ),
    );
    await tester.tap(find.text('Configura connessione'));
    await tester.pumpAndSettle();
    expect(find.text('Apri Clarity'), findsOneWidget);
    await tester.tap(find.byType(DropdownButton<SensorModel>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('FreeStyle Libre 3 / 3 Plus').last);
    await tester.pumpAndSettle();
    expect(preferences.getString('sensorModel'), SensorModel.libre3.name);
    expect(find.text('Apri Clarity'), findsNothing);
    expect(find.text('Apri LibreView'), findsOneWidget);
  });

  testWidgets(
    'The app accent uses HSL and one default without changing the chart',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'accent': 2,
        'chartAccent': 0xff22aa88,
        'savedColors': ['#123456'],
      });
      final preferences = await SharedPreferences.getInstance();
      await tester.pumpWidget(
        CgmApp(
          preferences: preferences,
          source: const UnavailableGlucoseSource(),
        ),
      );
      await tester.tap(
        find.widgetWithText(NavigationDestination, 'Preferenze'),
      );
      await tester.pumpAndSettle();
      final defaultAccent = find.widgetWithText(
        ChoiceChip,
        'Verde acqua predefinito',
      );
      expect(tester.widget<ChoiceChip>(defaultAccent).selected, isFalse);
      final coralWidgetAccent = find.widgetWithText(ChoiceChip, 'Corallo');
      expect(coralWidgetAccent, findsOneWidget);
      expect(tester.widget<ChoiceChip>(coralWidgetAccent).selected, isFalse);

      await tester.tap(
        find.widgetWithText(OutlinedButton, 'Personalizza colore dell’app'),
      );
      await tester.pumpAndSettle();
      final hexField = find.byType(TextFormField);
      expect(
        tester.widget<TextFormField>(hexField).controller!.text,
        '#FFAB93',
      );
      expect(find.byKey(const ValueKey('hsl-plane')), findsOneWidget);
      final swatch = find.widgetWithText(InputChip, '#123456');
      await tester.ensureVisible(swatch);
      await tester.pumpAndSettle();
      await tester.tap(swatch);
      await tester.tap(find.text('Applica'));
      await tester.pumpAndSettle();
      expect(preferences.getInt('customAccent'), 0xff123456);

      await tester.tap(defaultAccent);
      await tester.pumpAndSettle();
      expect(tester.widget<ChoiceChip>(defaultAccent).selected, isTrue);
      expect(preferences.getInt('customAccent'), 0xff78e5bf);
      expect(preferences.getInt('chartAccent'), 0xff22aa88);
    },
  );

  testWidgets('Custom graph color validates the hex code and saves it', (
    tester,
  ) async {
    const saved = ['#123456', '#00FF00', '#FF0000', '#0000FF'];
    SharedPreferences.setMockInitialValues({'savedColors': saved});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      CgmApp(
        preferences: preferences,
        source: DemoGlucoseSource(DateTime(2026, 11, 26)),
      ),
    );
    await tester.tap(find.widgetWithText(NavigationDestination, 'Preferenze'));
    await tester.pumpAndSettle();
    final graphColor = find.widgetWithText(
      OutlinedButton,
      'Colore del grafico',
    );
    await Scrollable.ensureVisible(tester.element(graphColor), alignment: .35);
    await tester.pumpAndSettle();
    await tester.tap(graphColor);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'BAD');
    await tester.tap(find.text('Applica'));
    await tester.pumpAndSettle();
    expect(find.text('Inserisci sei cifre esadecimali.'), findsOneWidget);
    final plane = find.byKey(const ValueKey('hsl-plane'));
    await tester.ensureVisible(plane);
    await tester.pumpAndSettle();
    final bounds = tester.getRect(plane);
    await tester.tapAt(Offset(bounds.right - 1, bounds.center.dy));
    await tester.pumpAndSettle();
    final hexField = find.byType(TextFormField);
    expect(
      tester.widget<TextFormField>(hexField).controller!.text,
      isNot('#78E5BF'),
    );
    await tester.enterText(hexField, '#A840FF');
    final saveColor = find.widgetWithText(TextButton, 'Salva colore');
    await tester.ensureVisible(saveColor);
    await tester.pumpAndSettle();
    await tester.tap(saveColor);
    await tester.pumpAndSettle();
    expect(preferences.getStringList('savedColors'), [...saved, '#A840FF']);
    expect(tester.widget<TextButton>(saveColor).onPressed, isNull);
    await tester.tap(find.text('Applica'));
    await tester.pumpAndSettle();
    expect(preferences.getInt('chartAccent'), 0xffa840ff);

    await tester.tap(graphColor);
    await tester.pumpAndSettle();
    final swatch = find.widgetWithText(InputChip, '#123456');
    await tester.ensureVisible(swatch);
    await tester.pumpAndSettle();
    await tester.tap(swatch);
    await tester.pumpAndSettle();
    expect(tester.widget<TextFormField>(hexField).controller!.text, '#123456');
    await tester.tap(find.text('Applica'));
    await tester.pumpAndSettle();
    expect(preferences.getInt('chartAccent'), 0xff123456);
  });
}
