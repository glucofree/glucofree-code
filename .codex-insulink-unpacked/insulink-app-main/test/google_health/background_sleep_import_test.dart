import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insulink/src/google_health/background_sleep_import.dart';
import 'package:insulink/src/google_health/google_health_handoff.dart';
import 'package:insulink/src/google_health/google_health_importer.dart';
import 'package:insulink/src/google_health/google_health_models.dart';
import 'package:insulink/src/google_health/sleep/sleep_summary_notice.dart';

import 'scripted_importer.dart';

String _todayKey() {
  final now = DateTime.now();
  final month = now.month.toString().padLeft(2, '0');
  final day = now.day.toString().padLeft(2, '0');
  return '${now.year}-$month-$day';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<int> posted;
  late SleepSummaryNotice notice;

  setUp(() {
    posted = [];
    notice = SleepSummaryNotice((minutes) async {
      posted.add(minutes);
      return true;
    });
  });

  test('imports into the inbox and reports the night once', () async {
    FlutterSecureStorage.setMockInitialValues({
      'google_health.connected': 'true',
      'google_health.data': '{"days":[{"d":"2026-01-01","sleep":400}]}',
    });
    final night = GoogleHealthDay(dateKey: _todayKey(), sleepMinutes: 432);
    final importer = ScriptedImporter(
      reply: GoogleHealthImport(
        GoogleHealthImportResult.success,
        days: [night],
      ),
    );
    await BackgroundSleepImport(notice, importer: importer).tick();
    final inbox = await const GoogleHealthHandoff().inbox();
    expect(inbox.single.sleepMinutes, 432);
    expect(await const GoogleHealthHandoff().storedArchive(), hasLength(2));
    expect(posted, [432]);
    await notice.offer(inbox);
    expect(posted, [432]);
  });

  test('does nothing while Google Health is not connected', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final importer = ScriptedImporter(failure: StateError('must not read'));
    await BackgroundSleepImport(notice, importer: importer).tick();
    expect(importer.reads, 0);
  });

  test('a nap or an old night is not reported', () async {
    FlutterSecureStorage.setMockInitialValues({});
    await notice.offer([
      const GoogleHealthDay(dateKey: '2026-01-01', sleepMinutes: 430),
      GoogleHealthDay(dateKey: _todayKey(), sleepMinutes: 40),
    ]);
    expect(posted, isEmpty);
  });

  test('the switch turns the summary off', () async {
    FlutterSecureStorage.setMockInitialValues({'sleep_summary_alert': 'false'});
    await notice.offer([
      GoogleHealthDay(dateKey: _todayKey(), sleepMinutes: 430),
    ]);
    expect(posted, isEmpty);
  });

  test('a night the app already showed is not reported', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final night = GoogleHealthDay(dateKey: _todayKey(), sleepMinutes: 430);
    await notice.offer([night], shown: [night]);
    expect(posted, isEmpty);
  });

  test(
    'a night that ended before four in the morning is not reported',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      final now = DateTime.now();
      final end = DateTime(now.year, now.month, now.day, 1);
      await notice.offer([
        GoogleHealthDay(
          dateKey: _todayKey(),
          sleepMinutes: 180,
          sleepTimeline: [
            SleepSegment(
              stage: SleepStage.light,
              startMs: end.millisecondsSinceEpoch - 10800000,
              endMs: end.millisecondsSinceEpoch,
            ),
          ],
        ),
      ]);
      expect(posted, isEmpty);
    },
  );
}
