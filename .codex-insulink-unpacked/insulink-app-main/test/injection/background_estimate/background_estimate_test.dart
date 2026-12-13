import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insulink/src/injection/background_estimate/background_estimate.dart';
import 'package:insulink/src/injection/background_estimate/background_estimate_job.dart';
import 'package:insulink/src/injection/background_estimate/estimate_handoff.dart';
import 'package:insulink/src/injection/background_estimate/estimate_message.dart';
import 'package:insulink/src/localization/locales.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';

void main() {
  late List<MethodCall> calls;

  setUp(() {
    Locales.selectedLocale = const Locale('en');
    calls = [];
    SharedPreferences.setMockInitialValues({});
  });

  void mockService({required bool running}) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('flutter_foreground_task/methods'),
          (call) async {
            calls.add(call);
            return call.method == 'isRunningService' ? running : null;
          },
        );
  }

  testWidgets('a running service gets the photos and the ping', (tester) async {
    mockService(running: true);
    await tester.pumpWidget(const SizedBox());
    final context = tester.element(find.byType(SizedBox));
    final progress = <double>[];
    final estimate = BackgroundEstimate('run1', onUploadProgress: progress.add);

    final handedOver = await tester.runAsync(
      () => estimate.handOver(context, [
        Uint8List.fromList([1, 2]),
      ]),
    );

    expect(handedOver, isTrue);
    expect(
      calls.where((call) => call.method == 'sendData').single.arguments,
      BackgroundEstimateJob.message,
    );
    final handoff = await tester.runAsync(EstimateHandoff.take);
    expect(handoff!.runId, 'run1');
    await tester.runAsync(handoff.discard);

    final message = const EstimateMessage('run1');
    final answer = tester.runAsync(
      () => estimate.result(Completer<void>().future),
    );
    for (final callback in List.of(FlutterForegroundTask.dataCallbacks)) {
      callback(message.upload(0.5));
      callback(const EstimateMessage('other').done(null));
      callback(message.done({'name': 'Toast', 'grams': 100, 'carbs': 40}));
    }
    expect((await answer)!.carbs, 40);
    expect(progress, [0.5]);
    expect(FlutterForegroundTask.dataCallbacks, isEmpty);

    final abort = Completer<void>()..complete();
    expect(
      await tester.runAsync(
        () => BackgroundEstimate('run3').result(abort.future),
      ),
      isNull,
    );
  });

  testWidgets('a failed platform call leaves the estimate to the UI', (
    tester,
  ) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('flutter_foreground_task/methods'),
          (call) async => throw PlatformException(code: 'gone'),
        );
    await tester.pumpWidget(const SizedBox());
    final context = tester.element(find.byType(SizedBox));

    final handedOver = await tester.runAsync(
      () => BackgroundEstimate('run2').handOver(context, [
        Uint8List.fromList([3]),
      ]),
    );

    expect(handedOver, isFalse);
  });
}
