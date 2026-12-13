import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insulink/src/cgm/service/alarms.dart';
import 'package:insulink/src/injection/background_estimate/background_estimate_job.dart';
import 'package:insulink/src/injection/background_estimate/estimate_handoff.dart';
import 'package:insulink/src/injection/background_estimate/meal_estimate_task.dart';
import 'package:insulink/src/injection/meal_bolus_nudge.dart';
import 'package:insulink/src/injection/meal_bolus_reminder.dart';
import 'package:insulink/src/injection/pending_meal_bolus.dart';
import 'package:insulink/src/injection/photo_estimate.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../pump/pod_alarms_test.dart' show installNotificationMock;
import '../../support/secure_storage_mock.dart';

const _mealWarningId = 107;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ({List<int> shown, List<int> cancelled}) notifications;
  late List<String> serviceCalls;
  late bool appInFront;
  late G7AlarmManager alarms;

  setUp(() async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    installSecureStorageMock();
    SharedPreferences.setMockInitialValues({});
    notifications = installNotificationMock();
    serviceCalls = [];
    appInFront = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('flutter_foreground_task/methods'),
          (call) async {
            serviceCalls.add(call.method);
            if (call.method == 'isRunningService') {
              return true;
            }
            return call.method == 'isAppOnForeground' ? appInFront : null;
          },
        );
    alarms = G7AlarmManager(FlutterLocalNotificationsPlugin());
    await alarms.init();
  });

  tearDown(() => debugDefaultTargetPlatformOverride = null);

  Future<void> photograph() => const PendingMealBolusStore().save(
    PendingMealBolus.photographed(
      const PhotoEstimate(name: 'Toast', grams: 120, carbs: 48, items: []),
    ),
  );

  test(
    'away from the app, a fresh meal is warned about at once, once',
    () async {
      await photograph();
      final reminder = MealBolusReminder(alarms);

      expect(await reminder.remind(), isFalse);
      expect(notifications.shown, [_mealWarningId]);
      await reminder.remind();
      expect(notifications.shown, [_mealWarningId]);
    },
  );

  test('in front of the app, the grace holds', () async {
    appInFront = true;
    await photograph();

    expect(await MealBolusReminder(alarms).remind(), isTrue);
    expect(notifications.shown, isEmpty);
  });

  test('a nudge from the UI skips the grace', () async {
    appInFront = true;
    await photograph();

    await MealBolusReminder(alarms).remind(userAway: true);
    expect(notifications.shown, [_mealWarningId]);
  });

  test('no meal waiting takes the warning down', () async {
    expect(await MealBolusReminder(alarms).remind(), isFalse);
    expect(notifications.cancelled, contains(_mealWarningId));
  });

  test(
    'the job runs nothing without a handoff, and drops a stale one',
    () async {
      final job = BackgroundEstimateJob();
      expect(await job.runPending(MealBolusReminder(alarms)), isFalse);

      final old = DateTime.now().subtract(const Duration(minutes: 10));
      await EstimateHandoff.leave(
        old.microsecondsSinceEpoch.toRadixString(36),
        'en',
        [
          Uint8List.fromList([1]),
        ],
      );
      expect(await job.runPending(MealBolusReminder(alarms)), isFalse);
      expect(await EstimateHandoff.take(), isNull);
    },
  );

  test('the photo service stops once no meal waits', () async {
    final task = MealEstimateTask();
    await task.onStart(DateTime.now(), TaskStarter.developer);
    expect(serviceCalls, contains('stopService'));

    serviceCalls.clear();
    await photograph();
    appInFront = true;
    task.onReceiveData(MealBolusNudge.message);
    await pumpEventQueue();
    expect(notifications.shown, [_mealWarningId]);
    expect(serviceCalls, contains('stopService'));

    task.onRepeatEvent(DateTime.now());
    task.onReceiveData(BackgroundEstimateJob.message);
    await pumpEventQueue();
    await task.onDestroy(DateTime.now(), false);
  });
}
