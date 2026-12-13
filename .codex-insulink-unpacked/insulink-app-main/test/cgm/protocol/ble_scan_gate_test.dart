import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:insulink/src/cgm/protocol/ble_scan_gate.dart';

void main() {
  test('a second scan waits until the first has finished', () async {
    final order = <String>[];
    final firstDone = Completer<void>();
    final first = BleScanGate.shared.run(() async {
      order.add('first start');
      await firstDone.future;
      order.add('first end');
      return 1;
    });
    final second = BleScanGate.shared.run(() async {
      order.add('second start');
      return 2;
    });
    await Future<void>.delayed(Duration.zero);
    expect(order, ['first start']);
    firstDone.complete();
    expect(await first, 1);
    expect(await second, 2);
    expect(order, ['first start', 'first end', 'second start']);
  });

  test('a failed scan does not block the next one', () async {
    final failed = BleScanGate.shared.run<int>(
      () async => throw StateError(''),
    );
    await expectLater(failed, throwsStateError);
    expect(await BleScanGate.shared.run(() async => 3), 3);
  });
}
