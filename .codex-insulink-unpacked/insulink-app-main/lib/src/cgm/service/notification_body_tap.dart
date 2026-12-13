import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:insulink/src/analysis/weekly/weekly_stats_tap.dart';
import 'package:insulink/src/analysis/weekly/weekly_summary_notice.dart';
import 'package:insulink/src/cgm/service/alarms.dart';
import 'package:insulink/src/google_health/sleep/sleep_notification_tap.dart';
import 'package:insulink/src/sport/training/detected_training_tap.dart';

/// A tap on the BODY of a notification, not on one of its buttons, for the
/// notifications that open a page: the detected training, the weekly
/// summary and the sleep summary. Every other notification just brings the app up.
class NotificationBodyTap {
  const NotificationBodyTap(this._response);

  final NotificationResponse _response;

  /// Hands the tap to the page it asks for; false when it asks for none.
  bool route() {
    if (_response.actionId != null) {
      return false;
    }
    if (_response.id == G7AlarmManager.trainingDetectedId) {
      DetectedTrainingTap.record(_response.payload);
      return true;
    }
    if (_response.id == WeeklySummaryNotice.id) {
      WeeklyStatsTap.requested.value = true;
      return true;
    }
    if (_response.id == G7AlarmManager.sleepSummaryId) {
      SleepNotificationTap.record();
      return true;
    }
    return false;
  }

  /// Register THIS isolate for notification taps and adopt one that launched
  /// the app.
  ///
  /// Both halves are needed and neither covers the other: the callback only
  /// reaches the isolate that registered it on the app's own engine (the
  /// service isolate's registration answers a different one), and an app that
  /// was not running when the notification was tapped is started fresh, with
  /// the tap waiting in the launch details instead.
  static Future<void> start() async {
    final plugin = FlutterLocalNotificationsPlugin();
    await G7AlarmManager(plugin).init();
    final launch = await plugin.getNotificationAppLaunchDetails();
    final response = launch?.notificationResponse;
    if (launch?.didNotificationLaunchApp != true || response == null) {
      return;
    }
    NotificationBodyTap(response).route();
  }
}
