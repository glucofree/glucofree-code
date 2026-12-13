import 'package:flutter/foundation.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';

/// Whether the full foreground service (CGM, detection) is up, asked from the
/// UI isolate.
///
/// The short meal photo service shares the plugin's one service slot but does
/// not count: it never stands in for the full service, and whoever starts that
/// one replaces it (`MealEstimateService.yieldService`), its pending photo
/// carried over (`docs/ALARMS.md`, Estimating in the background).
///
/// The browser demo has no service and no plugin behind the channel, where
/// `FlutterForegroundTask.isRunningService` throws a `MissingPluginException`;
/// there the answer is simply no.
class ServicePresence {
  const ServicePresence();

  /// Set by the meal photo service while it holds the slot.
  static const photoServiceKey = 'meal_estimate_service';

  Future<bool> get running async {
    if (kIsWeb) {
      return false;
    }
    return countsAsFull(
      running: await FlutterForegroundTask.isRunningService,
      photoOnly:
          await FlutterForegroundTask.getData<bool>(key: photoServiceKey) ??
          false,
    );
  }

  /// A running service is the full one unless the photo service holds it.
  bool countsAsFull({required bool running, required bool photoOnly}) =>
      running && !photoOnly;
}
