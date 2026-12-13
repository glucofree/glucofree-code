import 'dart:async';

import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:insulink/src/cgm/service/alarms.dart';
import 'package:insulink/src/cgm/service/service_presence.dart';
import 'package:insulink/src/injection/background_estimate/background_estimate_job.dart';
import 'package:insulink/src/injection/meal_bolus_nudge.dart';
import 'package:insulink/src/injection/meal_bolus_reminder.dart';

/// Entry point of the short meal estimate service ([MealEstimateTask]).
@pragma('vm:entry-point')
void mealEstimateCallback() {
  FlutterForegroundTask.setTaskHandler(MealEstimateTask());
}

/// The foreground service a meal photo gets when no CGM service runs: it runs
/// the estimate ([BackgroundEstimateJob]), then stays only while the meal
/// still waits for its warning, looking once per tick, and stops itself after.
/// So the warning comes with the app swiped away too, and the service is gone
/// once nothing is left to warn about (`docs/ALARMS.md`).
class MealEstimateTask extends TaskHandler {
  final _job = BackgroundEstimateJob();
  MealBolusReminder? _reminder;
  int _estimating = 0;

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    final alarms = G7AlarmManager(FlutterLocalNotificationsPlugin());
    await alarms.init();
    _reminder = MealBolusReminder(alarms);
    await _estimate();
  }

  @override
  void onRepeatEvent(DateTime timestamp) {
    unawaited(_checkMeal());
  }

  @override
  void onReceiveData(Object data) {
    if (data == MealBolusNudge.message) {
      unawaited(_checkMeal(userAway: true));
    }
    if (data == BackgroundEstimateJob.message) {
      unawaited(_estimate());
    }
  }

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {
    await FlutterForegroundTask.removeData(
      key: ServicePresence.photoServiceKey,
    );
  }

  /// Runs the waiting handoff, a later photo's too, and then looks at the meal.
  /// Counted, so no check stops the service under a running estimate.
  Future<void> _estimate() async {
    final reminder = _reminder;
    if (reminder == null) {
      return;
    }
    _estimating += 1;
    try {
      await _job.runPending(reminder);
    } finally {
      _estimating -= 1;
    }
    await _checkMeal();
  }

  /// Warns when due and stops the service once no meal waits any more.
  Future<void> _checkMeal({bool? userAway}) async {
    final reminder = _reminder;
    if (reminder == null || _estimating > 0) {
      return;
    }
    if (!await reminder.remind(userAway: userAway)) {
      await FlutterForegroundTask.stopService();
    }
  }
}
