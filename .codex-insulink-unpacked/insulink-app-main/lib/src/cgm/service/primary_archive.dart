import '../cgm_store.dart';

/// Writes the primary sensor's readings to the long-term archive. Only the
/// primary is handed here, so two sensors held at once never both feed the
/// history; and only minutes from the moment it became primary
/// ([CgmStore.primarySince]) are kept, so a sensor that ran next to another
/// for days does not overwrite and interleave the other's past when the user
/// switches to it (`docs/MULTI_SENSOR.md`).
class PrimaryArchive {
  PrimaryArchive(this.store);

  final CgmStore store;

  /// Archive [byEpochMinute] and return what was kept, for the account sync.
  Map<int, int> write(Map<int, int> byEpochMinute) {
    final kept = keep(byEpochMinute);
    store.archiveAddAll({
      for (final entry in kept.entries)
        DateTime.fromMillisecondsSinceEpoch(entry.key * 60000): entry.value,
    });
    return kept;
  }

  /// The readings at or after the moment the primary took over.
  Map<int, int> keep(Map<int, int> byEpochMinute) {
    final since = store.primarySince;
    if (since == null) {
      return byEpochMinute;
    }
    final firstMinute = since.millisecondsSinceEpoch ~/ 60000;
    return {
      for (final entry in byEpochMinute.entries)
        if (entry.key >= firstMinute) entry.key: entry.value,
    };
  }
}
