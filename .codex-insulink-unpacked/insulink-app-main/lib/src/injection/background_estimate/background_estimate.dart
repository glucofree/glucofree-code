import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:insulink/src/injection/background_estimate/background_estimate_job.dart';
import 'package:insulink/src/injection/background_estimate/estimate_handoff.dart';
import 'package:insulink/src/injection/background_estimate/estimate_message.dart';
import 'package:insulink/src/injection/background_estimate/meal_estimate_service.dart';
import 'package:insulink/src/injection/photo_estimate.dart';
import 'package:insulink/src/localization/locales.dart';

/// The UI's side of an estimate that runs in a service isolate
/// ([BackgroundEstimateJob]): hands the photos over, to the running CGM
/// service or a short one started for them ([MealEstimateService]), and turns
/// the service's messages back into upload progress and the estimate.
class BackgroundEstimate {
  BackgroundEstimate(this.runId, {this.onUploadProgress});

  /// The service's own request waits up to 160 s; a little more covers the
  /// upload and the hop between the isolates.
  static const _timeout = Duration(seconds: 175);

  final String runId;
  final void Function(double sent)? onUploadProgress;
  final _done = Completer<Map<Object?, Object?>?>();
  late final _message = EstimateMessage(runId);

  /// Hands [photos] to a service. False when none could take them (the browser
  /// demo, a service that would not start, a platform that refused the files):
  /// the caller then asks itself.
  Future<bool> handOver(BuildContext context, List<Uint8List> photos) async {
    if (kIsWeb) {
      return false;
    }
    try {
      return await _handOver(context, photos);
    } on Object {
      FlutterForegroundTask.removeTaskDataCallback(_onServiceData);
      return false;
    }
  }

  Future<bool> _handOver(BuildContext context, List<Uint8List> photos) async {
    await EstimateHandoff.leave(runId, Locales.lang, photos);
    FlutterForegroundTask.addTaskDataCallback(_onServiceData);
    if (await FlutterForegroundTask.isRunningService) {
      FlutterForegroundTask.sendDataToTask(BackgroundEstimateJob.message);
      return true;
    }
    if (context.mounted && await const MealEstimateService().start(context)) {
      return true;
    }
    FlutterForegroundTask.removeTaskDataCallback(_onServiceData);
    await (await EstimateHandoff.take())?.discard();
    return false;
  }

  /// The estimate once the service answers; null when it failed, [abort] came
  /// first or the service never answered. Throws the usage limit like
  /// [PhotoEstimate.request].
  Future<PhotoEstimate?> result(Future<void> abort) async {
    final done = await Future.any([
      _done.future,
      abort.then((_) => null),
    ]).timeout(_timeout, onTimeout: () => null);
    FlutterForegroundTask.removeTaskDataCallback(_onServiceData);
    return _message.estimateOf(done);
  }

  void _onServiceData(Object data) {
    if (_message.matches(data, EstimateMessage.uploadType)) {
      onUploadProgress?.call(_message.sentOf(data as Map));
    }
    if (_message.matches(data, EstimateMessage.doneType) &&
        !_done.isCompleted) {
      _done.complete(data as Map);
    }
  }
}
