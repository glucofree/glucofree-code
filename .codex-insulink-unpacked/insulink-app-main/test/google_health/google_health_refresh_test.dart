import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insulink/src/google_health/google_health_handoff.dart';
import 'package:insulink/src/google_health/google_health_importer.dart';
import 'package:insulink/src/google_health/google_health_models.dart';
import 'package:insulink/src/google_health/google_health_state.dart';

import 'scripted_importer.dart';

const _night = GoogleHealthDay(
  dateKey: '2026-12-04',
  restingHr: 55,
  sleepMinutes: 420,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    WidgetsBinding.instance.handleAppLifecycleStateChanged(
      AppLifecycleState.resumed,
    );
  });

  test('a background refresh reads nothing and stamps no throttle', () async {
    final importer = ScriptedImporter(
      reply: const GoogleHealthImport(GoogleHealthImportResult.success),
    );
    final state = GoogleHealthState(true, [], null, null, importer: importer);
    WidgetsBinding.instance.handleAppLifecycleStateChanged(
      AppLifecycleState.paused,
    );
    expect(await state.refreshIfConnected(), isFalse);
    WidgetsBinding.instance.handleAppLifecycleStateChanged(
      AppLifecycleState.resumed,
    );
    expect(await state.refreshIfConnected(), isTrue);
    expect(importer.reads, 1);
  });

  test('a failed import does not leave the state busy', () async {
    final importer = ScriptedImporter(failure: StateError('channel down'));
    final state = GoogleHealthState(true, [], null, null, importer: importer);
    await expectLater(state.refreshIfConnected(force: true), throwsStateError);
    expect(state.busy, isFalse);
  });

  test('a read without sleep keeps the stored night', () async {
    final importer = ScriptedImporter(
      reply: const GoogleHealthImport(
        GoogleHealthImportResult.success,
        days: [GoogleHealthDay(dateKey: '2026-12-04', restingHr: 58)],
      ),
    );
    final state = GoogleHealthState(
      true,
      [_night],
      null,
      null,
      importer: importer,
    );
    expect(await state.refreshIfConnected(force: true), isTrue);
    expect(state.archive.single.restingHr, 58);
    expect(state.archive.single.sleepMinutes, 420);
  });

  test('a refresh adopts what the service imported', () async {
    await const GoogleHealthHandoff().addToInbox(const [_night]);
    final importer = ScriptedImporter(
      reply: const GoogleHealthImport(GoogleHealthImportResult.success),
    );
    final state = GoogleHealthState(true, [], null, null, importer: importer);
    await state.refreshIfConnected();
    expect(state.archive.single.sleepMinutes, 420);
    expect(await const GoogleHealthHandoff().inbox(), isEmpty);
  });

  test('a withdrawn permission is reported, not swallowed', () async {
    final importer = ScriptedImporter(
      reply: const GoogleHealthImport(GoogleHealthImportResult.denied),
    );
    final state = GoogleHealthState(true, [], null, null, importer: importer);
    expect(await state.refreshIfConnected(force: true), isFalse);
    expect(state.connectFailure, GoogleHealthImportResult.denied);
  });

  test('the account pull does not overwrite a local night', () async {
    FlutterSecureStorage.setMockInitialValues({
      'google_health.data': '{"days":[{"d":"2026-12-04","sleep":420}]}',
    });
    await GoogleHealthState.mergePersisted(const [
      GoogleHealthDay(dateKey: '2026-12-04', restingHr: 60),
    ]);
    final loaded = await GoogleHealthState.load();
    expect(loaded.archive.single.sleepMinutes, 420);
    expect(loaded.archive.single.restingHr, 60);
  });
}
