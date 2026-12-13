// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';
import 'dart:typed_data';

import 'package:cgm_ble/cgm_ble.dart';
import 'package:cgm_core/cgm_core.dart' as cgm;

import 'dexcom_g7_auth_session.dart';
import 'dexcom_g7_glucose.dart';

/// Caratteristica glucosio del G7 — UUID DA CONFERMARE con il formato reale.
const _g7GlucoseUuid = 'f8083536-849e-531c-c594-30f1f86a4ea5';
const _g7ServiceUuid = 'f8083532-849e-531c-c594-30f1f86a4ea5';

class DexcomG7Session implements cgm.CgmSession {
  DexcomG7Session({
    required cgm.DiscoveredSensor sensor,
    required BleConnection connection,
  }) : _sensor = sensor,
       _connection = connection,
       _snapshot = cgm.CgmSessionSnapshot(
         stage: cgm.CgmSyncStage.connecting,
         statusText: 'Collegamento a ${sensor.displayName}',
         sensor: sensor,
         capabilities: sensor.capabilities,
         sessionInfo: const cgm.CgmSessionInfo(warmupMinutes: 30),
       ),
       _snapshotController =
           StreamController<cgm.CgmSessionSnapshot>.broadcast();

  final cgm.DiscoveredSensor _sensor;
  final BleConnection _connection;
  final cgm.CgmSessionSnapshot _snapshot;
  final StreamController<cgm.CgmSessionSnapshot> _snapshotController;
  final List<StreamSubscription<List<int>>> _subscriptions = [];
  bool _closed = false;
  Uint8List? _sessionKey;

  @override
  cgm.DiscoveredSensor get sensor => _sensor;

  @override
  cgm.CgmSessionSnapshot get currentSnapshot => _snapshot;

  @override
  Stream<cgm.CgmSessionSnapshot> get snapshots => _snapshotController.stream;

  @override
  Stream<cgm.CgmLogEntry> get logs => const Stream.empty();

  @override
  cgm.CgmUnsafeAdmin? get unsafeAdmin => null;

  /// Avvia l'autenticazione J-PAKE + certificati + bonding, poi sottoscrive
  /// le notifiche glucosio. Chiamato dopo [connect] dal driver.
  Future<void> initialize({
    required String pairingCode,
    required DexcomG7Credentials credentials,
  }) async {
    _setSnapshot(
      _snapshot.copyWith(
        stage: cgm.CgmSyncStage.pairing,
        statusText: 'Autenticazione con il sensore…',
      ),
    );

    final auth = DexcomG7AuthSession(
      connection: _connection,
      pairingCode: pairingCode,
      credentials: credentials,
      onStatus: (status) =>
          _setSnapshot(_snapshot.copyWith(statusText: status)),
      timeout: const Duration(seconds: 15),
    );

    try {
      _sessionKey = await auth.authenticate();
      await _subscribeGlucose();
      _setSnapshot(
        _snapshot.copyWith(
          stage: cgm.CgmSyncStage.ready,
          statusText: 'Sensore collegato.',
        ),
      );
    } catch (error, stackTrace) {
      await _fail(error, stackTrace);
      rethrow;
    }
  }

  Future<void> _subscribeGlucose() async {
    final services = await _connection.discoverServices();
    late final BleCharacteristicRef glucose;
    var found = false;
    for (final service in services) {
      if (service.uuid.toLowerCase() != _g7ServiceUuid) continue;
      for (final c in service.characteristics) {
        if (c.characteristicUuid.toLowerCase() == _g7GlucoseUuid) {
          glucose = c;
          found = true;
          break;
        }
      }
      if (found) break;
    }
    if (!found) {
      throw StateError('Caratteristica glucosio G7 non trovata');
    }

    final stream = _connection.notifications(glucose);
    final sub = stream.listen(_handleGlucoseNotification);
    _subscriptions.add(sub);
    await _connection.setNotify(glucose, true);
  }

  void _handleGlucoseNotification(List<int> bytes) {
    final reading = DexcomG7GlucoseDecoder.decode(bytes);
    if (reading == null) return;

    final cgmReading = DexcomG7GlucoseDecoder.toCgmReading(reading);
    _applyReading(cgmReading);
  }

  void _applyReading(cgm.CgmReading reading) {
    final snapshot = _snapshot;
    final history = <cgm.CgmReading>[...snapshot.history, reading]
      ..sort((a, b) {
        final ta = a.recordedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        final tb = b.recordedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        return ta.compareTo(tb);
      });

    _setSnapshot(
      snapshot.copyWith(
        latestReading: reading,
        history: history.take(1440).toList(),
        sessionInfo: snapshot.sessionInfo.copyWith(
          elapsedMinutes: reading.sensorMinute,
        ),
      ),
    );
  }

  void _setSnapshot(cgm.CgmSessionSnapshot snapshot) {
    if (_closed) return;
    _snapshotController.add(snapshot);
  }

  Future<void> _fail(Object error, StackTrace stackTrace) async {
    _setSnapshot(
      _snapshot.copyWith(
        stage: cgm.CgmSyncStage.error,
        statusText: 'Errore sensore.',
        lastError: error.toString(),
      ),
    );
  }

  @override
  Future<void> refresh() async {}

  @override
  Future<void> refreshLiveData() async {}

  @override
  Future<void> syncHistory({
    bool includeRawHistory = false,
    int? requestedStartOffset,
  }) async {}

  @override
  Future<List<cgm.CgmCalibrationEntry>> fetchCalibrations() async => [];

  @override
  Future<void> submitCalibration({
    required int glucoseMgdl,
    int? sensorMinute,
    DateTime? recordedAt,
  }) async {}

  @override
  Future<List<cgm.CgmDiagnosticItem>> refreshDiagnostics() async => [];

  @override
  Future<void> disconnect() async {
    _closed = true;
    for (final sub in _subscriptions) await sub.cancel();
    _subscriptions.clear();
    await _snapshotController.close();
    try {
      await _connection.disconnect();
    } catch (_) {}
  }
}
