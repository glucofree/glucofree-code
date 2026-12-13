import 'package:flutter_test/flutter_test.dart';
import 'package:insulink/src/cgm/cgm_store.dart';
import 'package:insulink/src/cgm/service/primary_archive.dart';

import '../../support/secure_storage_mock.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(installSecureStorageMock);

  final switchAt = DateTime.utc(2024, 1, 1, 10);
  final switchMinute = switchAt.millisecondsSinceEpoch ~/ 60000;

  test('keeps everything while the primary never took over', () async {
    final archive = PrimaryArchive(await CgmStore.open());
    final readings = {switchMinute - 30: 100, switchMinute: 110};
    expect(archive.keep(readings), readings);
  });

  test('drops minutes from before the primary took over', () async {
    final store = await CgmStore.open();
    await store.savePrimarySince(switchAt);
    final kept = PrimaryArchive(
      store,
    ).write({switchMinute - 5: 100, switchMinute: 110, switchMinute + 5: 120});
    expect(kept.keys, [switchMinute, switchMinute + 5]);
    await Future<void>.delayed(Duration.zero);
    final stored = store.archiveRange(
      switchAt.subtract(const Duration(hours: 1)),
      switchAt.add(const Duration(hours: 1)),
    );
    expect(stored.values.toList(), [110, 120]);
  });
}
