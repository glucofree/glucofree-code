import '../../libre3/libre3_connection.dart';
import '../../libre3/libre3_crypto.dart';
import '../cgm_connection.dart';
import '../cgm_store.dart';
import '../protocol/connection.dart';
import '../sensor_slot.dart';
import '../sensor_slots.dart';
import 'held_sensor_link.dart';

/// What the sensors held by the service report back to it, each event naming
/// the sensor it came from so the host can tell the primary from the rest.
abstract interface class SensorLinkEvents {
  void onLinkLog(String line);
  void onLinkReading(HeldSensorLink link, CgmReading reading);
  void onLinkUpdate(HeldSensorLink link);
  void onLinkConnection(HeldSensorLink link, bool connected);
  void onLinkArchive(HeldSensorLink link, Map<int, int> byEpochMinute);
}

/// Every sensor the service holds, kept in step with [SensorSlots]: one
/// [HeldSensorLink] per stored sensor, built when a sensor appears, disposed
/// when it is stopped, re-flagged when the primary changes. A change therefore
/// never touches the links of the other sensors (`docs/MULTI_SENSOR.md`).
class SensorLinkSet {
  SensorLinkSet({required this.store, required this.events});

  final CgmStore store;
  final SensorLinkEvents events;
  final List<HeldSensorLink> _links = [];

  /// The reconcile in flight. Reconciles run one after the other: the UI's
  /// `sensors` message and a takeover can arrive together, and two interleaved
  /// runs would both build a link for the same new sensor.
  Future<List<HeldSensorLink>> _reconciling = Future.value(const []);

  List<HeldSensorLink> get all => List.unmodifiable(_links);

  HeldSensorLink? get primary =>
      _links.where((link) => link.primary).firstOrNull;

  /// Match the held links to the stored sensors. Returns the links it built,
  /// which the caller connects.
  Future<List<HeldSensorLink>> reconcile() {
    final next = _reconciling.then((_) => _reconcileNow());
    _reconciling = next.catchError((Object _) => const <HeldSensorLink>[]);
    return next;
  }

  /// One reconcile. A held link takes the stored primary flag and the stored
  /// takeover: a takeover the user's own choice dropped must not fire later.
  Future<List<HeldSensorLink>> _reconcileNow() async {
    final slots = SensorSlots(store);
    final wanted = slots.all;
    final primarySlot = slots.primary;
    await _disposeUnwanted(wanted);
    final built = <HeldSensorLink>[];
    for (final slot in wanted) {
      final held = _find(slot);
      final isPrimary = primarySlot != null && slot.sameSensor(primarySlot);
      if (held != null) {
        held.primary = isPrimary;
        held.slot.takeover = slot.takeover;
      } else {
        built.add(_build(slot, isPrimary));
      }
    }
    _links.addAll(built);
    return built;
  }

  Future<void> disposeAll() async {
    for (final link in _links) {
      await link.connection.dispose();
    }
    _links.clear();
  }

  HeldSensorLink? _find(SensorSlot slot) =>
      _links.where((link) => link.slot.sameSensor(slot)).firstOrNull;

  Future<void> _disposeUnwanted(List<SensorSlot> wanted) async {
    final unwanted = [
      for (final link in _links)
        if (!wanted.any(link.slot.sameSensor)) link,
    ];
    for (final link in unwanted) {
      _links.remove(link);
      link.primary = false;
      await link.connection.dispose();
    }
  }

  HeldSensorLink _build(SensorSlot slot, bool isPrimary) {
    final link = HeldSensorLink(slot: slot, primary: isPrimary);
    link.connection = switch (slot.type) {
      SensorType.dexcomG7 => _buildG7(link),
      SensorType.abbottLibre3 => _buildLibre3(link),
    };
    return link;
  }

  G7Connection _buildG7(HeldSensorLink link) => G7Connection(
    store: store,
    serial: link.primary ? store.serial ?? '' : '',
    pairingCode: link.slot.pairingCode,
    sensorKey: link.slot.key,
    onKeyResolved: (key) => _saveResolvedKey(link, key),
    excludedDeviceIds: () => _otherKeys(link),
    onLog: events.onLinkLog,
    onReading: (reading) => events.onLinkReading(link, reading),
    onUpdate: () => events.onLinkUpdate(link),
    onConnectionState: (up) => events.onLinkConnection(link, up),
    onArchive: (byMinute) => events.onLinkArchive(link, byMinute),
  );

  Libre3Connection _buildLibre3(HeldSensorLink link) => Libre3Connection(
    store: store,
    crypto: Libre3NativeCrypto(),
    sensorKey: link.slot.key,
    onLog: events.onLinkLog,
    onReading: (reading) => events.onLinkReading(link, reading),
    onUpdate: () => events.onLinkUpdate(link),
    onConnectionState: (up) => events.onLinkConnection(link, up),
    onArchive: (byMinute) => events.onLinkArchive(link, byMinute),
  );

  /// Persist the key a first scan found, where this sensor's identity lives.
  Future<void> _saveResolvedKey(HeldSensorLink link, String key) async {
    link.slot.key = key;
    if (link.primary) {
      await store.saveResolvedKey(key);
    } else {
      await SensorSlots(store).resolvePending(key);
    }
  }

  /// The BLE ids of every other sensor held. A G7 is keyed by its BLE id, an
  /// older one by the serial it was paired with, whose BLE id is stored apart.
  Set<String> _otherKeys(HeldSensorLink link) => {
    for (final other in _links)
      if (!identical(other, link) && other.slot.resolved)
        store.deviceId(other.slot.key) ?? other.slot.key,
  };
}
