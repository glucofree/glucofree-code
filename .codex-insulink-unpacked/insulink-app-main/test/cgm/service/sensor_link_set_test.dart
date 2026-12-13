import 'package:flutter_test/flutter_test.dart';
import 'package:insulink/src/cgm/cgm_connection.dart';
import 'package:insulink/src/cgm/cgm_store.dart';
import 'package:insulink/src/cgm/protocol/connection.dart';
import 'package:insulink/src/cgm/sensor_slot.dart';
import 'package:insulink/src/cgm/sensor_slots.dart';
import 'package:insulink/src/cgm/service/held_sensor_link.dart';
import 'package:insulink/src/cgm/service/sensor_link_set.dart';
import 'package:insulink/src/libre3/libre3_connection.dart';

import '../../support/secure_storage_mock.dart';

/// Counts what the links report, by sensor.
class RecordingEvents implements SensorLinkEvents {
  final List<String> lines = [];
  final List<bool> connectionStates = [];

  @override
  void onLinkLog(String line) => lines.add(line);

  @override
  void onLinkReading(HeldSensorLink link, CgmReading reading) {}

  @override
  void onLinkUpdate(HeldSensorLink link) {}

  @override
  void onLinkConnection(HeldSensorLink link, bool connected) =>
      connectionStates.add(connected);

  @override
  void onLinkArchive(HeldSensorLink link, Map<int, int> byEpochMinute) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CgmStore store;
  late RecordingEvents events;
  late SensorLinkSet links;

  setUp(() async {
    installSecureStorageMock();
    store = await CgmStore.open();
    await store.saveIdentity(serial: '', pairingCode: '1234');
    await store.saveResolvedKey('OLD');
    events = RecordingEvents();
    links = SensorLinkSet(store: store, events: events);
  });

  test('builds one link per held sensor with the right strategy', () async {
    await SensorSlots(
      store,
    ).add(SensorSlot(type: SensorType.abbottLibre3, key: 'MAC'));
    final built = await links.reconcile();
    expect(built, hasLength(2));
    expect(links.primary?.slot.key, 'OLD');
    expect(links.primary?.connection, isA<G7Connection>());
    final other = links.all.firstWhere((link) => !link.primary);
    expect(other.connection, isA<Libre3Connection>());
  });

  test('a second reconcile only builds what is new', () async {
    await links.reconcile();
    await SensorSlots(
      store,
    ).add(SensorSlot(type: SensorType.abbottLibre3, key: 'MAC'));
    final built = await links.reconcile();
    expect(built.single.slot.key, 'MAC');
    expect(links.all, hasLength(2));
  });

  test('a promotion re-flags the links without rebuilding them', () async {
    await SensorSlots(
      store,
    ).add(SensorSlot(type: SensorType.abbottLibre3, key: 'MAC'));
    await links.reconcile();
    await SensorSlots(store).promote('MAC');
    expect(await links.reconcile(), isEmpty);
    expect(links.primary?.slot.key, 'MAC');
  });

  test('a stopped sensor is disposed, the others stay', () async {
    await SensorSlots(
      store,
    ).add(SensorSlot(type: SensorType.abbottLibre3, key: 'MAC'));
    await links.reconcile();
    await SensorSlots(store).remove('MAC');
    await links.reconcile();
    expect(links.all.single.slot.key, 'OLD');
    expect(events.connectionStates, [false]);
  });

  test('disposeAll drops every link', () async {
    await links.reconcile();
    await links.disposeAll();
    expect(links.all, isEmpty);
    expect(links.primary, isNull);
  });
}
