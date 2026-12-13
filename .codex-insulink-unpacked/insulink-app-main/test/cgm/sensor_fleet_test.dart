import 'package:flutter_test/flutter_test.dart';
import 'package:insulink/src/cgm/cgm_connection.dart';
import 'package:insulink/src/cgm/cgm_store.dart';
import 'package:insulink/src/cgm/sensor_fleet.dart';
import 'package:insulink/src/cgm/sensor_slot.dart';

import '../support/secure_storage_mock.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CgmStore store;
  late SensorFleet fleet;

  setUp(() async {
    installSecureStorageMock();
    store = await CgmStore.open();
    await store.saveIdentity(serial: '', pairingCode: '1234');
    await store.saveResolvedKey('OLD');
    fleet = SensorFleet(store);
  });

  SensorSlot libre(String key) =>
      SensorSlot(type: SensorType.abbottLibre3, key: key, takeover: true);

  test('add, make primary and stop act on the held list', () async {
    await fleet.add(libre('MAC'));
    expect(fleet.companions.single.key, 'MAC');
    await fleet.makePrimary('MAC');
    expect(store.resolvedKey, 'MAC');
    expect(fleet.companions.single.key, 'OLD');
    await store.saveReadings('OLD', {0: 100});
    await fleet.stop('OLD');
    expect(fleet.companions, isEmpty);
    expect(store.loadReadings('OLD'), isEmpty);
    expect(store.resolvedKey, 'MAC');
  });

  test('promoteNext hands the primary role over', () async {
    await fleet.add(libre('MAC'));
    await store.clearSensor('OLD');
    expect(await fleet.promoteNext(), isTrue);
    expect(store.resolvedKey, 'MAC');
  });

  test('latest value and warm-up come from the sensor cache', () async {
    final slot = libre('MAC');
    expect(fleet.latestMgdl(slot), isNull);
    expect(fleet.warmingUp(slot), isFalse);
    await store.saveLatest(
      'MAC',
      mgdl: 123,
      trendTenths: 0,
      state: 0,
      secsSinceStart: 60,
    );
    await store.saveSensorStart('MAC', DateTime.now());
    expect(fleet.latestMgdl(slot), 123);
    expect(fleet.warmingUp(slot), isTrue);
  });

  test('only a sensor past its session counts as expired', () async {
    await fleet.add(libre('FRESH'));
    await fleet.add(libre('OLD_LIBRE'));
    await fleet.add(libre('UNKNOWN'));
    await store.saveSensorStart('FRESH', DateTime.now());
    await store.saveSensorStart(
      'OLD_LIBRE',
      DateTime.now().subtract(const Duration(days: 15)),
    );
    expect(fleet.expired.map((slot) => slot.key), ['OLD_LIBRE']);
  });
}
