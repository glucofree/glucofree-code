import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:insulink/src/injection/background_estimate/estimate_handoff.dart';
import 'package:insulink/src/injection/background_estimate/estimate_message.dart';
import 'package:insulink/src/injection/meal_bolus_reminder.dart';
import 'package:insulink/src/injection/pending_meal_bolus.dart';
import 'package:insulink/src/injection/photo_estimate.dart';
import 'package:insulink/src/injection/photo_estimate_limit.dart';

/// Runs a meal photo estimate inside a service isolate ([EstimateHandoff]):
/// uploads the photos, waits for the server, tells the UI how far the upload is
/// and what came back, records the meal for the missing-bolus warning and
/// raises that warning at once when the app is not in front
/// ([MealBolusReminder]). Lives in the CGM service when one runs, else in the
/// short meal estimate service (`docs/ALARMS.md`, Estimating in the background).
class BackgroundEstimateJob {
  /// The UI's ping: a handoff is waiting.
  static const message = 'meal_estimate';

  bool _running = false;

  /// Runs the waiting handoff, one at a time. Answers whether there was one.
  Future<bool> runPending(MealBolusReminder reminder) async {
    if (_running) {
      return false;
    }
    _running = true;
    try {
      final handoff = await EstimateHandoff.take();
      if (handoff == null) {
        return false;
      }
      if (handoff.isStale(DateTime.now())) {
        await handoff.discard();
        return false;
      }
      await _run(handoff, reminder);
      await handoff.discard();
      return true;
    } finally {
      _running = false;
    }
  }

  Future<void> _run(EstimateHandoff handoff, MealBolusReminder reminder) async {
    final reply = await _ask(handoff);
    final estimate = reply == null ? null : PhotoEstimate.fromJson(reply);
    if (estimate == null || !estimate.hasFood) {
      return;
    }
    await const PendingMealBolusStore().save(
      PendingMealBolus.photographed(estimate),
    );
    await reminder.remind();
  }

  /// Sends the photos and tells the UI the answer: the estimate, nothing, or
  /// the usage limit with its reset ([PhotoEstimateLimit]).
  Future<Map<String, dynamic>?> _ask(EstimateHandoff handoff) async {
    final message = EstimateMessage(handoff.runId);
    try {
      final reply = await PhotoEstimate.reply(
        null,
        await handoff.encodedPhotos(),
        language: handoff.language,
        runId: handoff.runId,
        onUploadProgress: (sent) =>
            FlutterForegroundTask.sendDataToMain(message.upload(sent)),
      );
      FlutterForegroundTask.sendDataToMain(message.done(reply));
      return reply;
    } on PhotoEstimateLimit catch (limit) {
      FlutterForegroundTask.sendDataToMain(message.limited(limit));
      return null;
    }
  }
}
