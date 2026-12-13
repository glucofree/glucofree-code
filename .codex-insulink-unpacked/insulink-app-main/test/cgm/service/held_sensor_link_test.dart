import 'dart:collection';

import 'package:flutter_test/flutter_test.dart';
import 'package:insulink/src/cgm/cgm_connection.dart';
import 'package:insulink/src/cgm/sensor_slot.dart';
import 'package:insulink/src/cgm/service/held_sensor_link.dart';

/// Records what the watchdog asks of a link instead of touching BLE.
class RecordingConnection implements CgmConnection {
  bool connected = false;
  bool connecting = false;
  int connects = 0;
  int disposals = 0;

  @override
  Future<void> connect() async => connects++;

  @override
  Future<void> dispose() async => disposals++;

  @override
  bool get isConnected => connected;

  @override
  bool get isConnecting => connecting;

  @override
  int? get sessionLengthSec => null;

  @override
  int? get latestMgDl => null;

  @override
  SplayTreeMap<int, int> get history => SplayTreeMap();

  @override
  double? get latestTrendPerMin => null;

  @override
  CgmTiming get timing => const CgmTiming(
    staleAfter: Duration(minutes: 12),
    restartAfter: Duration(minutes: 25),
    processRestartAfter: Duration(minutes: 35),
    connectStuckAfter: Duration(minutes: 7),
    reconnectBackoff: Duration(minutes: 3),
    expectsContinuousLink: false,
  );
}

void main() {
  late RecordingConnection connection;
  late HeldSensorLink link;

  setUp(() {
    connection = RecordingConnection();
    link = HeldSensorLink(
      slot: SensorSlot(type: SensorType.dexcomG7, key: 'A'),
      primary: false,
    )..connection = connection;
  });

  test('reconnects a dropped link that never delivered', () async {
    await link.tick((_) {});
    expect(connection.connects, 1);
  });

  test('holds the reconnect back right after a delivery', () async {
    link.markReading();
    await link.tick((_) {});
    expect(connection.connects, 0);
  });

  test('leaves a connected, recently heard link alone', () async {
    connection.connected = true;
    await link.tick((_) {});
    expect(connection.connects, 0);
    expect(connection.disposals, 0);
  });

  test('drops a connected link that stays silent too long', () async {
    connection.connected = true;
    link.lastReadingAt = DateTime.now().subtract(const Duration(minutes: 13));
    await link.tick((_) {});
    expect(connection.disposals, 1);
  });
}
