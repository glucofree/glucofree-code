// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';

import 'package:cgm_ble/cgm_ble.dart';
import 'package:cgm_ble_flutter/cgm_ble_flutter.dart';
import 'package:cgm_core/cgm_core.dart' as cgm;
import 'package:flutter/foundation.dart';

import 'dexcom_g7_session.dart';

/// Servizio CGM Dexcom G7 (UUID già usato da dexcom_g7_auth_session.dart).
const _g7ServiceUuid = 'f8083532-849e-531c-c594-30f1f86a4ea5';

/// Company ID Dexcom nei dati produttore (già usato in ble_diagnostics.dart).
const _dexcomCompanyId = 0x00d0;

class DexcomG7Driver implements cgm.CgmDriver {
  DexcomG7Driver({BleTransport? transport})
    : _transport =
          transport ??
          const FlutterBluePlusTransport(androidUsesFineLocation: false);

  final BleTransport _transport;

  @override
  String get driverId => 'dexcom_g7';

  @override
  Stream<cgm.DiscoveredSensor> scan({
    Duration? timeout,
    bool allowDuplicates = true,
  }) async* {
    final seen = <String, cgm.DiscoveredSensor>{};
    await for (final result in _transport.scan(
      timeout: timeout,
      allowDuplicates: allowDuplicates,
      withServices: const [_g7ServiceUuid],
    )) {
      final candidate = _mapScanResult(result);
      if (candidate == null) continue;
      final existing = seen[candidate.deviceId];
      if (allowDuplicates ||
          existing == null ||
          existing.rssi != candidate.rssi) {
        seen[candidate.deviceId] = candidate;
        yield candidate;
      }
    }
  }

  @override
  Future<cgm.CgmSession> connect(cgm.DiscoveredSensor sensor) async {
    final connection = await _transport.connect(sensor.deviceId);
    return DexcomG7Session(sensor: sensor, connection: connection);
  }

  cgm.DiscoveredSensor? _mapScanResult(BleScanResult result) {
    final name = result.deviceName.trim();
    final serviceMatch = result.serviceUuids
        .map((uuid) => uuid.toUpperCase())
        .contains(_g7ServiceUuid.toUpperCase());

    final dexcomManufacturer = result.manufacturerData.any(
      (entry) => entry.companyId == _dexcomCompanyId,
    );

    if (!serviceMatch && name.isEmpty && !dexcomManufacturer) {
      return null;
    }

    final metadata = <String, String>{};
    final serial = _extractSerial(result);
    if (serial.isNotEmpty) metadata['serial'] = serial;

    return cgm.DiscoveredSensor(
      driverId: driverId,
      deviceId: result.deviceId,
      displayName: name.isEmpty ? 'Dexcom G7' : name,
      storageKey: 'dexcom_g7.${result.deviceId}',
      rssi: result.rssi,
      capabilities: const cgm.CgmCapabilities(
        supportsDirectBle: true,
        supportsVendorPairing: true,
        supportsHistory: true,
      ),
      advertisement: cgm.CgmAdvertisement(
        payloadHex: result.serviceData[_g7ServiceUuid]?.join('') ?? '',
      ),
      metadata: metadata,
      notes: dexcomManufacturer
          ? 'Abbinato per produttore Dexcom (0x00d0).'
          : 'Abbinato per servizio CGM Dexcom G7.',
    );
  }

  String _extractSerial(BleScanResult result) {
    // Da affinare quando il formato esatto dei dati produttore/servizio G7 è noto.
    // Se l'annuncio contiene un seriale, lo esponiamo qui per l'abbinamento col
    // codice a 4 cifre. Altrimenti l'utente sceglie il dispositivo tra quelli trovati.
    return '';
  }
}
