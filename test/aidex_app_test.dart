// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';

import 'package:cgm_app/aidex_connection.dart';
import 'package:cgm_app/connections_page.dart';
import 'package:cgm_app/main.dart';
import 'package:cgm_app/monitor_notifications.dart';
import 'package:cgm_core/cgm_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _candidate = DiscoveredSensor(
  driverId: 'aidex',
  deviceId: 'fixture',
  displayName: 'LinX',
  storageKey: 'fixture',
  rssi: -55,
  capabilities: CgmCapabilities(
    supportsDirectBle: true,
    supportsAutoUpdateControl: true,
  ),
  metadata: {'serial': 'FIXTURE123'},
);

void main() {
  testWidgets('Production opens on account selection and permits local use', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    SharedPreferences.setMockInitialValues({'clinicalService': 'pancares'});
    final preferences = await SharedPreferences.getInstance();
    final connection = AidexConnection(driver: _Driver(), supported: false);
    addTearDown(connection.dispose);
    Widget production() => CgmApp(
      preferences: preferences,
      source: connection,
      aidex: connection,
      showAccountOnStart: true,
    );

    await tester.pumpWidget(production());
    expect(find.text('Accedi al tuo account'), findsOneWidget);
    for (final service in ClinicalService.values) {
      expect(
        find.widgetWithText(OutlinedButton, service.label),
        findsOneWidget,
      );
    }
    expect(
      find.widgetWithText(FilledButton, 'Accedi a MicroTech Pancares'),
      findsOneWidget,
    );
    await tester.tap(
      find.widgetWithText(OutlinedButton, ClinicalService.clarity.label),
    );
    await tester.pumpAndSettle();
    expect(preferences.getString('clinicalService'), 'clarity');
    expect(
      find.widgetWithText(FilledButton, 'Accedi a Dexcom Clarity'),
      findsOneWidget,
    );
    expect(find.byType(TextField), findsNothing);
    expect(find.byType(NavigationBar), findsNothing);
    final continueButton = find.widgetWithText(
      TextButton,
      'Continua senza account',
    );
    await tester.ensureVisible(continueButton);
    await tester.pumpAndSettle();
    await tester.tap(continueButton);
    await tester.pumpAndSettle();
    expect(find.text('Andamento del glucosio'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(production());
    expect(find.text('Accedi al tuo account'), findsOneWidget);
  });

  testWidgets('drawer opens the report, label and favorites directly', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 680));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final connection = AidexConnection(driver: _Driver(), supported: false);
    addTearDown(connection.dispose);
    await tester.pumpWidget(
      CgmApp(preferences: preferences, source: connection, aidex: connection),
    );
    await tester.pumpAndSettle();

    Future<void> open(String title) async {
      await tester.tap(find.byType(DrawerButton));
      await tester.pumpAndSettle();
      final item = find.descendant(
        of: find.byType(Drawer),
        matching: find.text(title),
      );
      await tester.ensureVisible(item);
      await tester.tap(item);
      await tester.pumpAndSettle();
    }

    await open('Report 90 giorni');
    expect(find.text('Genera report'), findsOneWidget);
    await open('Prepara la visita');
    expect(find.text('Domande per la visita'), findsOneWidget);

    await open('Leggi etichetta');
    expect(find.text('Usa valore'), findsOneWidget);
    await tester.tap(find.text('Per 100 ml'));
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Bevanda di prova');
    await tester.enterText(fields.at(1), '8,5');
    await tester.enterText(fields.at(2), '200');
    await tester.pumpAndSettle();
    expect(find.text('17 g di carboidrati'), findsOneWidget);
    await tester.tap(find.text('Per 100 g'));
    await tester.pumpAndSettle();
    expect(find.text('17 g di carboidrati'), findsNothing);
    expect(
      find.text('Inserisci i valori in g per il nuovo calcolo.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Per 100 ml'));
    await tester.pumpAndSettle();
    await tester.enterText(fields.at(1), '8,5');
    await tester.enterText(fields.at(2), '200');
    await tester.pumpAndSettle();
    expect(find.text('17 g di carboidrati'), findsOneWidget);
    await tester.tap(find.text('Usa valore'));
    await tester.pumpAndSettle();
    expect(find.text('17 g'), findsOneWidget);

    await open('Pasti preferiti');
    expect(find.text('Pasti preferiti'), findsOneWidget);
    await tester.tap(find.byTooltip('Chiudi preferiti'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('Navigation adapts without changing the selected page', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final connection = AidexConnection(driver: _Driver(), supported: false);
    addTearDown(connection.dispose);

    await tester.pumpWidget(
      CgmApp(
        preferences: preferences,
        source: connection,
        aidex: connection,
        showAccountOnStart: true,
      ),
    );
    expect(find.byType(NavigationRail), findsNothing);
    final signIn = find.widgetWithText(FilledButton, 'Accedi');
    expect(tester.widget<FilledButton>(signIn).onPressed, isNull);
    await tester.tap(find.text('Continua senza account'));
    await tester.pumpAndSettle();

    final rail = find.byType(NavigationRail);
    expect(rail, findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    await tester.tap(
      find.descendant(of: rail, matching: find.text('Preferenze')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Aspetto e letture'), findsOneWidget);

    await tester.binding.setSurfaceSize(const Size(390, 800));
    await tester.pumpAndSettle();
    expect(rail, findsNothing);
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      1,
    );
    expect(find.text('Aspetto e letture'), findsOneWidget);
  });

  testWidgets(
    'Remembers the official clinical portal without enabling uploads',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final connection = AidexConnection(driver: _Driver(), supported: false);
      addTearDown(connection.dispose);
      await tester.pumpWidget(
        CgmApp(preferences: preferences, source: connection, aidex: connection),
      );
      await tester.tap(find.text('Configura connessione'));
      await tester.pumpAndSettle();
      final libreView = find.widgetWithText(
        ChoiceChip,
        ClinicalService.libreView.label,
      );
      await tester.ensureVisible(libreView);
      expect(find.text('Dexcom Clarity'), findsOneWidget);
      expect(find.text('Medtronic CareLink'), findsOneWidget);
      expect(find.text('MicroTech Pancares'), findsOneWidget);
      await tester.tap(libreView);
      await tester.pumpAndSettle();
      expect(tester.widget<ChoiceChip>(libreView).selected, isTrue);
      await tester.ensureVisible(find.text('Accedi a Abbott LibreView'));
      expect(preferences.getString('clinicalService'), 'libreView');
      expect(find.text('Accedi a Abbott LibreView'), findsOneWidget);
      expect(
        find.textContaining('Il caricamento da GlucoFree'),
        findsOneWidget,
      );
      expect(find.byType(TextField), findsNothing);
      for (final name in [
        'Dexcom Follow',
        'Abbott LibreLinkUp',
        'Medtronic CareLink Connect',
        'MicroTech LinX Share/Follow',
      ]) {
        expect(find.widgetWithText(ExpansionTile, name), findsOneWidget);
      }
      final follow = find.text('Dexcom Follow');
      await tester.ensureVisible(follow);
      await tester.pumpAndSettle();
      await tester.tap(follow);
      await tester.pumpAndSettle();
      expect(find.text('Guida Dexcom Follow'), findsOneWidget);
    },
  );

  testWidgets(
    'AiDEX readings reach the main dashboard and become historical after signal loss',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final driver = _Driver();
      final connection = AidexConnection(driver: driver, supported: true);
      addTearDown(connection.dispose);
      final calls = <MethodCall>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(MonitorNotifications.channel, (
        call,
      ) async {
        calls.add(call);
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(
          MonitorNotifications.channel,
          null,
        ),
      );
      await tester.pumpWidget(
        ListenableBuilder(
          listenable: connection,
          builder: (_, _) => CgmApp(
            preferences: preferences,
            source: connection,
            aidex: connection,
          ),
        ),
      );
      expect(find.text('Nessuna lettura disponibile'), findsOneWidget);
      expect(find.text('Demo'), findsNothing);
      await tester.tap(find.text('Configura connessione'));
      await tester.pumpAndSettle();
      expect(find.text('AiDEX / LinX'), findsOneWidget);
      expect(find.text('Dexcom G7'), findsNothing);
      await tester.enterText(find.byType(TextField), 'fixture123');
      await tester.tap(find.text('Cerca sensore'));
      driver.candidates.add(_candidate);
      unawaited(driver.candidates.close());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Abbina sensore'));
      await tester.pumpAndSettle();
      expect(
        driver.selected?.metadata[cgmAllowSessionActivationMetadataKey],
        'false',
      );
      expect(driver.selected?.capabilities.supportsAutoUpdateControl, isFalse);
      await tester.tap(find.widgetWithText(NavigationDestination, 'Andamento'));
      await tester.pumpAndSettle();
      expect(find.text('In attesa delle letture…'), findsOneWidget);
      expect(find.textContaining('Abbinamento in corso'), findsOneWidget);
      driver.session.updates.add(
        driver.session.currentSnapshot.copyWith(stage: CgmSyncStage.ready),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Abbinamento riuscito. Attendo la prima lettura.'),
        findsOneWidget,
      );
      expect(connection.hasCurrentReading, isFalse);
      expect(calls.where((call) => call.method == 'notify'), isEmpty);
      final reading = CgmReading(
        valueMgdl: 39,
        source: CgmRecordSource.vendor,
        recordedAt: DateTime.now(),
      );
      driver.session.updates.add(
        driver.session.currentSnapshot.copyWith(
          stage: CgmSyncStage.ready,
          latestReading: reading,
          history: [reading],
        ),
      );
      await tester.pumpAndSettle();
      expect(connection.history, hasLength(1));
      expect(find.text('39'), findsOneWidget);
      expect(find.text('Ultima lettura'), findsOneWidget);
      expect(
        calls
            .where((call) => call.method == 'notify')
            .map((call) => call.arguments['type']),
        ['started', 'urgentLow'],
      );
      final status = calls.lastWhere((call) => call.method == 'status');
      expect(status.arguments['reading'], '39 mg/dL');
      expect(status.arguments['points'], hasLength(1));

      driver.session.updates.add(
        driver.session.currentSnapshot.copyWith(
          stage: CgmSyncStage.ready,
          latestReading: reading,
          health: const CgmHealthSnapshot(signalLost: true),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Segnale Bluetooth perso.'), findsOneWidget);
      expect(find.text('Ultima lettura disponibile'), findsOneWidget);
      expect(
        find.text('Il valore mostrato è storico. Attendi una nuova lettura.'),
        findsOneWidget,
      );

      driver.session.updates.add(
        driver.session.currentSnapshot.copyWith(
          stage: CgmSyncStage.ready,
          latestReading: reading,
          history: [reading],
        ),
      );
      await tester.pumpAndSettle();
      expect(connection.hasCurrentReading, isTrue);
      expect(connection.history, hasLength(1));
      expect(find.text('Sensore collegato.'), findsOneWidget);

      await connection.disconnect();
      await tester.pumpAndSettle();
      expect(find.text('39'), findsNothing);
      expect(find.text('Sensore disconnesso.'), findsOneWidget);
      expect(
        calls
            .where((call) => call.method == 'notify')
            .map((call) => call.arguments['type']),
        ['started', 'urgentLow', 'signal', 'stopped'],
      );
      expect(calls.last.method, 'stopStatus');
    },
  );
}

class _Driver implements CgmDriver {
  @override
  String get driverId => 'aidex';
  final candidates = StreamController<DiscoveredSensor>();
  final session = _Session();
  DiscoveredSensor? selected;

  @override
  Stream<DiscoveredSensor> scan({
    Duration? timeout,
    bool allowDuplicates = true,
  }) => candidates.stream;

  @override
  Future<CgmSession> connect(DiscoveredSensor sensor) async {
    selected = sensor;
    return session;
  }
}

class _Session implements CgmSession {
  final updates = StreamController<CgmSessionSnapshot>.broadcast(sync: true);

  @override
  Stream<CgmSessionSnapshot> get snapshots => updates.stream;

  @override
  CgmSessionSnapshot get currentSnapshot => const CgmSessionSnapshot(
    stage: CgmSyncStage.bonding,
    statusText: 'fixture',
    sensor: _candidate,
    capabilities: CgmCapabilities(),
  );

  @override
  Future<void> disconnect() async {
    unawaited(updates.close());
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
