import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:insulink/src/cgm/cgm_connection.dart';
import 'package:insulink/src/cgm/cgm_store.dart';
import 'package:insulink/src/cgm/sensor_slot.dart';
import 'package:insulink/src/cgm/sensor_sync.dart';

import '../support/http_mock.dart';
import '../support/secure_storage_mock.dart';

/// A sensor held next to the primary is registered with the account under its
/// own type and key, without touching the primary's record.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CgmStore store;

  setUp(() async {
    installSecureStorageMock()['authentication_token'] = 'token';
    store = await CgmStore.open();
    await store.saveIdentity(serial: '', pairingCode: '1234');
    await store.saveResolvedKey('G7KEY');
  });

  test('a held Libre 3 registers with its MAC as soon as it has one', () async {
    await store.saveLibreMac('MAC', 'MAC');
    final http = FakeHttp({
      '/sensor/register/': {'success': true, 'sensor_id': 7},
    });
    final slot = SensorSlot(type: SensorType.abbottLibre3, key: 'MAC');
    await http.run(() => const SensorSync().syncSlot(store, slot));
    final body = http.lastTo('/sensor/register/')!;
    expect(body['type'], 'ABBOTT_LIBRE3');
    final data = jsonDecode(body['data'] as String) as Map<String, dynamic>;
    expect(data['libre_mac'], 'MAC');
    expect(data['sensor_type'], 'abbott_libre3');
    expect(store.backendSensorId('MAC'), '7');
    expect(store.backendSensorId('G7KEY'), isNull);
  });

  test('a held G7 waits until its identity is complete', () async {
    final http = FakeHttp({});
    final slot = SensorSlot(
      type: SensorType.dexcomG7,
      key: 'NEWG7',
      pairingCode: '5678',
    );
    await http.run(() => const SensorSync().syncSlot(store, slot));
    expect(http.sent, isEmpty);
  });

  test('a held G7 registers with its own pairing code', () async {
    await store.saveDeviceId('NEWG7', 'NEWG7');
    await store.saveSessionKeyHex('NEWG7', '00112233445566778899aabbccddeeff');
    final http = FakeHttp({
      '/sensor/register/': {'success': true, 'sensor_id': 8},
    });
    final slot = SensorSlot(
      type: SensorType.dexcomG7,
      key: 'NEWG7',
      pairingCode: '5678',
    );
    await http.run(() => const SensorSync().syncSlot(store, slot));
    final body = http.lastTo('/sensor/register/')!;
    final data = jsonDecode(body['data'] as String) as Map<String, dynamic>;
    expect(data['pairing_code'], '5678');
    expect(data['resolved_key'], 'NEWG7');
  });

  test('an unresolved sensor is never sent', () async {
    final http = FakeHttp({});
    final slot = SensorSlot(type: SensorType.dexcomG7, pairingCode: '1');
    await http.run(() => const SensorSync().syncSlot(store, slot));
    expect(http.sent, isEmpty);
  });
}
