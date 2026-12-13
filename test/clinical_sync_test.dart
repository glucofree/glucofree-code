// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';
import 'dart:convert';

import 'package:cgm_app/clinical_sync.dart';
import 'package:cgm_app/glucose.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'cloud starts disabled, keeps offline readings and retries after restart',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      final origin = Uri.parse('https://clinical.invalid');
      final key = List.filled(43, 'a').join();
      final measured = DateTime.now().subtract(const Duration(minutes: 1));
      final reading = GlucoseReading(measured, 116);
      var attempted = 0;
      final offline = ClinicalSync(
        origin,
        client: MockClient((request) async {
          expect(request.headers['Authorization'], 'Bearer $key');
          if (request.url.path.endsWith('/profile')) {
            return http.Response('{"shareExpiresAt":null}', 200);
          }
          attempted++;
          throw http.ClientException('offline');
        }),
      );
      await offline.initialize();
      offline.capture([reading]);
      expect(attempted, 0);
      await offline.activate(key, [reading]);
      expect(offline.enabled, isTrue);
      expect(attempted, 1);
      expect(offline.pendingCount, 1);
      offline.dispose();

      final recovered = Completer<void>();
      final sync = ClinicalSync(
        origin,
        client: MockClient((request) async {
          if (request.url.path.endsWith('/profile')) {
            return http.Response('{"shareExpiresAt":null}', 200);
          }
          expect(request.followRedirects, isFalse);
          expect(jsonDecode(request.body), {
            'readings': [
              {'measured': measured.millisecondsSinceEpoch, 'mgDl': 116},
            ],
          });
          attempted++;
          return http.Response('{"accepted":1}', 200);
        }),
      );
      sync.addListener(() {
        if (sync.pendingCount == 0 &&
            sync.lastUploaded != null &&
            !sync.syncing &&
            !recovered.isCompleted) {
          recovered.complete();
        }
      });
      try {
        await sync.initialize();
        await recovered.future.timeout(const Duration(seconds: 2));
        expect(attempted, 2);
        await sync.pause();
        sync.capture([GlucoseReading(DateTime.now(), 124)]);
        expect(sync.enabled, isFalse);
        expect(sync.pendingCount, 0);
      } finally {
        sync.dispose();
      }
    },
  );

  test(
    'the configured cloud origin must be HTTPS and contain only the origin',
    () {
      expect(ClinicalSync.configuredOrigin('http://example.com'), isNull);
      expect(ClinicalSync.configuredOrigin('https://example.com/path'), isNull);
      expect(ClinicalSync.configuredOrigin('https://user@example.com'), isNull);
      expect(
        ClinicalSync.configuredOrigin('https://example.com'),
        Uri.parse('https://example.com'),
      );
    },
  );
}
