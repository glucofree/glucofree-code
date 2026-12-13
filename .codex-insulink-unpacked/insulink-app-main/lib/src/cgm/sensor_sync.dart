import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:http/http.dart' show Response;
import 'package:insulink/src/auth/data_key/data_key.dart';
import 'package:insulink/src/cgm/cgm_connection.dart';
import 'package:insulink/src/cgm/cgm_store.dart';
import 'package:insulink/src/cgm/sensor_restore_set.dart';
import 'package:insulink/src/connections/history/device_history.dart';
import 'package:insulink/src/connections/history/device_history_sync.dart';
import 'package:insulink/src/cgm/sensor_slot.dart';
import 'package:insulink/src/cgm/sensor_slots.dart';
import 'package:insulink/src/inventory/inventory_item.dart';
import 'package:insulink/src/inventory/inventory_store.dart';
import 'package:insulink/src/inventory/inventory_sync.dart';
import 'package:insulink/src/request/request.dart';
import 'package:insulink/src/request/response_json.dart';

/// Mirrors the paired sensor to the user's backend account so a fresh install
/// can offer to restore it (see [fetchRunning]).
///
/// [sync] runs best-effort from the foreground-service isolate (no UI context,
/// stored token) right after a reading — it registers the sensor the first time
/// the identity is complete, then updates the backend only when that identity
/// changes (e.g. a re-pair rotates the session key). [fetchRunning] runs in the
/// UI isolate, where [Request] can refresh an expired token.
class SensorSync {
  const SensorSync([this._keys = const DataKeyStore()]);

  final DataKeyStore _keys;

  /// Register or update the primary sensor. Idempotent and cheap: it only POSTs
  /// on the first complete identity and whenever that identity changes.
  Future<void> sync(CgmStore store) async {
    final primary = SensorSlots(store).primary;
    if (primary != null) {
      await syncSlot(store, primary);
    }
  }

  /// Register or update one held sensor, the primary or one held next to it:
  /// every sensor the user wears belongs in the account's device history from
  /// the moment it is set up (`docs/MULTI_SENSOR.md`).
  Future<void> syncSlot(CgmStore store, SensorSlot slot) async {
    final key = slot.key;
    if (key.isEmpty) {
      return;
    }
    final data = _data(store, slot, await _keys.load());
    if (data == null) {
      return;
    }
    final sensorId = store.backendSensorId(key);
    if (sensorId == null) {
      await _register(store, slot, data);
    } else if (store.backendSyncedData(key) != data) {
      await _update(store, sensorId, key, data);
    }
  }

  /// The identity + sensor-info blob the backend stores opaquely and we decode on
  /// restore, tagged with `sensor_type` so the restore side knows which reconnect
  /// identity it holds. Null until the sensor is fully paired.
  // ponytail: the dedup keys on the whole blob, so a slowly-drifting field
  // (battery voltage) can trigger an update each reconnect — fine, it's one
  // small POST; split static vs volatile fields only if it proves chatty.
  String? _data(CgmStore store, SensorSlot slot, DataKey? dataKey) {
    return slot.type == SensorType.abbottLibre3
        ? _libreData(store, slot.key)
        : _g7Data(store, slot, dataKey);
  }

  /// G7 identity: pairing code + BLE id + J-PAKE session key, plus the full
  /// [G7DeviceInfo] the sensor page shows. The session key goes sealed with the
  /// account's [DataKey] when this device has one (see [sessionKeyField]); the
  /// pairing code stays readable, it is printed on the applicator and the panel
  /// shows it.
  String? _g7Data(CgmStore store, SensorSlot slot, DataKey? dataKey) {
    final key = slot.key;
    final pairingCode = slot.pairingCode;
    final deviceId = store.deviceId(key);
    final sessionKey = store.sessionKeyHex(key);
    if (pairingCode.isEmpty || deviceId == null || sessionKey == null) {
      return null;
    }
    final start = store.loadSensorStart(key);
    final info = store.loadInfo(key);
    final latest = store.loadLatest(key);
    return jsonEncode({
      'sensor_type': SensorType.dexcomG7.wireKey,
      'resolved_key': key,
      'pairing_code': pairingCode,
      'device_id': deviceId,
      ...sessionKeyField(sessionKey, dataKey),
      if (start != null) 'sensor_start': start.millisecondsSinceEpoch,
      if (info != null) 'info': info.toJson(),
      if (latest != null) 'state': latest['state'],
    });
  }

  /// The blob field carrying the G7 session key, sealed under its own name when
  /// there is a [DataKey] and plain, as it always was, when there is none.
  @visibleForTesting
  static Map<String, String> sessionKeyField(
    String sessionKeyHex,
    DataKey? key,
  ) {
    if (key == null) {
      return {'session_key': sessionKeyHex};
    }
    return {'session_key_enc': key.seal(utf8.encode(sessionKeyHex))};
  }

  /// Libre 3 identity: only the NFC-derived MAC + session info, so a fresh
  /// install recognises the sensor. Deliberately NO BLE PIN and NO cached kAuth:
  /// **the sensor issues a NEW BLE PIN on every NFC scan and honours only the
  /// latest one** (measured — a restored PIN made the sensor terminate the link
  /// on our challenge response, see docs/LIBRE3.md). A stored PIN is therefore
  /// worthless the moment anyone re-scans, and the kAuth derived from it with it;
  /// restoring a Libre 3 always needs a fresh NFC scan. Don't put either secret
  /// on the server for nothing.
  String? _libreData(CgmStore store, String key) {
    final mac = store.libreMac(key);
    if (mac == null || mac.isEmpty) {
      return null;
    }
    final start = store.loadSensorStart(key);
    final latest = store.loadLatest(key);
    return jsonEncode({
      'sensor_type': SensorType.abbottLibre3.wireKey,
      'resolved_key': key,
      'libre_mac': mac,
      if (start != null) 'sensor_start': start.millisecondsSinceEpoch,
      if (latest != null) 'state': latest['state'],
    });
  }

  /// Epoch-ms the sensor session ends — start plus its reported lifetime, else
  /// the sensor type's nominal lifetime (G7 ~10 d, Libre 3 14 d).
  int _expiresAt(CgmStore store, SensorSlot slot) {
    final key = slot.key;
    final start =
        store.loadSensorStart(key)?.millisecondsSinceEpoch ??
        DateTime.now().millisecondsSinceEpoch;
    final lifetimeSec =
        store.loadInfo(key)?.sessionLengthSec ?? slot.type.sessionLengthSec;
    return start + lifetimeSec * 1000;
  }

  Future<void> _register(CgmStore store, SensorSlot slot, String data) async {
    final key = slot.key;
    final response = await Request.post(
      url: '/sensor/register/',
      body: {
        'type': slot.type.backendType,
        'data': data,
        'expires_at': _expiresAt(store, slot),
      },
    ).send(null);
    if (!_isSuccess(response)) {
      return;
    }
    final id = response.jsonObject?['sensor_id'];
    if (id != null) {
      await store.saveBackendSensorId(key, '$id');
      await store.saveBackendSyncedData(key, data);
      await _consumeFromInventory(slot.type);
    }
  }

  /// A successful register is the one moment a sensor becomes newly known (it
  /// was neither local nor on the backend — a restore sets the id directly and
  /// never lands here), so this is where a paired Libre/Dexcom pulls one unit
  /// from the matching inventory item. The backend id now stored dedups it: the
  /// next syncs take the update path, so a sensor is only ever counted once.
  Future<void> _consumeFromInventory(SensorType type) async {
    final brand = type == SensorType.abbottLibre3
        ? SensorBrand.libre
        : SensorBrand.dexcom;
    if (await const InventoryStore().consumeSensor(brand)) {
      InventorySync().push();
    }
  }

  Future<void> _update(
    CgmStore store,
    String sensorId,
    String key,
    String data,
  ) async {
    final response = await Request.post(
      url: '/sensor/update/',
      body: {'sensor_id': sensorId, 'data': data},
    ).send(null);
    if (_isSuccess(response)) {
      await store.saveBackendSyncedData(key, data);
    }
  }

  /// Tells the account a stored sensor is gone, so it stops being offered.
  ///
  /// The record is what lets a reinstalled app pick up a sensor still on the
  /// body, so once that sensor is off it has nothing left to offer and would be
  /// suggested at every launch. Dismissing the offer used to write a flag on the
  /// DEVICE, which is no use in the one situation the offer exists for: a fresh
  /// install has no local flags.
  ///
  /// The record is KEPT and only stamped. It is the user's sensor history and
  /// belongs in the log whatever happened to the hardware; what stops is the
  /// offering, because a stamped one no longer counts as running.
  Future<bool> discard(String sensorId, BuildContext? context) async {
    final response = await Request.post(
      url: '/sensor/discard/',
      body: {'sensor_id': sensorId},
    ).send(context);
    if (!_isSuccess(response)) {
      debugPrint('sensor sync: discard REJECTED');
      return false;
    }
    return true;
  }

  /// Every sensor the account still counts as running, as restorable
  /// identities, or null when there is none or the request failed. Read off
  /// the device history, not `/sensor/current/`, because several sensors can
  /// be held at once and that endpoint offers only one. Call from the UI
  /// isolate.
  Future<SensorRestoreSet?> fetchRunning(BuildContext context) async {
    final records = await const DeviceHistorySync().fetch(
      DeviceHistoryKind.sensors,
      context,
    );
    if (records == null) {
      return null;
    }
    return SensorRestoreSet.fromHistory(DeviceHistory(records).resolve());
  }

  bool _isSuccess(Response? response) {
    if (response == null) {
      return false;
    }
    try {
      return response.isApiSuccess;
    } catch (_) {
      return false;
    }
  }
}
