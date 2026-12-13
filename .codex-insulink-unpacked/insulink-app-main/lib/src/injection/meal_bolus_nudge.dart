import 'package:flutter/widgets.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:insulink/src/injection/meal_bolus_reminder.dart';
import 'package:insulink/src/injection/pending_meal_bolus.dart';

/// Tells the service isolate that the user is away from the app, so a
/// photographed meal still waiting for its bolus is warned about now instead of
/// after [PendingMealBolus.remindAfter] on the watchdog tick (`docs/ALARMS.md`,
/// No bolus after a meal photo). The grace exists for a user reading the
/// calculator; with the screen off or another app in front nobody is.
///
/// Sent when the app leaves the screen. The services also ask the platform on
/// each tick ([MealBolusReminder]); this only spares the wait for the tick. A
/// service that is not running drops it.
class MealBolusNudge {
  const MealBolusNudge();

  static const message = 'meal_bolus_away';

  /// Nudges the service, unless the app is on screen and in front.
  void send() {
    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
      return;
    }
    FlutterForegroundTask.sendDataToTask(message);
  }
}
