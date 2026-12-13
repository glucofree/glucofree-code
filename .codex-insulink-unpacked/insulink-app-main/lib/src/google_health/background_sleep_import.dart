import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:insulink/src/google_health/google_health_models.dart';
import 'package:insulink/src/google_health/google_health_handoff.dart';
import 'package:insulink/src/google_health/google_health_importer.dart';
import 'package:insulink/src/google_health/google_health_sync.dart';
import 'package:insulink/src/google_health/sleep/sleep_summary_notice.dart';

/// The service isolate's Google Health import, run from the watchdog tick so
/// last night reaches the archive and the account while the app is closed.
///
/// Every half hour at most, and skipped when either isolate imported within
/// that time (the shared stamp). It needs Health Connect's background read
/// grant; without it the UI's import on the next open stays the only one. The
/// result goes into the [GoogleHealthHandoff] inbox, never straight into the
/// archive the UI owns. Each tick also resends an upload that did not land.
class BackgroundSleepImport {
  BackgroundSleepImport(this._notice, {GoogleHealthImporter? importer})
    : _importer = importer ?? GoogleHealthImporter();

  static const _every = Duration(minutes: 30);
  static const _handoff = GoogleHealthHandoff();

  final SleepSummaryNotice _notice;
  final GoogleHealthImporter _importer;
  DateTime? _lastRunAt;
  bool _running = false;

  /// One watchdog tick: an import when one is due. Never throws, a failed run
  /// is simply tried again after [_every].
  Future<void> tick() async {
    final last = _lastRunAt;
    if (_running ||
        (last != null && DateTime.now().difference(last) < _every)) {
      return;
    }
    _running = true;
    _lastRunAt = DateTime.now();
    try {
      await _run();
    } catch (error) {
      debugPrint('[gh-background] import failed: $error');
    } finally {
      _running = false;
    }
  }

  Future<void> _run() async {
    if (!await _handoff.connected()) {
      return;
    }
    await GoogleHealthSync().retryPending();
    if (await _importer.backgroundReadsMissing() ||
        await _handoff.importedWithin(_every)) {
      return;
    }
    final data = await _importer.importRecent();
    if (data.result != GoogleHealthImportResult.success) {
      return;
    }
    final before = _encoded(await _handoff.storedArchive());
    await _handoff.addToInbox(data.days);
    await _handoff.stampImport();
    final archive = await _handoff.storedArchive();
    if (_encoded(archive) != before) {
      await GoogleHealthSync().send(archive);
    }
    await _notice.offer(archive, shown: await _handoff.shownArchive());
  }

  /// Compares archives by content, so an unchanged one is not uploaded again.
  String _encoded(List<GoogleHealthDay> archive) =>
      jsonEncode([for (final day in archive) day.toJson()]);
}
