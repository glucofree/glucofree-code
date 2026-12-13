import 'dart:convert';

import 'cgm_store.dart';
import 'sensor_slot.dart';

/// Which sensors the app holds and which of them is the primary, on top of
/// [CgmStore]. Both isolates use it: the UI adds, removes and switches sensors,
/// the service resolves a new G7's key and runs the automatic takeover.
///
/// The primary stays in the original single-sensor keys, so everything that
/// reads them is unchanged; only the additional sensors are new storage.
class SensorSlots {
  SensorSlots(this.store);

  final CgmStore store;

  /// The sensor whose readings feed history, alarms and the account, or null
  /// when no sensor is set up.
  SensorSlot? get primary {
    final key = store.resolvedKey ?? '';
    final code = store.pairingCode ?? '';
    if (key.isEmpty && code.isEmpty) {
      return null;
    }
    return SensorSlot(type: store.sensorType, key: key, pairingCode: code);
  }

  /// The sensors held next to the primary, oldest first.
  List<SensorSlot> get secondaries {
    final raw = store.secondarySensorsJson;
    if (raw == null || raw.isEmpty) {
      return [];
    }
    return [
      for (final entry in jsonDecode(raw) as List)
        SensorSlot.fromJson(entry as Map<String, dynamic>),
    ];
  }

  /// The primary first, then the rest.
  List<SensorSlot> get all => [?primary, ...secondaries];

  /// Hold [slot] next to the primary. Only one sensor may wait for its first
  /// scan at a time, so a new unresolved one replaces an older unresolved one.
  Future<void> add(SensorSlot slot) async {
    final kept = [
      for (final held in secondaries)
        if (held.resolved && !held.sameSensor(slot)) held,
    ];
    await _saveSecondaries([...kept, slot]);
  }

  Future<void> remove(String key) async {
    await _saveSecondaries([
      for (final held in secondaries)
        if (held.key != key) held,
    ]);
  }

  /// Give the one additional sensor still waiting for its first scan the key
  /// that scan found.
  Future<void> resolvePending(String key) async {
    final held = secondaries;
    final pending = held.where((slot) => !slot.resolved).firstOrNull;
    if (pending == null) {
      return;
    }
    pending.key = key;
    await _saveSecondaries(held);
  }

  /// Whether the additional sensor under [key] is still set to take over. The
  /// user picking a primary drops it, so a late first reading cannot undo that.
  bool takesOver(String key) =>
      secondaries.any((slot) => slot.key == key && slot.takeover);

  /// Make the additional sensor under [key] the primary. The previous primary
  /// stays held as an additional sensor, every pending takeover is dropped, and
  /// the archive accepts readings of the new primary from now on.
  Future<void> promote(String key) async {
    final held = secondaries;
    final chosen = held.where((slot) => slot.key == key).firstOrNull;
    if (chosen == null) {
      return;
    }
    final previous = primary;
    final rest = [
      ?previous,
      for (final slot in held)
        if (!identical(slot, chosen)) slot,
    ];
    for (final slot in rest) {
      slot.takeover = false;
    }
    await _saveSecondaries(rest);
    await _savePrimary(chosen..takeover = false);
    await store.savePrimarySince(DateTime.now());
  }

  /// After the primary was forgotten: promote the oldest additional sensor.
  /// False when there is none left.
  Future<bool> promoteNext() async {
    final next = secondaries.firstOrNull;
    if (next == null) {
      return false;
    }
    await promote(next.key);
    return true;
  }

  Future<void> _savePrimary(SensorSlot slot) async {
    await store.clearIdentity();
    await store.saveSensorType(slot.type);
    await store.saveIdentity(serial: '', pairingCode: slot.pairingCode);
    if (slot.resolved) {
      await store.saveResolvedKey(slot.key);
    }
  }

  Future<void> _saveSecondaries(List<SensorSlot> slots) =>
      store.saveSecondarySensorsJson(
        jsonEncode([for (final slot in slots) slot.toJson()]),
      );
}
