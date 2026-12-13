import 'package:flutter/services.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insulink/src/cgm/service/service_presence.dart';
import 'package:insulink/src/injection/background_estimate/meal_estimate_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('flutter_foreground_task/methods');
  late List<String> calls;
  late bool running;

  setUp(() {
    calls = [];
    running = true;
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call.method);
          return call.method == 'isRunningService' ? running : null;
        });
  });

  Future<void> holdPhotoService() => FlutterForegroundTask.saveData(
    key: ServicePresence.photoServiceKey,
    value: true,
  );

  test('the photo service makes way for the full service', () async {
    await holdPhotoService();
    expect(await const ServicePresence().running, isFalse);

    await const MealEstimateService().yieldService();

    expect(calls, contains('stopService'));
    expect(
      await FlutterForegroundTask.getData<bool>(
        key: ServicePresence.photoServiceKey,
      ),
      isNull,
    );
  });

  test('a running CGM service is never stopped for it', () async {
    expect(await const ServicePresence().running, isTrue);

    await const MealEstimateService().yieldService();

    expect(calls, isNot(contains('stopService')));
  });

  test('only a running service that is not the photo one counts as full', () {
    const presence = ServicePresence();
    expect(presence.countsAsFull(running: true, photoOnly: false), isTrue);
    expect(presence.countsAsFull(running: true, photoOnly: true), isFalse);
    expect(presence.countsAsFull(running: false, photoOnly: false), isFalse);
  });
}
