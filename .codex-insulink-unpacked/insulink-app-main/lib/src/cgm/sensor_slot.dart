import 'cgm_connection.dart';

/// One CGM sensor the app holds: which hardware it is, the key its data is
/// stored under, and how it authenticates. The primary sensor lives in the
/// original single-sensor keys of [CgmStore]; every additional one is a slot in
/// the list [SensorSlots] keeps next to them (`docs/MULTI_SENSOR.md`).
///
/// [key] is empty only for a Dexcom G7 that has not been found yet: the G7 is
/// keyed by its BLE id, which only the first scan reveals.
class SensorSlot {
  SensorSlot({
    required this.type,
    this.key = '',
    this.pairingCode = '',
    this.takeover = false,
  });

  /// Reads one entry of the persisted list.
  factory SensorSlot.fromJson(Map<String, dynamic> json) {
    return SensorSlot(
      type: SensorType.fromWireKey(json['type'] as String?),
      key: json['key'] as String? ?? '',
      pairingCode: json['pairing_code'] as String? ?? '',
      takeover: json['takeover'] as bool? ?? false,
    );
  }

  final SensorType type;
  String key;
  final String pairingCode;

  /// Set on a sensor added while another one was already held: it becomes the
  /// primary by itself with its first glucose value, i.e. once its warm-up is
  /// over. Cleared by any promotion, automatic or chosen by the user.
  bool takeover;

  bool get resolved => key.isNotEmpty;

  /// Whether [other] describes the same physical sensor. An unresolved G7 is
  /// matched by its pairing code, the only thing it has before its first scan.
  bool sameSensor(SensorSlot other) {
    if (type != other.type) {
      return false;
    }
    if (resolved || other.resolved) {
      return key == other.key;
    }
    return pairingCode == other.pairingCode;
  }

  Map<String, Object> toJson() => {
    'type': type.wireKey,
    'key': key,
    'pairing_code': pairingCode,
    'takeover': takeover,
  };
}
