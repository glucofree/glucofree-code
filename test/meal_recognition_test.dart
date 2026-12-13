// SPDX-License-Identifier: GPL-3.0-only

import 'dart:typed_data';

import 'package:cgm_app/meal_recognition.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  final backend = Uri.parse('https://glucofree.example.com');
  final photo = Uint8List.fromList([1, 2, 3]);

  test(
    'checks readiness before sending a photo and reports the server reason',
    () async {
      final requests = <String>[];
      var analyzing = false;
      final client = MockClient((request) async {
        requests.add('${request.method} ${request.url.path}');
        if (request.method == 'GET') return http.Response('', 204);
        expect(analyzing, isTrue);
        return http.Response(
          '{"error":"meal_quota_reached"}',
          429,
          headers: {'content-type': 'application/json'},
        );
      });
      await expectLater(
        recognizeMealPhoto(
          backend: backend,
          client: client,
          photo: photo,
          note: '',
          onAnalyzing: () => analyzing = true,
        ),
        throwsA(
          isA<MealRecognitionError>().having(
            (e) => e.message,
            'message',
            contains('limite giornaliero'),
          ),
        ),
      );
      expect(requests, ['GET /api/meals/status', 'POST /api/meals/recognize']);
    },
  );

  test('unavailable service receives no photo', () async {
    final client = MockClient((request) async {
      expect(request.method, 'GET');
      return http.Response(
        '{"error":"meal_ai_unavailable"}',
        503,
        headers: {'content-type': 'application/json'},
      );
    });
    await expectLater(
      recognizeMealPhoto(
        backend: backend,
        client: client,
        photo: photo,
        note: '',
        onAnalyzing: () => fail('Photo would be sent'),
      ),
      throwsA(isA<MealRecognitionError>()),
    );
  });
}
