// SPDX-License-Identifier: GPL-3.0-only

import 'package:cgm_core/cgm_core.dart' as cgm;

/// Risultato della decodifica di un pacchetto glucosio Dexcom G7 ricevuto via BLE.
class DexcomG7GlucoseReading {
  const DexcomG7GlucoseReading({
    required this.valueMgdl,
    required this.recordedAt,
    this.sensorMinute,
    this.trend,
    this.rawValue,
    this.isDisplayProvisional = false,
  });

  final double valueMgdl;
  final DateTime recordedAt;
  final int? sensorMinute;
  final String? trend;
  final int? rawValue;
  final bool isDisplayProvisional;
}

/// Decoder dei pacchetti glucosio del Dexcom G7.
///
/// ATTENZIONE: il layout esatto dei byte del pacchetto glucosio G7 non è
/// presente nel repository. Va completato con il formato reale (da fonti
/// comunitarie come xDrip+/Juggluco o dall'SDK partner). Qui sotto c'è uno
/// scheletro che restituisce `null` finché non viene implementato il parsing
/// effettivo.
class DexcomG7GlucoseDecoder {
  static DexcomG7GlucoseReading? decode(List<int> bytes) {
    // TODO: sostituire con il parsing reale dei byte G7.
    // Esempio (NON confermato):
    //   byte 0-1  : valore glucosio
    //   byte 2-5  : timestamp / minuti sensore
    //   byte 6    : trend / stato
    if (bytes.length < 8) return null;

    final valueRaw = (bytes[0] | (bytes[1] << 8));
    final valueMgdl = valueRaw.toDouble() / 10.0; // ipotesi, da verificare

    return DexcomG7GlucoseReading(
      valueMgdl: valueMgdl,
      recordedAt: DateTime.now(), // da sostituire con timestamp dal pacchetto
      sensorMinute: bytes[2],
      rawValue: valueRaw,
    );
  }

  static cgm.CgmReading toCgmReading(DexcomG7GlucoseReading reading) {
    return cgm.CgmReading(
      valueMgdl: reading.valueMgdl,
      source: cgm.CgmRecordSource.vendor,
      sensorMinute: reading.sensorMinute,
      recordedAt: reading.recordedAt,
      rawValue: reading.rawValue,
      isDisplayProvisional: reading.isDisplayProvisional,
    );
  }
}
