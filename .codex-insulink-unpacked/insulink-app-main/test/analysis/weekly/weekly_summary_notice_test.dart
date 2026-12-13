import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insulink/src/analysis/weekly/weekly_summary_notice.dart';
import 'package:insulink/src/cgm/cgm_store.dart';
import 'package:insulink/src/profile/notifications/notification_setting.dart';

import '../../support/secure_storage_mock.dart';

/// Records the ids of every notification posted.
List<int> _recordShown() {
  final shown = <int>[];
  const channel = MethodChannel('dexterous.com/flutter/local_notifications');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'show') {
          shown.add((call.arguments as Map)['id'] as int);
        }
        return null;
      });
  return shown;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final monday = DateTime(2026, 12, 7, 9);
  late List<int> shown;
  late Map<String, String> storage;
  late CgmStore store;

  WeeklySummaryNotice notice() =>
      WeeklySummaryNotice(FlutterLocalNotificationsPlugin(), store);

  setUp(() async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    storage = installSecureStorageMock()..['language'] = 'en';
    shown = _recordShown();
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    store = await CgmStore.open();
    await store.archiveAddAll({DateTime(2026, 12, 2, 12): 120});
  });

  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('due from Monday morning until the end of Tuesday only', () async {
    final summary = notice();
    expect(summary.isDue(DateTime(2026, 12, 7, 7, 59)), isFalse);
    expect(summary.isDue(DateTime(2026, 12, 7, 8)), isTrue);
    expect(summary.isDue(DateTime(2026, 12, 8, 23, 59)), isTrue);
    expect(summary.isDue(DateTime(2026, 12, 9)), isFalse);
    expect(summary.isDue(DateTime(2026, 12, 6, 12)), isFalse);
  });

  test('a chosen weekday moves the window, never past Sunday', () async {
    final summary = notice();
    expect(
      summary.isDue(DateTime(2026, 12, 9, 9), weekday: DateTime.wednesday),
      isTrue,
    );
    expect(
      summary.isDue(DateTime(2026, 12, 7, 9), weekday: DateTime.wednesday),
      isFalse,
    );
    expect(
      summary.isDue(DateTime(2026, 12, 13, 20), weekday: DateTime.sunday),
      isTrue,
    );
    expect(
      summary.isDue(DateTime(2026, 12, 14, 9), weekday: DateTime.sunday),
      isFalse,
    );
  });

  test('posts the week before once, also across a restart', () async {
    await notice().tick(monday);
    await notice().tick(monday.add(const Duration(hours: 1)));
    expect(shown, [WeeklySummaryNotice.id]);
  });

  test('switched off, it posts nothing and stays quiet that week', () async {
    await NotificationSetting.weeklySummary.save(false);
    await notice().tick(monday);
    await NotificationSetting.weeklySummary.save(true);
    await notice().tick(monday.add(const Duration(hours: 1)));
    expect(shown, isEmpty);
    expect(storage['weekly_summary_announced'], '2026-11-30');
  });
}
