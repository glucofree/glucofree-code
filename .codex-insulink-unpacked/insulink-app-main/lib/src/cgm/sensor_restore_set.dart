import 'package:insulink/src/cgm/cgm_connection.dart';
import 'package:insulink/src/cgm/sensor_restore.dart';
import 'package:insulink/src/connections/history/device_history.dart';

/// What a reinstall can take back from the account: every sensor the device
/// history still counts as running, not only the newest one, since several can
/// be held at once (`docs/MULTI_SENSOR.md`).
///
/// The [primary] is the one that reported most recently, the sensor the user
/// was reading from. The [companions] are held next to it again. Only a G7 can
/// be a companion: a Libre 3 has to be scanned by NFC for a fresh PIN, which is
/// the restore flow of the primary alone.
class SensorRestoreSet {
  const SensorRestoreSet({required this.primary, this.companions = const []});

  /// The running sensors in [entries], or null when none can be adopted. A
  /// factory reader: it builds the set it returns.
  static SensorRestoreSet? fromHistory(List<DeviceHistoryEntry> entries) {
    DateTime reportedAt(DeviceHistoryEntry entry) =>
        entry.record.lastReportAt ?? entry.start;
    final running = [
      for (final entry in entries)
        if (entry.isActive && (entry.record.restore?.isAdoptable ?? false))
          entry,
    ]..sort((first, second) => reportedAt(second).compareTo(reportedAt(first)));
    if (running.isEmpty) {
      return null;
    }
    return SensorRestoreSet(
      primary: running.first.record.restore!,
      companions: [
        for (final entry in running.skip(1))
          if (entry.record.restore!.sensorType == SensorType.dexcomG7)
            entry.record.restore!,
      ],
    );
  }

  final SensorRestore primary;
  final List<SensorRestore> companions;

  /// Every sensor in the set, the primary first.
  List<SensorRestore> get all => [primary, ...companions];
}
