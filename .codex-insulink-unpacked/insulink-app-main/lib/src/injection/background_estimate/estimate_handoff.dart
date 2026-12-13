import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_foreground_task/flutter_foreground_task.dart';

/// A meal photo estimate the UI hands to a service isolate, so the upload and
/// the wait survive the app being swiped away (`docs/ALARMS.md`, Estimating in
/// the background).
///
/// The photos go as files in the app's temp directory, which both isolates of
/// the one process resolve alike; only their paths and the run's id and
/// language travel through the plugin's key value store, where a freshly
/// started service finds them in `onStart` without a message that could arrive
/// before its handler is set.
class EstimateHandoff {
  const EstimateHandoff({
    required this.runId,
    required this.language,
    required this.photoPaths,
  });

  static const _key = 'meal_estimate_handoff';

  final String runId;
  final String language;
  final List<String> photoPaths;

  /// Writes [photos] next to each other and leaves the handoff for a service.
  static Future<EstimateHandoff> leave(
    String runId,
    String language,
    List<Uint8List> photos,
  ) async {
    final paths = [
      for (final (index, photo) in photos.indexed)
        (await File(
          '${Directory.systemTemp.path}/meal_photo_${runId}_$index.jpg',
        ).writeAsBytes(photo, flush: true)).path,
    ];
    final handoff = EstimateHandoff(
      runId: runId,
      language: language,
      photoPaths: paths,
    );
    await FlutterForegroundTask.saveData(key: _key, value: handoff.encode());
    return handoff;
  }

  /// The waiting handoff, left in place until [discard], so a service stopped
  /// mid run (the CGM service replacing the photo service) leaves it for the
  /// next one; null when none.
  static Future<EstimateHandoff?> take() async {
    final raw = await FlutterForegroundTask.getData<String>(key: _key);
    return raw == null ? null : decode(raw);
  }

  /// The photos as the server takes them.
  Future<List<String>> encodedPhotos() async => [
    for (final path in photoPaths) base64Encode(await File(path).readAsBytes()),
  ];

  /// A run older than [_staleAfter] is nobody's any more (the camera gave up
  /// after 175 s), so it is dropped rather than estimated for a meal long
  /// eaten. The run id is its start in microseconds, base 36.
  bool isStale(DateTime now) {
    final micros = int.tryParse(runId, radix: 36);
    if (micros == null) {
      return true;
    }
    final started = DateTime.fromMicrosecondsSinceEpoch(micros);
    return now.difference(started) > _staleAfter;
  }

  static const _staleAfter = Duration(minutes: 3);

  /// Ends the handoff: the record and its photos are gone.
  Future<void> discard() async {
    await FlutterForegroundTask.removeData(key: _key);
    for (final path in photoPaths) {
      final file = File(path);
      if (file.existsSync()) {
        await file.delete();
      }
    }
  }

  String encode() => jsonEncode({
    'run_id': runId,
    'language': language,
    'photo_paths': photoPaths,
  });

  /// Null for a malformed record, which must not start an estimate.
  static EstimateHandoff? decode(String raw) {
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      return EstimateHandoff(
        runId: json['run_id'] as String,
        language: json['language'] as String,
        photoPaths: [
          for (final path in json['photo_paths'] as List) path as String,
        ],
      );
    } on Object {
      return null;
    }
  }
}
