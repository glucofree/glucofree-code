import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// The weekday the weekly summary arrives on (`DateTime.monday` to
/// `DateTime.sunday`), read fresh by the service isolate on each tick and
/// synced with the account settings. Monday by default.
class WeeklySummaryDay {
  const WeeklySummaryDay([this._storage = const FlutterSecureStorage()]);

  static const storageKey = 'weekly_summary_weekday';
  static const defaultDay = DateTime.monday;

  final FlutterSecureStorage _storage;

  Future<int> load() async {
    final stored = int.tryParse(await _storage.read(key: storageKey) ?? '');
    if (stored == null ||
        stored < DateTime.monday ||
        stored > DateTime.sunday) {
      return defaultDay;
    }
    return stored;
  }

  Future<void> save(int weekday) =>
      _storage.write(key: storageKey, value: '$weekday');
}
