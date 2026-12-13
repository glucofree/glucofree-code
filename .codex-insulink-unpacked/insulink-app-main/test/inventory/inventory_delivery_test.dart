import 'package:flutter_test/flutter_test.dart';
import 'package:insulink/src/inventory/inventory_item.dart';

void main() {
  final now = DateTime(2026, 3, 1);
  final anchor = DateTime(2026, 2, 1).millisecondsSinceEpoch;
  const early = Delivery(atEpochMs: 1000, quantity: 10);
  const late = Delivery(atEpochMs: 2000, quantity: 5);

  InventoryItem pods({int stock = 3}) => InventoryItem(
    id: 'pods',
    name: 'Pods',
    stock: stock,
    baseStock: 20,
    daysPerUnit: 3,
    anchorMs: anchor,
    deliveries: const [early, late],
  );

  test('deliveries are equal by date and quantity', () {
    expect(Delivery.fromJson(early.toJson()), early);
    expect(early, isNot(late));
  });

  test(
    'a confirmed delivery adds its planned quantity and leaves the plan',
    () {
      final received = pods().withDeliveryReceived(early, 10, now);

      expect(received.stock, 13);
      expect(received.deliveries, [late]);
    },
  );

  test('a confirmed delivery takes a changed quantity', () {
    final received = pods().withDeliveryReceived(early, 7, now);

    expect(received.stock, 10);
    expect(received.deliveries, [late]);
  });

  test('a delivery confirmed with zero units only leaves the plan', () {
    final received = pods().withDeliveryReceived(late, 0, now);

    expect(received.stock, 3);
    expect(received.deliveries, [early]);
  });

  test('stock left keeps the decay anchor running', () {
    expect(pods().withDeliveryReceived(early, 10, now).anchorMs, anchor);
  });

  test('an empty item restarts the decay anchor at the delivery', () {
    final received = pods(stock: 0).withDeliveryReceived(early, 10, now);

    expect(received.anchorMs, now.millisecondsSinceEpoch);
    expect(received.withTimeDecay(now).stock, 10);
  });

  test('a delivery whose day has come is due until confirmed', () {
    expect(pods().hasDueDelivery(now), isTrue);
    expect(
      pods().hasDueDelivery(DateTime.fromMillisecondsSinceEpoch(500)),
      isFalse,
    );
    final confirmed = pods()
        .withDeliveryReceived(early, 10, now)
        .withDeliveryReceived(late, 5, now);
    expect(confirmed.hasDueDelivery(now), isFalse);
  });

  test('only one of two identical deliveries is confirmed', () {
    final doubled = pods().copyWith(deliveries: const [early, early]);

    final received = doubled.withDeliveryReceived(early, 10, now);

    expect(received.stock, 13);
    expect(received.deliveries, [early]);
  });
}
