import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:insulink/src/google_health/google_health_archive_merge.dart';
import 'package:insulink/src/google_health/google_health_models.dart';

/// What the UI isolate and the service isolate share about the Google Health
/// archive. Secure storage is the only thing the two have in common.
///
/// The service never writes the archive itself: the UI holds it in memory and
/// persists it on every live pulse, so a write from the service would be
/// overwritten within a second. It drops what it read into an inbox instead,
/// and the UI folds the inbox in on its next refresh or start.
class GoogleHealthHandoff {
  const GoogleHealthHandoff();

  static const _storage = FlutterSecureStorage();

  /// The persisted archive, written by `GoogleHealthState`.
  static const archiveKey = 'google_health.data';
  static const connectedKey = 'google_health.connected';
  static const _inboxKey = 'google_health.background_days';
  static const _lastImportKey = 'google_health.last_import';

  /// Whether the user connected Google Health.
  Future<bool> connected() async =>
      await _storage.read(key: connectedKey) == 'true';

  /// Whether either isolate imported within [window]. Shared, so the service
  /// having just read Health Connect spares the UI thread its own import.
  Future<bool> importedWithin(Duration window) async {
    final last = int.tryParse(await _storage.read(key: _lastImportKey) ?? '');
    if (last == null) {
      return false;
    }
    final age = DateTime.now().millisecondsSinceEpoch - last;
    return age >= 0 && age < window.inMilliseconds;
  }

  Future<void> stampImport() => _storage.write(
    key: _lastImportKey,
    value: DateTime.now().millisecondsSinceEpoch.toString(),
  );

  /// Days the service read and the UI has not adopted yet.
  Future<List<GoogleHealthDay>> inbox() => _days(_inboxKey);

  /// Adds a background read to the inbox, merged like any fresh read.
  Future<void> addToInbox(List<GoogleHealthDay> fresh) async {
    final merged = GoogleHealthArchiveMerge(await inbox()).withFresh(fresh);
    await _storage.write(
      key: _inboxKey,
      value: jsonEncode([for (final day in merged) day.toJson()]),
    );
  }

  /// Empties the inbox, unless the service added to it since [adopted] was
  /// read: that addition is then kept for the next adoption instead of lost.
  Future<void> clearInbox(List<GoogleHealthDay> adopted) async {
    final stored = await _storage.read(key: _inboxKey);
    if (stored == jsonEncode([for (final day in adopted) day.toJson()])) {
      await _storage.delete(key: _inboxKey);
    }
  }

  /// The archive as the UI will see it once it adopts the inbox.
  Future<List<GoogleHealthDay>> storedArchive() async =>
      GoogleHealthArchiveMerge(await _archiveDays()).withFresh(await inbox());

  /// The archive the UI persisted, without the inbox: what the user has
  /// already seen in the app.
  Future<List<GoogleHealthDay>> shownArchive() => _archiveDays();

  Future<List<GoogleHealthDay>> _archiveDays() async {
    final raw = await _storage.read(key: archiveKey);
    if (raw == null) {
      return const [];
    }
    final days = (jsonDecode(raw) as Map<String, dynamic>)['days'] as List?;
    return [
      for (final day in days ?? const [])
        GoogleHealthDay.fromJson((day as Map).cast()),
    ];
  }

  Future<List<GoogleHealthDay>> _days(String key) async {
    final raw = await _storage.read(key: key);
    if (raw == null) {
      return const [];
    }
    return [
      for (final day in jsonDecode(raw) as List)
        GoogleHealthDay.fromJson((day as Map).cast()),
    ];
  }
}
