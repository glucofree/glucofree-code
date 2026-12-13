import '../cgm_connection.dart';
import '../sensor_slot.dart';

/// One sensor the service holds: its [CgmConnection] and the clocks the
/// watchdog judges that link by. Every sensor has its own, so a second sensor
/// in warm-up or out of range never makes the watchdog reset a healthy one
/// (`docs/MULTI_SENSOR.md`).
class HeldSensorLink {
  HeldSensorLink({required this.slot, required this.primary});

  final SensorSlot slot;

  /// Whether this sensor feeds history, alarms and the account right now.
  bool primary;

  /// Built right after the link, because its callbacks name the link.
  late final CgmConnection connection;

  /// Wall clock of the last reading, seeded at creation so a sensor that never
  /// delivers is still judged stale.
  DateTime lastReadingAt = DateTime.now();

  /// Wall clock of the last actual delivery, for the reconnect backoff. Not
  /// seeded: that would hold back the very first connect.
  DateTime? _lastDeliveryAt;

  DateTime? _connectStartedAt;

  void markReading() {
    lastReadingAt = DateTime.now();
    _lastDeliveryAt = lastReadingAt;
  }

  /// Start a connect attempt, stamping the time so a wedged one is noticed.
  void startConnect() {
    _connectStartedAt = DateTime.now();
    connection.connect();
  }

  /// This link's share of the watchdog: reset a wedged connect, reconnect a
  /// dropped link once the reconnect backoff has passed, drop a half-open link
  /// that stays silent. The G7's connect, deliver, drop cycle makes "not
  /// connected" the normal resting state, see [CgmTiming].
  Future<void> tick(void Function(String line) log) async {
    final timing = connection.timing;
    final now = DateTime.now();
    if (connection.isConnecting) {
      return _resetIfWedged(timing, now, log);
    }
    if (!connection.isConnected) {
      return _reconnectAfterBackoff(timing, now, log);
    }
    if (now.difference(lastReadingAt) > timing.staleAfter) {
      log('watchdog: ${_name()} link stale, forcing reconnect');
      await connection.dispose();
    }
  }

  Future<void> _resetIfWedged(
    CgmTiming timing,
    DateTime now,
    void Function(String line) log,
  ) async {
    final since = _connectStartedAt;
    if (since != null && now.difference(since) > timing.connectStuckAfter) {
      log('watchdog: ${_name()} connect wedged, resetting');
      await connection.dispose();
    }
  }

  void _reconnectAfterBackoff(
    CgmTiming timing,
    DateTime now,
    void Function(String line) log,
  ) {
    final delivered = _lastDeliveryAt;
    if (delivered != null &&
        now.difference(delivered) < timing.reconnectBackoff) {
      return;
    }
    log('watchdog: reconnecting ${_name()}…');
    startConnect();
  }

  String _name() => primary ? 'primary sensor' : 'sensor ${slot.key}';
}
