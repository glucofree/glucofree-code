// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';

import 'package:cgm_ble/cgm_ble.dart';
import 'package:cgm_core/cgm_core.dart' as cgm;
import 'package:flutter/foundation.dart';

import 'glucose.dart';

/// Runs the pairing and reading lifecycle of a direct Bluetooth sensor driver.
class DirectSensorConnection extends ChangeNotifier implements GlucoseSource {
  DirectSensorConnection({
    required this._driver,
    required this.name,
    required this.supported,
    required this._matchesCode,
  });

  @override
  final String name;
  final bool supported;
  final cgm.CgmDriver _driver;
  final bool Function(cgm.DiscoveredSensor, String) _matchesCode;
  final _matches = <String, cgm.DiscoveredSensor>{};
  StreamSubscription<cgm.DiscoveredSensor>? _scan;
  Completer<void>? _scanFinished;
  StreamSubscription<cgm.CgmSessionSnapshot>? _updates;
  cgm.CgmSession? _session;
  cgm.CgmSessionSnapshot? _snapshot;
  Timer? _setupTimeout;
  Timer? _freshnessClock;
  bool _disposed = false;
  bool _scanning = false;
  bool _changingSession = false;
  String _status = 'Inserisci il seriale del sensore per collegarlo.';
  List<GlucoseReading> _history = const [];

  bool get busy => _scanning || _changingSession || _session != null;
  bool get canConnect => !busy && _matches.length == 1;
  bool get hasSession => _session != null;
  cgm.CgmSession? get session => _session;
  bool get sessionEnded => _snapshot?.health.expired == true;
  String get status {
    if (!supported) {
      return 'Per collegare un sensore apri GlucoFree su Android.';
    }
    final snapshot = _snapshot;
    if (snapshot != null &&
        snapshot.stage == cgm.CgmSyncStage.ready &&
        _hasUsableSignal(snapshot.health)) {
      if (hasCurrentReading) return 'Sensore collegato.';
      if (_history.isEmpty) {
        return 'Abbinamento riuscito. Attendo la prima lettura.';
      }
      return 'Sensore collegato. Attendo una nuova lettura.';
    }
    return _status;
  }

  @override
  bool get isSimulated => false;

  @override
  List<GlucoseReading> get history => _history;

  bool get hasCurrentReading {
    final snapshot = _snapshot;
    final latest = _history.lastOrNull;
    if (snapshot == null ||
        snapshot.stage != cgm.CgmSyncStage.ready ||
        !_hasUsableSignal(snapshot.health) ||
        _toReading(snapshot.latestReading)?.timestamp != latest?.timestamp ||
        latest == null) {
      return false;
    }
    return DateTime.now().difference(latest.timestamp) <=
        const Duration(minutes: 3);
  }

  void search(String entry) {
    if (!supported || busy) return;
    final code = entry.trim();
    if (code.isEmpty) {
      _setStatus('Inserisci il numero di serie.');
      return;
    }
    _matches.clear();
    _scanning = true;
    final scanFinished = Completer<void>();
    _scanFinished = scanFinished;
    _setStatus('Ricerca Bluetooth in corso…');
    _scan = _driver
        .scan(timeout: const Duration(seconds: 15), allowDuplicates: false)
        .listen(
          (sensor) {
            if (_matchesCode(sensor, code)) {
              _matches[sensor.deviceId] = sensor;
            }
          },
          onError: (Object error) {
            _matches.clear();
            _finishScan(_failureText(error));
          },
          onDone: () => _finishScan(switch (_matches.length) {
            0 => 'Sensore non trovato. Controlla il seriale e la distanza.',
            1 => 'Sensore trovato. Puoi abbinarlo.',
            _ => 'Più dispositivi corrispondono al seriale. Ripeti la ricerca.',
          }),
          cancelOnError: true,
        );
  }

  Future<bool> searchAndWait(String entry) async {
    search(entry);
    final scanFinished = _scanFinished;
    if (scanFinished != null) await scanFinished.future;
    return canConnect;
  }

  void clearSearch() {
    if (_matches.isEmpty || busy) return;
    _matches.clear();
    _setStatus('Avvia una nuova ricerca.');
  }

  void _finishScan(String message) {
    _scan = null;
    _scanning = false;
    _setStatus(message);
    final scanFinished = _scanFinished;
    _scanFinished = null;
    if (scanFinished != null && !scanFinished.isCompleted) {
      scanFinished.complete();
    }
  }

  Future<void> connect() async {
    if (!canConnect) return;
    final sensor = _matches.values.single;
    _matches.clear();
    _history = const [];
    _changingSession = true;
    _setStatus('Collegamento Bluetooth in corso…');
    try {
      final session = await _driver.connect(
        cgm.DiscoveredSensor(
          driverId: sensor.driverId,
          deviceId: sensor.deviceId,
          displayName: sensor.displayName,
          storageKey: sensor.storageKey,
          rssi: sensor.rssi,
          capabilities: sensor.capabilities.copyWith(
            supportsAutoUpdateControl: false,
            supportsCalibration: false,
            supportsUnsafeAdmin: false,
          ),
          metadata: {
            ...sensor.metadata,
            cgm.cgmAllowSessionActivationMetadataKey: 'false',
          },
        ),
      );
      if (_disposed) {
        await _releaseSession(null, session);
        return;
      }
      _session = session;
      _changingSession = false;
      _updates = session.snapshots.listen(
        _applySnapshot,
        onDone: () => unawaited(
          _close('Collegamento terminato. Controlla il sensore e riprova.'),
        ),
        onError: (Object error) => unawaited(_close(_failureText(error))),
      );
      _setupTimeout = Timer(const Duration(minutes: 2), () {
        unawaited(_close('Tempo di abbinamento scaduto.'));
      });
      _freshnessClock = Timer.periodic(const Duration(seconds: 15), (_) {
        if (!_disposed) notifyListeners();
      });
      _applySnapshot(session.currentSnapshot);
    } catch (error) {
      _changingSession = false;
      _setStatus(_failureText(error));
    }
  }

  void _applySnapshot(cgm.CgmSessionSnapshot snapshot) {
    if (_disposed || _session == null) return;
    if (snapshot.stage == cgm.CgmSyncStage.error ||
        snapshot.stage == cgm.CgmSyncStage.disconnected) {
      final failure = BleFailure.fromMetadata(snapshot.metadata);
      unawaited(
        _close(
          failure == null
              ? 'Collegamento terminato. Controlla il sensore e riprova.'
              : _failureText(failure),
        ),
      );
      return;
    }
    _snapshot = snapshot;
    if (snapshot.stage == cgm.CgmSyncStage.ready) {
      _setupTimeout?.cancel();
      if (_hasUsableSignal(snapshot.health)) _updateHistory(snapshot);
    }
    _setStatus(switch (snapshot.stage) {
      cgm.CgmSyncStage.ready when snapshot.health.signalLost =>
        'Segnale Bluetooth perso.',
      cgm.CgmSyncStage.ready when snapshot.health.expired =>
        'Sessione del sensore terminata.',
      cgm.CgmSyncStage.ready
          when snapshot.health.error || snapshot.health.malfunction =>
        'Il sensore segnala un errore.',
      cgm.CgmSyncStage.bonding || cgm.CgmSyncStage.pairing =>
        'Abbinamento in corso. Conferma la richiesta di Android se compare.',
      cgm.CgmSyncStage.syncing => 'Ricezione dei dati in corso…',
      cgm.CgmSyncStage.ready => 'Sensore collegato.',
      _ => 'Collegamento Bluetooth in corso…',
    });
  }

  bool _hasUsableSignal(cgm.CgmHealthSnapshot health) =>
      !(health.expired ||
          health.error ||
          health.malfunction ||
          health.signalLost);

  GlucoseReading? _toReading(cgm.CgmReading? reading) {
    final time = reading?.recordedAt;
    if (reading == null ||
        time == null ||
        reading.isDisplayProvisional ||
        reading.source == cgm.CgmRecordSource.raw ||
        reading.source == cgm.CgmRecordSource.calibration ||
        !reading.valueMgdl.isFinite ||
        reading.valueMgdl <= 0) {
      return null;
    }
    return GlucoseReading(time.toLocal(), reading.valueMgdl.round());
  }

  void _updateHistory(cgm.CgmSessionSnapshot snapshot) {
    final now = DateTime.now();
    final cutoff = now.subtract(const Duration(hours: 24));
    final byTime = {
      for (final reading in _history)
        if (!reading.timestamp.isBefore(cutoff)) reading.timestamp: reading,
    };
    for (final raw in [...snapshot.history, snapshot.latestReading]) {
      final reading = _toReading(raw);
      if (reading == null ||
          reading.timestamp.isBefore(cutoff) ||
          reading.timestamp.isAfter(now)) {
        continue;
      }
      byTime[reading.timestamp] = reading;
    }
    _history = List.unmodifiable(
      byTime.values.toList()
        ..sort((a, b) => a.timestamp.compareTo(b.timestamp)),
    );
  }

  Future<void> disconnect() =>
      _close('Sensore disconnesso.', clearHistory: true);

  Future<void> _close(String message, {bool clearHistory = false}) async {
    final session = _session;
    if (session == null) return;
    final updates = _updates;
    _session = null;
    _updates = null;
    _snapshot = null;
    _setupTimeout?.cancel();
    _freshnessClock?.cancel();
    _changingSession = true;
    if (clearHistory) _history = const [];
    _setStatus('Disconnessione in corso…');
    await _releaseSession(updates, session);
    _changingSession = false;
    _setStatus(message);
  }

  Future<void> _releaseSession(
    StreamSubscription<cgm.CgmSessionSnapshot>? updates,
    cgm.CgmSession? session,
  ) async {
    unawaited(updates?.cancel().catchError((Object _) {}));
    try {
      await session?.disconnect();
    } catch (_) {
      // Native error messages can contain device identifiers.
    }
  }

  void _setStatus(String message) {
    _status = message;
    if (!_disposed) notifyListeners();
  }

  String _failureText(Object error) => switch (error) {
    BleFailure(kind: BleFailureKind.permissionRequired) => 'Consenti Dispositivi nelle vicinanze. Su Android 11 e precedenti può servire la posizione.',
    BleFailure(kind: BleFailureKind.bluetoothOff) =>
      'Attiva il Bluetooth e riprova.',
    BleFailure(kind: BleFailureKind.bluetoothUnavailable) =>
      'Bluetooth Low Energy non disponibile.',
    BleFailure(kind: BleFailureKind.bondRejected) => 'Abbinamento rifiutato.',
    BleFailure(kind: BleFailureKind.bondTimedOut) =>
      'Tempo di abbinamento scaduto.',
    BleFailure(kind: BleFailureKind.sensorPossiblyInUse) =>
      'Il sensore potrebbe essere in uso da un altro lettore.',
    _ => 'Operazione Bluetooth non riuscita. Riprova con il sensore vicino.',
  };

  @override
  void dispose() {
    _disposed = true;
    _setupTimeout?.cancel();
    _freshnessClock?.cancel();
    final scanFinished = _scanFinished;
    _scanFinished = null;
    if (scanFinished != null && !scanFinished.isCompleted) {
      scanFinished.complete();
    }
    unawaited(_scan?.cancel().catchError((Object _) {}));
    unawaited(_releaseSession(_updates, _session));
    super.dispose();
  }
}
