import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insulink/src/inventory/inventory_delivery_list.dart';
import 'package:insulink/src/inventory/inventory_item.dart';
import 'package:insulink/src/inventory/inventory_item_card.dart';
import 'package:insulink/src/localization/locales.dart';
import 'package:insulink/src/theme/app_theme.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../support/locale_pump.dart';
import '../support/secure_storage_mock.dart';

/// The editor's delivery rows: a past one is marked due, a future one is not,
/// and the check button hands its delivery to the confirm callback.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final past = Delivery(
    atEpochMs: DateTime.now()
        .subtract(const Duration(days: 2))
        .millisecondsSinceEpoch,
    quantity: 10,
  );
  final future = Delivery(
    atEpochMs: DateTime.now()
        .add(const Duration(days: 5))
        .millisecondsSinceEpoch,
    quantity: 4,
  );

  Future<void> pumpLocalized(WidgetTester tester, Widget body) async {
    installSecureStorageMock();
    await Locales.init(['de', 'en']);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        locale: const Locale('en'),
        localizationsDelegates: Locales.delegates,
        supportedLocales: Locales.supportedLocales,
        home: Scaffold(body: body),
      ),
    );
    await settleLocalized(tester);
  }

  testWidgets('marks the due delivery and confirms it', (tester) async {
    final confirmed = <Delivery>[];
    await pumpLocalized(
      tester,
      InventoryDeliveryList(
        deliveries: [past, future],
        onAdd: () {},
        onEdit: (_) {},
        onConfirm: confirmed.add,
        onRemove: (_) {},
      ),
    );

    expect(find.text('Due, confirm on arrival'), findsOneWidget);
    await tester.tap(find.byIcon(PhosphorIconsBold.check).first);
    expect(confirmed, [past]);
  });

  testWidgets('the card asks to confirm a due delivery', (tester) async {
    InventoryItem pods(List<Delivery> deliveries) => InventoryItem(
      id: 'pods',
      name: 'Pods',
      stock: 5,
      baseStock: 10,
      daysPerUnit: 0,
      anchorMs: 0,
      deliveries: deliveries,
    );
    await pumpLocalized(
      tester,
      InventoryItemCard(item: pods([past, future]), onEdit: () {}),
    );
    expect(find.text('Delivery due. Tap to confirm it.'), findsOneWidget);

    await pumpLocalized(
      tester,
      InventoryItemCard(item: pods([future]), onEdit: () {}),
    );
    expect(find.text('Delivery due. Tap to confirm it.'), findsNothing);
  });
}
