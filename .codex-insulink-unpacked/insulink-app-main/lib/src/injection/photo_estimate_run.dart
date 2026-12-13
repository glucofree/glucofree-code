import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:insulink/src/injection/background_estimate/background_estimate.dart';
import 'package:insulink/src/injection/photo_estimate.dart';
import 'package:insulink/src/request/request.dart';

/// One estimate of a meal photo that the user can call off: by taking a new
/// photo or by leaving the camera, the close button and the back gesture alike
/// (`insulink-api` `docs/MEAL_PHOTO_ESTIMATE.md`, Cancelling).
///
/// Dropping the request alone would leave the model running on the server,
/// spending tokens on an answer nobody reads, so [cancel] also tells the server
/// to stop this run, by the id the request carried.
class PhotoEstimateRun {
  /// Unique per user: no two photos are taken in the same microsecond.
  final String id = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
  final _abort = Completer<void>();
  bool _answered = false;

  bool get cancelled => _abort.isCompleted;

  /// The estimate of [photos], or null when it failed or was called off.
  /// [onUploadProgress] hears the share uploaded. Throws
  /// [PhotoEstimate.request]'s usage limit. Runs in a service isolate when one
  /// can take it ([BackgroundEstimate]), so a swiped away app still gets its
  /// warning; in this isolate otherwise.
  Future<PhotoEstimate?> result(
    BuildContext context,
    List<Uint8List> photos, {
    void Function(double sent)? onUploadProgress,
  }) async {
    final background = BackgroundEstimate(
      id,
      onUploadProgress: onUploadProgress,
    );
    try {
      final handedOver = await background.handOver(context, photos);
      final estimate = handedOver
          ? await background.result(_abort.future)
          : context.mounted
          ? await _resultHere(context, photos, onUploadProgress)
          : null;
      return cancelled ? null : estimate;
    } finally {
      _answered = true;
    }
  }

  /// The estimate asked for from this isolate, when no service took it.
  Future<PhotoEstimate?> _resultHere(
    BuildContext context,
    List<Uint8List> photos,
    void Function(double sent)? onUploadProgress,
  ) {
    return PhotoEstimate.request(
      context,
      photos,
      runId: id,
      abortTrigger: _abort.future,
      onUploadProgress: onUploadProgress,
    );
  }

  /// Drops the upload or the wait and stops the server's run. Does nothing once
  /// the answer is in or the run is already called off.
  void cancel() {
    if (_answered || cancelled) {
      return;
    }
    _abort.complete();
    Request.post(
      url: '/nutrition/estimate/cancel/',
      body: {'run_id': id},
    ).send(null).ignore();
  }
}
