// SPDX-License-Identifier: GPL-3.0-only

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'dexcom_g7_auth_session.dart';

const _kCertificates = 'dexcom_g7.certificates';
const _kPrivateKey = 'dexcom_g7.private_key';

/// Credenziali del ricevitore Dexcom G7.
///
/// Le credenziali non vanno mai hardcodate nel codice sorgente. Vanno ottenute
/// esternamente (es. da un ricevitore Dexcom fisico) e conservate nel secure
/// storage del dispositivo.
class DexcomG7CredentialStore {
  DexcomG7CredentialStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  /// Salva certificati e chiave privata (valori base64).
  Future<void> save(DexcomG7Credentials credentials) async {
    final certsB64 = credentials.displayCertificates
        .map((c) => base64Encode(c))
        .join(',');
    await _storage.write(key: _kCertificates, value: certsB64);
    await _storage.write(
      key: _kPrivateKey,
      value: base64Encode(credentials.displayPrivateKey),
    );
  }

  /// Carica le credenziali. Restituisce `null` se non sono state configurate.
  Future<DexcomG7Credentials?> load() async {
    final certsB64 = await _storage.read(key: _kCertificates);
    final keyB64 = await _storage.read(key: _kPrivateKey);
    if (certsB64 == null || keyB64 == null) return null;

    try {
      final certificates = certsB64.split(',')
          .where((e) => e.isNotEmpty)
          .map((e) => Uint8List.fromList(base64Decode(e)))
          .toList(growable: false);
      final privateKey = Uint8List.fromList(base64Decode(keyB64));

      if (certificates.length != 2 || privateKey.length != 32) return null;

      return DexcomG7Credentials(
        displayCertificates: certificates,
        displayPrivateKey: privateKey,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> clear() async {
    await _storage.delete(key: _kCertificates);
    await _storage.delete(key: _kPrivateKey);
  }
}
