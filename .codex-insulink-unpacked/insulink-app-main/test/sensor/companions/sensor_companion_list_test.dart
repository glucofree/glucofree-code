import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insulink/src/cgm/cgm_connection.dart';
import 'package:insulink/src/cgm/cgm_controller.dart';
import 'package:insulink/src/cgm/cgm_store.dart';
import 'package:insulink/src/cgm/sensor_fleet.dart';
import 'package:insulink/src/cgm/sensor_slot.dart';
import 'package:insulink/src/cgm/sensor_slots.dart';
import 'package:insulink/src/localization/locales.dart';
import 'package:insulink/src/profile/glucose/profile_glucose_state.dart';
import 'package:insulink/src/sensor/companions/sensor_companion_list.dart';
import 'package:insulink/src/theme/app_theme.dart';
import 'package:provider/provider.dart';

import '../../support/locale_pump.dart';
import '../../support/secure_storage_mock.dart';

/// A controller over a real store that records the switches instead of
/// reaching the foreground service.
class FleetController extends CgmController {
  FleetController(this.store);

  final CgmStore store;
  final List<String> madePrimary = [];

  @override
  SensorFleet get fleet => SensorFleet(store);

  @override
  bool get hasSensor => true;

  @override
  Future<void> makePrimary(String key) async => madePrimary.add(key);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<FleetController> pumpList(WidgetTester tester) async {
    installSecureStorageMock();
    await Locales.init(['en']);
    final store = await CgmStore.open();
    await store.saveResolvedKey('OLD');
    await SensorSlots(store).add(
      SensorSlot(type: SensorType.abbottLibre3, key: 'MAC', takeover: true),
    );
    await store.saveLatest(
      'MAC',
      mgdl: 120,
      trendTenths: 0,
      state: 0,
      secsSinceStart: 60,
    );
    final controller = FleetController(store);
    await tester.pumpWidget(
      ChangeNotifierProvider<ProfileGlucoseState>(
        create: (_) => ProfileGlucoseState(
          unit: GlucoseUnit.mgdl,
          targetLow: 70,
          targetHigh: 180,
          urgentLow: 55,
          low: 70,
          high: 180,
          urgentHigh: 250,
        ),
        child: MaterialApp(
          theme: AppTheme.light,
          localizationsDelegates: Locales.delegates,
          supportedLocales: Locales.supportedLocales,
          home: Scaffold(
            body: SingleChildScrollView(
              child: ListenableBuilder(
                listenable: controller,
                builder: (_, _) => SensorCompanionList(controller: controller),
              ),
            ),
          ),
        ),
      ),
    );
    await settleLocalized(tester);
    return controller;
  }

  testWidgets('lists the held sensor with its value and takeover', (
    tester,
  ) async {
    await pumpList(tester);
    expect(find.text('FreeStyle Libre 3'), findsOneWidget);
    expect(find.textContaining('120'), findsOneWidget);
    expect(find.textContaining('after warm-up'), findsOneWidget);
    expect(find.text('Add another sensor'), findsOneWidget);
  });

  testWidgets('a tap asks before switching the main sensor', (tester) async {
    final controller = await pumpList(tester);
    await tester.tap(find.text('FreeStyle Libre 3'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Switch'));
    await tester.pumpAndSettle();
    expect(controller.madePrimary, ['MAC']);
  });

  testWidgets('add opens the pairing form, a second tap closes it', (
    tester,
  ) async {
    final controller = await pumpList(tester);
    await tester.tap(find.text('Add another sensor'));
    await tester.pumpAndSettle();
    expect(controller.adding, isTrue);
    expect(find.text('Cancel adding'), findsOneWidget);
    await tester.tap(find.text('Dexcom G7'));
    await tester.pumpAndSettle();
    expect(controller.pairingType, SensorType.dexcomG7);
    expect(controller.pairingCodeField, same(controller.addCode));
    await tester.tap(find.text('Cancel adding'));
    await tester.pumpAndSettle();
    expect(controller.adding, isFalse);
  });

  testWidgets('the stop button asks before stopping', (tester) async {
    await pumpList(tester);
    await tester.tap(find.byTooltip('Stop this sensor'));
    await tester.pumpAndSettle();
    expect(find.text('Stop this sensor?'), findsOneWidget);
  });
}
