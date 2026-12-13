import 'package:flutter_foreground_task/flutter_foreground_task.dart';

import '../base/device_lifespan.dart';
import 'cgm_store.dart';
import 'sensor_slot.dart';
import 'sensor_slots.dart';
import 'service/service_presence.dart';

/// The UI isolate's side of holding several sensors (`docs/MULTI_SENSOR.md`):
/// add, stop and switch the sensors held next to the primary, and read what
/// the sensor page shows for each. Every change re-reads the store first, since
/// the service isolate writes it too (a G7's resolved key, a takeover).
class SensorFleet {
  SensorFleet(this.store);

  final CgmStore store;

  SensorSlots get _slots => SensorSlots(store);

  /// The sensors held next to the primary.
  List<SensorSlot> get companions => _slots.secondaries;

  /// Whether every held sensor, the primary included, has been found.
  bool get allResolved => _slots.all.every((slot) => slot.resolved);

  Future<void> add(SensorSlot slot) async {
    await store.reload();
    await _slots.add(slot);
  }

  Future<void> makePrimary(String key) async {
    await store.reload();
    await _slots.promote(key);
  }

  /// Stop one additional sensor: its stored data and its place in the list.
  /// The primary and every other sensor stay as they are.
  Future<void> stop(String key) async {
    await store.reload();
    await store.clearSensorData(key);
    await _slots.remove(key);
  }

  /// Hand the primary role to the oldest additional sensor, after the primary
  /// was forgotten. False when none is left.
  Future<bool> promoteNext() => _slots.promoteNext();

  /// Tell a running service to re-read which sensors it holds. Returns false
  /// when no service runs, so the caller starts one.
  Future<bool> notifyService() async {
    if (!await const ServicePresence().running) {
      return false;
    }
    FlutterForegroundTask.sendDataToTask('sensors');
    return true;
  }

  /// The last glucose value an additional sensor delivered, in mg/dL.
  int? latestMgdl(SensorSlot slot) =>
      store.loadLatest(slot.key)?['mgdl'] as int?;

  /// Whether the sensor is still in its warm-up, judged by its session start.
  bool warmingUp(SensorSlot slot) {
    final start = store.loadSensorStart(slot.key);
    if (start == null) {
      return false;
    }
    final warmup = store.loadInfo(slot.key)?.warmupSec ?? slot.type.warmupSec;
    return DateTime.now().isBefore(start.add(Duration(seconds: warmup)));
  }

  /// The additional sensors whose session, grace included, is over.
  List<SensorSlot> get expired => [
    for (final slot in companions)
      if (_isExpired(slot)) slot,
  ];

  bool _isExpired(SensorSlot slot) {
    final start = store.loadSensorStart(slot.key);
    if (start == null) {
      return false;
    }
    final length =
        store.loadInfo(slot.key)?.sessionLengthSec ??
        slot.type.sessionLengthSec;
    return DeviceLifespan(start: start, sessionLengthSec: length).expired;
  }
}
