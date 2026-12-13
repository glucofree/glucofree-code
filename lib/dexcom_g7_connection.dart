// SPDX-License-Identifier: GPL-3.0-only

import 'package:cgm_core/cgm_core.dart' as cgm;
import 'package:flutter/foundation.dart';

import 'direct_sensor_connection.dart';
import 'dexcom_g7_auth_session.dart';
import 'dexcom_g7_credentials.dart';
import 'dexcom_g7_driver.dart';
import 'dexcom_g7_session.dart';

class DexcomG7Connection extends DirectSensorConnection {
  DexcomG7Connection({
    DexcomG7CredentialStore? credentialStore,
    bool? supported,
  }) : _credentialStore = credentialStore ?? DexcomG7CredentialStore(),
       super(
         driver: DexcomG7Driver(),
         name: 'Dexcom G7 · Bluetooth diretto',
         supported:
             supported ??
             (!kIsWeb && defaultTargetPlatform == TargetPlatform.android),
         matchesCode: _matchesCode,
       );

  final DexcomG7CredentialStore _credentialStore;
  String? _pendingPairingCode;
  DexcomG7Credentials? _pendingCredentials;

  static bool _matchesCode(cgm.DiscoveredSensor sensor, String _) =>
      sensor.driverId == 'dexcom_g7';

  /// Configura codice di pairing e credenziali prima di chiamare [connect].
  Future<void> setCredentials({required String pairingCode}) async {
    final credentials = await _credentialStore.load();
    if (credentials == null) {
      throw StateError(
        'Credenziali Dexcom G7 non configurate. Caricale prima di collegare il sensore.',
      );
    }
    _pendingPairingCode = pairingCode;
    _pendingCredentials = credentials;
  }

  @override
  Future<void> connect() async {
    if (_pendingPairingCode == null || _pendingCredentials == null) {
      throw StateError('Chiama setCredentials() prima di connect().');
    }
    await super.connect();
    final session = this.session;
    if (session is DexcomG7Session) {
      await session.initialize(
        pairingCode: _pendingPairingCode!,
        credentials: _pendingCredentials!,
      );
    }
  }
}
