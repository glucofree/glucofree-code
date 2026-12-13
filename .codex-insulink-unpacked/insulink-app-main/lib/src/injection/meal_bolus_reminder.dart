import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:insulink/src/cgm/service/alarms.dart';
import 'package:insulink/src/injection/pending_meal_bolus.dart';
import 'package:insulink/src/profile/silent/profile_silent_state.dart';

/// Raises the "no bolus for your meal yet" warning from a service isolate, and
/// withdraws it once the meal is dealt with (`docs/ALARMS.md`, No bolus after a
/// meal photo). Shared by the CGM service's tick and the short meal estimate
/// service, which may be the only one running.
///
/// The [PendingMealBolus.remindAfter] grace only holds while the app is in
/// front: with the screen off, the app in the background or swiped away, the
/// warning goes up at once. Silent mode holds it back without marking it, so it
/// still fires if the meal is still waiting when that ends.
class MealBolusReminder {
  const MealBolusReminder(this._alarms);

  final G7AlarmManager _alarms;

  static const _store = PendingMealBolusStore();

  /// Looks at the waiting meal once. [userAway] is known when the UI said so
  /// ([MealBolusNudge]); otherwise the platform is asked whether the app is in
  /// front. Answers whether a meal is still waiting for a warning, so a service
  /// that only exists for it knows when it may stop.
  Future<bool> remind({bool? userAway}) async {
    final pending = await _store.load();
    if (pending == null) {
      await _alarms.clearMealBolusWarning();
      return false;
    }
    if (pending.isLapsed) {
      await _store.clear();
      return false;
    }
    final away = userAway ?? !await FlutterForegroundTask.isAppOnForeground;
    if (!pending.isDue(userAway: away) ||
        (await ProfileSilentState.load()).mutesNotifications) {
      return !pending.warned;
    }
    await _store.save(pending.markedWarned());
    await _alarms.notifyMealBolusMissing(pending);
    return false;
  }
}
