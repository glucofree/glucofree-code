import 'package:flutter_test/flutter_test.dart';
import 'package:insulink/src/cgm/cgm_connection.dart';
import 'package:insulink/src/cgm/cgm_store.dart';
import 'package:insulink/src/cgm/sensor_slot.dart';
import 'package:insulink/src/cgm/sensor_slots.dart';

import '../support/secure_storage_mock.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(installSecureStorageMock);

  Future<SensorSlots> heldG7() async {
    final store = await CgmStore.open();
    await store.saveSensorType(SensorType.dexcomG7);
    await store.saveIdentity(serial: '', pairingCode: '1234');
    await store.saveResolvedKey('OLD');
    return SensorSlots(store);
  }

  test('the primary is read from the single-sensor keys', () async {
    final slots = await heldG7();
    expect(slots.primary?.key, 'OLD');
    expect(slots.primary?.pairingCode, '1234');
    expect(slots.secondaries, isEmpty);
  });

  test('no primary when nothing is set up', () async {
    final slots = SensorSlots(await CgmStore.open());
    expect(slots.primary, isNull);
    expect(slots.all, isEmpty);
  });

  test('a new unresolved sensor replaces an older unresolved one', () async {
    final slots = await heldG7();
    await slots.add(SensorSlot(type: SensorType.dexcomG7, pairingCode: '1'));
    await slots.add(SensorSlot(type: SensorType.dexcomG7, pairingCode: '2'));
    expect(slots.secondaries.map((slot) => slot.pairingCode), ['2']);
  });

  test('resolvePending gives the waiting sensor its key', () async {
    final slots = await heldG7();
    await slots.add(SensorSlot(type: SensorType.dexcomG7, pairingCode: '5'));
    await slots.resolvePending('NEW');
    expect(slots.secondaries.single.key, 'NEW');
    expect(slots.primary?.key, 'OLD');
  });

  test('promote swaps the primary and keeps the old one held', () async {
    final slots = await heldG7();
    await slots.add(
      SensorSlot(type: SensorType.abbottLibre3, key: 'MAC', takeover: true),
    );
    await slots.promote('MAC');
    expect(slots.primary?.key, 'MAC');
    expect(slots.primary?.type, SensorType.abbottLibre3);
    expect(slots.primary?.pairingCode, isEmpty);
    final old = slots.secondaries.single;
    expect(old.key, 'OLD');
    expect(old.pairingCode, '1234');
    expect(old.takeover, isFalse);
    expect(slots.store.primarySince, isNotNull);
  });

  test('remove drops only the named sensor', () async {
    final slots = await heldG7();
    await slots.add(SensorSlot(type: SensorType.abbottLibre3, key: 'A'));
    await slots.add(SensorSlot(type: SensorType.abbottLibre3, key: 'B'));
    await slots.remove('A');
    expect(slots.secondaries.map((slot) => slot.key), ['B']);
    expect(slots.primary?.key, 'OLD');
  });

  test('promoteNext hands over after the primary was forgotten', () async {
    final slots = await heldG7();
    await slots.add(SensorSlot(type: SensorType.abbottLibre3, key: 'MAC'));
    await slots.store.clearSensor('OLD');
    expect(await slots.promoteNext(), isTrue);
    expect(slots.primary?.key, 'MAC');
    expect(slots.secondaries, isEmpty);
    expect(await slots.promoteNext(), isFalse);
  });

  test('clearSensorData keeps the primary identity', () async {
    final slots = await heldG7();
    await slots.store.saveReadings('OTHER', {0: 100});
    await slots.store.clearSensorData('OTHER');
    expect(slots.store.loadReadings('OTHER'), isEmpty);
    expect(slots.primary?.key, 'OLD');
  });

  test('a slot survives its JSON form', () {
    final slot = SensorSlot(
      type: SensorType.dexcomG7,
      key: 'K',
      pairingCode: '9',
      takeover: true,
    );
    final copy = SensorSlot.fromJson(slot.toJson());
    expect(copy.type, SensorType.dexcomG7);
    expect(copy.key, 'K');
    expect(copy.pairingCode, '9');
    expect(copy.takeover, isTrue);
  });

  test('sameSensor matches by key, or by code while unresolved', () {
    final pending = SensorSlot(type: SensorType.dexcomG7, pairingCode: '1');
    expect(
      pending.sameSensor(
        SensorSlot(type: SensorType.dexcomG7, pairingCode: '1'),
      ),
      isTrue,
    );
    expect(
      pending.sameSensor(SensorSlot(type: SensorType.dexcomG7, key: 'K')),
      isFalse,
    );
    expect(
      SensorSlot(
        type: SensorType.dexcomG7,
        key: 'K',
      ).sameSensor(SensorSlot(type: SensorType.abbottLibre3, key: 'K')),
      isFalse,
    );
  });
}
