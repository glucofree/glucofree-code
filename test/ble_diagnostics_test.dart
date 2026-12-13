// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';

import 'package:bluetooth_low_energy/bluetooth_low_energy.dart';
import 'package:cgm_app/ble_diagnostics.dart';
import 'package:cgm_app/glucose.dart';
import 'package:cgm_app/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide ConnectionState;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test(
    'Recognizes Dexcom service or manufacturer ID, never device names alone',
    () {
      final service = UUID.fromString('0000febc-0000-1000-8000-00805f9b34fb');
      expect(
        isDexcomAdvertisement(Advertisement(serviceUUIDs: [service])),
        isTrue,
      );
      expect(
        isDexcomAdvertisement(
          Advertisement(serviceData: {service: Uint8List(0)}),
        ),
        isTrue,
      );
      expect(
        isDexcomAdvertisement(
          Advertisement(
            manufacturerSpecificData: [
              ManufacturerSpecificData(id: 0x00d0, data: Uint8List(0)),
            ],
          ),
        ),
        isTrue,
      );
      expect(
        isDexcomAdvertisement(
          Advertisement(
            name: 'Dexcom',
            manufacturerSpecificData: [
              ManufacturerSpecificData(id: 0x004c, data: Uint8List(0)),
            ],
          ),
        ),
        isFalse,
      );
    },
  );

  testWidgets(
    'Shows Android diagnostics only in the opted-in test configuration',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await tester.pumpWidget(
        CgmApp(preferences: prefs, source: const UnavailableGlucoseSource()),
      );
      await tester.tap(find.text('Configura connessione'));
      await tester.pumpAndSettle();
      final button = find.text('Diagnostica Bluetooth');
      if (const bool.fromEnvironment('CGM_BLE_DIAGNOSTICS')) {
        expect(button, findsOneWidget);
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(find.text('Avvia ricerca'), findsOneWidget);
        expect(find.textContaining('non riceve letture'), findsOneWidget);
      } else {
        expect(button, findsNothing);
      }
    },
  );

  for (final scenario in ['connected', 'rejected', 'timeout', 'gatt timeout']) {
    testWidgets('Runs and closes a single BLE attempt: $scenario', (
      tester,
    ) async {
      final device = _Peripheral();
      final central = _DiagnosticCentral(device);
      addTearDown(central.close);
      await tester.pumpWidget(
        MaterialApp(home: BleDiagnostics(central: central)),
      );
      await tester.tap(find.text('Avvia ricerca'));
      await tester.pump();
      central.discoveries.add(
        DiscoveredEventArgs(
          device,
          -57,
          Advertisement(
            serviceUUIDs: [
              UUID.fromString('0000febc-0000-1000-8000-00805f9b34fb'),
            ],
          ),
        ),
      );
      await tester.pump();
      final attempt = find.widgetWithText(OutlinedButton, 'Prova connessione');
      expect(tester.widget<OutlinedButton>(attempt).onPressed, isNull);
      await tester.tap(find.text('Interrompi'));
      await tester.pump();
      expect(central.stopDiscoveryCalls, 1);
      expect(find.text('Ricerca interrotta.'), findsOneWidget);
      await tester.tap(attempt);
      await tester.pump();
      expect(central.connectCalls, 1);
      expect(central.stopDiscoveryCalls, 1);

      switch (scenario) {
        case 'connected':
        case 'gatt timeout':
          central.connectResult.complete();
          await tester.pump();
          expect(central.disconnectCalls, 0);
          expect(central.discoverCalls, 0);
          central.connections.add(
            PeripheralConnectionStateChangedEventArgs(
              device,
              ConnectionState.connected,
            ),
          );
          await tester.pump();
          expect(central.discoverCalls, 1);
          if (scenario == 'connected') {
            central.discoveryResult.complete([]);
            await tester.pumpAndSettle();
            expect(
              find.textContaining('servizi GATT rilevati: 0'),
              findsOneWidget,
            );
            expect(
              find.textContaining('Abbinamento non avviato'),
              findsOneWidget,
            );
          } else {
            await tester.pump(const Duration(seconds: 11));
            await tester.pumpAndSettle();
            expect(
              find.textContaining('scaduto durante la ricerca dei servizi'),
              findsOneWidget,
            );
          }
          expect(central.disconnectCalls, 1);
          if (scenario == 'connected') {
            String? copied;
            final messenger = tester.binding.defaultBinaryMessenger;
            messenger.setMockMethodCallHandler(SystemChannels.platform, (
              call,
            ) async {
              if (call.method == 'Clipboard.setData') {
                copied = (call.arguments as Map)['text'] as String;
              }
              return null;
            });
            addTearDown(
              () => messenger.setMockMethodCallHandler(
                SystemChannels.platform,
                null,
              ),
            );
            await tester.tap(find.text('Mostra log'));
            await tester.pumpAndSettle();
            await tester.tap(find.text('Copia log'));
            await tester.pumpAndSettle();
            expect(copied, contains('Android: collegamento connesso'));
            expect(copied, contains('Autenticazione Dexcom: non avviata'));
            expect(copied, contains('Chiusura: richiesta completata'));
            expect(copied, isNot(contains(device.uuid.toString())));
          }
        case 'rejected':
          central.connectResult.completeError(
            PlatformException(
              code: 'IllegalStateException',
              message: 'Connect failed with status: 133',
            ),
          );
          central.connections.add(
            PeripheralConnectionStateChangedEventArgs(
              device,
              ConnectionState.disconnected,
            ),
          );
          await tester.pumpAndSettle();
          expect(find.textContaining('stato GATT 133'), findsOneWidget);
          expect(central.disconnectCalls, 0);
        default:
          await tester.pump(const Duration(seconds: 16));
          await tester.pumpAndSettle();
          expect(find.textContaining('Tempo scaduto'), findsOneWidget);
          expect(central.disconnectCalls, 1);
      }
    });
  }
}

class _Peripheral implements Peripheral {
  @override
  final uuid = UUID.fromString('00000000-0000-0000-0000-000000000001');
}

class _DiagnosticCentral extends Fake implements CentralManager {
  _DiagnosticCentral(this.device);

  final Peripheral device;
  final discoveries = StreamController<DiscoveredEventArgs>.broadcast(
    sync: true,
  );
  final connections =
      StreamController<PeripheralConnectionStateChangedEventArgs>.broadcast(
        sync: true,
      );
  final states =
      StreamController<BluetoothLowEnergyStateChangedEventArgs>.broadcast(
        sync: true,
      );
  final connectResult = Completer<void>();
  final discoveryResult = Completer<List<GATTService>>();
  int discoverCalls = 0;
  int connectCalls = 0;
  int disconnectCalls = 0;
  int stopDiscoveryCalls = 0;

  @override
  BluetoothLowEnergyState get state => BluetoothLowEnergyState.poweredOn;

  @override
  Stream<BluetoothLowEnergyStateChangedEventArgs> get stateChanged =>
      _withAsyncCancel(states.stream);

  @override
  Stream<DiscoveredEventArgs> get discovered =>
      _withAsyncCancel(discoveries.stream);

  @override
  Stream<PeripheralConnectionStateChangedEventArgs>
  get connectionStateChanged => _withAsyncCancel(connections.stream);

  // Keep cancellation completions in the same fake clock as the widget.
  Stream<T> _withAsyncCancel<T>(Stream<T> source) => Stream.multi((sink) {
    final subscription = source.listen(sink.addSync);
    sink.onCancel = () async => unawaited(subscription.cancel());
  });

  @override
  Future<void> startDiscovery({List<UUID>? serviceUUIDs}) async {}

  @override
  Future<void> stopDiscovery() async => stopDiscoveryCalls++;

  @override
  Future<void> connect(Peripheral peripheral) {
    expect(peripheral, same(device));
    connectCalls++;
    return connectResult.future;
  }

  @override
  Future<void> disconnect(Peripheral peripheral) async {
    expect(peripheral, same(device));
    disconnectCalls++;
    connections.add(
      PeripheralConnectionStateChangedEventArgs(
        device,
        ConnectionState.disconnected,
      ),
    );
  }

  @override
  Future<List<GATTService>> discoverGATT(Peripheral peripheral) {
    expect(peripheral, same(device));
    discoverCalls++;
    return discoveryResult.future;
  }

  Future<void> close() async {
    await states.close();
    await discoveries.close();
    await connections.close();
  }
}
