/// Runs BLE scans one after the other, process-wide.
///
/// flutter_blue_plus holds one scan at a time: a second `startScan` silently
/// ends the first, which then returns "no sensor found" for a sensor right in
/// front of the phone. With several sensors held at once (`docs/MULTI_SENSOR.md`)
/// two connections can reach their scan in the same tick, so every scan for a
/// sensor queues behind the one before it.
class BleScanGate {
  BleScanGate._();

  /// The one gate every sensor scan in this isolate goes through.
  static final BleScanGate shared = BleScanGate._();

  Future<void> _tail = Future.value();

  /// Run [scan] once every scan queued before it has finished.
  Future<T> run<T>(Future<T> Function() scan) {
    final result = _tail.then((_) => scan());
    _tail = result.then((_) {}, onError: (Object _) {});
    return result;
  }
}
