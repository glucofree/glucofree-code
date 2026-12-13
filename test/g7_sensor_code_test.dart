// SPDX-License-Identifier: GPL-3.0-only

import 'package:cgm_app/g7_sensor_code.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const gtin = '0100012345678905';
  const serial = '21123456789012';
  const dates = '1126040117270401';
  const code = '2400047';
  const label = '$gtin$serial$dates$code';

  test(
    'G7 metadata yields only the four-digit code, including leading zeros',
    () {
      expect(readG7ApplicatorCode(label), '0047');
      expect(readG7ApplicatorCode(']d2$gtin$serial\x1d$dates$code'), '0047');
      expect(readG7ApplicatorCode(']Q3$label'), '0047');
    },
  );

  test('Unrelated, truncated and malformed codes are rejected', () {
    expect(readG7ApplicatorCode('0047'), isNull);
    expect(readG7ApplicatorCode('https://example.com/0047'), isNull);
    expect(
      readG7ApplicatorCode(
        '$gtin$serial$dates'
        '240047',
      ),
      isNull,
    );
    expect(
      readG7ApplicatorCode(
        '$label'
        '1',
      ),
      isNull,
    );
    expect(hasG7PairingCodeFormat(' 0047 '), isTrue);
    expect(hasG7PairingCodeFormat('00x7'), isFalse);
    expect(hasG7PairingCodeFormat('12345'), isFalse);
  });

  testWidgets(
    'Manual entry validates format without marking a sensor as paired',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: G7SensorCodePage(modelName: 'Dexcom G7')),
      );
      final field = find.byType(TextFormField);
      final verify = find.text('Verifica il formato');
      await tester.enterText(field, '000');
      await tester.tap(verify);
      await tester.pumpAndSettle();
      expect(find.text('Inserisci esattamente quattro cifre.'), findsOneWidget);
      await tester.enterText(field, '0047');
      await tester.tap(verify);
      await tester.pumpAndSettle();
      expect(find.text('Formato del codice valido.'), findsOneWidget);
      expect(
        find.textContaining(
          'L’abbinamento Bluetooth diretto non è disponibile.',
        ),
        findsOneWidget,
      );
    },
  );
}
