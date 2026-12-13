import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import '../cgm/cgm_connection.dart';
import '../cgm/cgm_store.dart';
import 'libre3_crypto.dart';
import 'libre3_glucose.dart';
import 'libre3_transport.dart';

/// FreeStyle Libre 3 implementation of [CgmConnection]: scan by the NFC-derived
/// MAC → connect → security handshake (via the Abbott blob behind
/// [Libre3Crypto]) → stream + decode one-minute readings + historical backfill →
/// persist. Emits the SAME callbacks as [G7Connection], so the service isolate,
/// controller, chart, stats, alarms and backend queue are all shared.
///
/// The Libre 3 holds a continuous link and streams every ~1 min, so its
/// [timing] tolerates far less silence than the G7's connect/deliver/drop cycle.
class Libre3Connection implements CgmConnection {
  Libre3Connection({
    required this.store,
    required this.crypto,
    this.onLog,
    this.onReading,
    this.onUpdate,
    this.onConnectionState,
    this.onArchive,
    this.sensorKey,
  });

  final CgmStore store;
  final Libre3Crypto crypto;

  /// The MAC this sensor is stored under, when it is not the primary's
  /// [CgmStore.resolvedKey] (an additional sensor, `docs/MULTI_SENSOR.md`).
  final String? sensorKey;

  final void Function(String line)? onLog;
  final void Function(CgmReading reading)? onReading;
  final void Function()? onUpdate;
  final void Function(bool connected)? onConnectionState;
  final void Function(Map<int, int> byEpochMinute)? onArchive;

  /// Standard Libre 3 wear time (14 days, from [SensorType.sessionLengthSec]) —
  /// used for the expiry/halftime warnings; the sensor also reports it in
  /// factory data, wired later.
  static final _sessionLengthSec = SensorType.abbottLibre3.sessionLengthSec;

  Libre3Transport? _transport;
  StreamSubscription? _glucoseSub;
  StreamSubscription? _historicSub;
  StreamSubscription? _clinicalSub;
  StreamSubscription? _connSub;

  final SplayTreeMap<int, int> _byTime = SplayTreeMap();
  CgmReading? _latest;
  DateTime? _sensorStart;
  bool _connecting = false;

  /// Persisted history is pulled into [_byTime] once per process so the backlog
  /// survives reconnects/isolate restarts and [_persistReadings] extends it
  /// instead of overwriting it with only what the sensor re-streams.
  bool _historyLoaded = false;

  /// Bumped by every [_teardown] so an in-flight [connect] can tell it was
  /// abandoned (watchdog force-reset, service restart, stop) and must close its
  /// own link instead of adopting it.
  ///
  /// This matters far more here than on the G7. The Libre 3 holds a CONTINUOUS
  /// link, so an abandoned one never drops by itself; [timing] force-resets a
  /// slow connect after only 3 min and reconnects with a zero backoff, so each
  /// abandoned attempt used to leave one more permanently-connected sensor link
  /// behind within minutes — the "several sensors connected, have to stop
  /// several times" report.
  int _generation = 0;

  String get _key => sensorKey ?? store.resolvedKey ?? '';

  @override
  bool get isConnected => _transport?.device.isConnected ?? false;

  @override
  bool get isConnecting => _connecting;

  @override
  int? get sessionLengthSec => _sessionLengthSec;

  @override
  int? get latestMgDl =>
      _latest?.glucoseMgDl ??
      (_byTime.isNotEmpty ? _byTime[_byTime.lastKey()] : null);

  @override
  double? get latestTrendPerMin => _latest?.trendMgDlPerMin;

  /// Continuous link, ~1-min stream: silence beyond a few minutes is a fault,
  /// and there is no connect/deliver/drop backoff to honour.
  ///
  /// [connectStuckAfter] must exceed the LONGEST legitimate [connect], or the
  /// watchdog force-resets an attempt that was about to succeed and immediately
  /// starts another. Worst case here: the scan (120 s) plus TWO handshake
  /// attempts — the pre-authorised one and, when the sensor rejects the cached
  /// kAuth, the full cert exchange after a 2 s pause — each of which is a 35 s
  /// connect + 30 s service discovery + a 40 s handshake. That is ~5.5 min, so
  /// the old 3 min aborted normal reconnects on the fallback path (and, before
  /// the [_generation] fix, leaked the link each time).
  @override
  CgmTiming get timing => const CgmTiming(
    staleAfter: Duration(minutes: 6),
    restartAfter: Duration(minutes: 12),
    processRestartAfter: Duration(minutes: 20),
    connectStuckAfter: Duration(minutes: 7),
    reconnectBackoff: Duration.zero,
    expectsContinuousLink: true,
  );

  @override
  SplayTreeMap<int, int> get history => _byTime;

  void _log(String line) => onLog?.call(line);

  String _hex(List<int> bytes) =>
      bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();

  @override
  Future<void> connect() async {
    if (_connecting) {
      return;
    }
    _connecting = true;
    await _teardown();
    final key = _key;
    final mac = key.isEmpty ? null : store.libreMac(key);
    if (mac == null) {
      _log('no Libre 3 activation on file — scan the sensor with NFC first');
      _connecting = false;
      return;
    }
    if (!_historyLoaded && key.isNotEmpty) {
      _historyLoaded = true;
      _byTime.addAll(store.loadReadings(key));
    }

    final generation = _generation;
    bool abandoned() => generation != _generation;

    try {
      _log('scanning for Libre 3 $mac…');
      final device = await Libre3Transport.scanForMac(mac, log: _log);
      if (device == null) {
        _log('Libre 3 not found');
        return;
      }
      // Torn down while we scanned (up to 120 s) — don't open a link nobody is
      // waiting for.
      if (abandoned()) {
        _log('Libre 3 connect abandoned before connecting');
        return;
      }
      final transport = await _handshake(device, key);
      if (transport == null) {
        return;
      }
      // Torn down during connect + handshake: close this link rather than
      // adopting one the caller has given up on.
      if (abandoned()) {
        _log('Libre 3 connect abandoned mid-handshake');
        await _dropTransport(transport);
        return;
      }
      _glucoseSub = transport.glucoseStream.listen(_onGlucose);
      _historicSub = transport.historicStream.listen(_onHistoric);
      _clinicalSub = transport.clinicalStream.listen(_onClinical);
      _connSub = transport.device.connectionState.listen((state) {
        if (state == BluetoothConnectionState.disconnected) {
          _log('Libre 3 link dropped');
          onConnectionState?.call(false);
        }
      });
      // _transport already points at this link (published in _tryHandshake) —
      // the checks above are what confirm it is still the one we should keep.
      onConnectionState?.call(true);
      _log('Libre 3 connected — streaming');
    } catch (error) {
      _log('ERROR: $error');
    } finally {
      _connecting = false;
    }
  }

  /// Handshake with the cached kAuth (fast, pre-authorised path) and fall back to
  /// the full cert exchange once if the sensor rejects it — a cached key it no
  /// longer honours (observed after a reinstall + backend restore: the sensor
  /// terminates the link on our challenge response) would otherwise fail every
  /// reconnect forever. The key is dropped so the next attempt goes full directly.
  Future<Libre3Transport?> _handshake(
    BluetoothDevice device,
    String key,
  ) async {
    final cached = store.libreAuthKey(key);
    final transport = await _tryHandshake(device, key, cached);
    if (transport != null || cached == null) {
      return transport;
    }
    _log('Libre 3 pre-authorised handshake failed — retrying full pairing');
    await store.clearLibreAuthKey(key);
    await Future<void>.delayed(const Duration(seconds: 2));
    return _tryHandshake(device, key, null);
  }

  /// One connect + handshake attempt ([cachedAuthKey] null = full cert exchange).
  /// Returns the live transport, or null after tearing a failed attempt down.
  ///
  /// The transport is published to [_transport] the moment it exists — BEFORE
  /// `connectAndBind` (a 35 s connect + 30 s service discovery) and the cert
  /// exchange, which together run for minutes. Until that assignment [_teardown]
  /// had nothing to disconnect, so an abandoned attempt left a fully connected,
  /// streaming sensor behind that nothing owned. See [_generation].
  Future<Libre3Transport?> _tryHandshake(
    BluetoothDevice device,
    String key,
    Uint8List? cachedAuthKey,
  ) async {
    final transport = Libre3Transport(
      device: device,
      crypto: crypto,
      blePin: store.librePin(key),
    );
    _transport = transport;
    try {
      await transport.connectAndBind(log: _log);
      final authKey = await transport.runHandshake(
        cachedAuthKey: cachedAuthKey,
        log: _log,
      );
      await store.saveLibreAuthKey(key, authKey);
      return transport;
    } catch (error) {
      _log('ERROR: $error');
      await _dropTransport(transport);
      return null;
    }
  }

  /// Close [transport] and stop tracking it — but only clear [_transport] when it
  /// still points at this one, so a failed first handshake can't null out the
  /// link a concurrent teardown or the retry attempt has already put there.
  Future<void> _dropTransport(Libre3Transport transport) async {
    if (identical(_transport, transport)) {
      _transport = null;
    }
    await transport.dispose();
  }

  void _onGlucose(List<int> plaintext) {
    final reading = Libre3GlucoseCodec.parseOneMinuteReading(
      Uint8List.fromList(plaintext),
    );
    if (reading == null) {
      _log('Libre 3 one-minute parse failed (${plaintext.length} B)');
      return;
    }
    _log(
      'Libre 3 reading: ${reading.glucoseMgDl} mg/dL @ ${reading.secsSinceStart}s',
    );
    // The newest point we already hold BEFORE this reading — the backfill start
    // (so we only pull the gap we missed, not the whole buffer).
    final priorMax = _byTime.isEmpty ? null : _byTime.lastKey();
    _latest = reading;
    _anchorSensorStart(reading.secsSinceStart);
    _persistSensorStart();
    if (reading.glucoseMgDl != null) {
      _byTime[reading.secsSinceStart] = reading.glucoseMgDl!;
      _persistReadings();
      _persistLatest(reading);
      _archiveKnown();
    }
    onReading?.call(reading);
    onUpdate?.call();
    if (_transport != null) {
      _requestGapFill(reading.secsSinceStart, priorMax);
    }
  }

  /// The most history we ask the sensor to replay after a gap. The Libre 3's real
  /// BLE backfill depth is unverified, so this is a deliberately conservative,
  /// tunable cap (the real buffer may be shorter or longer).
  static const int _maxBackfillMinutes = 6 * 60;

  /// Don't pester the patch for gaps smaller than this c— the normal 1-min stream
  /// needs no catch-up; only a real disconnect leaves a bigger hole.
  static const int _minBackfillGapMin = 2;

  /// The clinical (1-min) buffer's depth. A gap older than this window needs the
  /// coarser 5-min historic buffer for the part clinical can no longer reach.
  static const int _clinicalWindowMin = 2 * 60;

  /// Gap fill after a reconnect: ask the sensor's own buffers for what we missed
  /// since [priorMax]. The 1-minute clinical buffer (2 h deep) covers a recent
  /// gap at full resolution; only when the gap is older than that window do we
  /// also pull the coarser 5-minute historic buffer for the overflow. The two
  /// writes are serialised (Juggluco queues patch-control commands one at a
  /// time). Replies merge back through [_onClinical] / [_onHistoric]. Only fires
  /// on a real gap ([backfillStartLifeCount]) — checked on EVERY live reading,
  /// not once per connect, so a gap that opens on the continuous link (dropped
  /// notifications without a disconnect) is caught the moment the stream resumes,
  /// while the normal 1-min cadence (1-min gap, below the threshold) never fires.
  Future<void> _requestGapFill(int liveSecs, int? priorMax) async {
    final transport = _transport;
    if (transport == null || !_activeBackfillWrite) {
      return;
    }
    final liveLifeCount = liveSecs ~/ 60;
    final from = backfillStartLifeCount(liveSecs, priorMax);
    if (from == null) {
      return;
    }
    _log(
      'Libre 3 gap-fill: requesting from life count $from '
      '(live $liveLifeCount, prior ${priorMax == null ? '—' : priorMax ~/ 60})',
    );
    await transport.requestClinical(from);
    if (liveLifeCount - from > _clinicalWindowMin) {
      await transport.requestBackfill(from);
    }
  }

  /// Kill-switch for the patch-control gap-fill requests (clinical + historic).
  /// Both commands are faithful Juggluco ports, confirmed working on real
  /// hardware. Set to `false` if a sensor ever reacts badly to the write.
  static const bool _activeBackfillWrite = true;

  /// The life count (minutes since activation) to start a backfill request from,
  /// or null when the gap since [priorMax] is too small to bother. Only pulls the
  /// gap we missed, capped at [_maxBackfillMinutes]. Pure so it is unit-tested.
  @visibleForTesting
  static int? backfillStartLifeCount(int liveSecs, int? priorMax) {
    final liveLifeCount = liveSecs ~/ 60;
    final gapMinutes = priorMax == null
        ? _maxBackfillMinutes
        : liveLifeCount - (priorMax ~/ 60);
    if (gapMinutes < _minBackfillGapMin) {
      return null;
    }
    final span = gapMinutes > _maxBackfillMinutes
        ? _maxBackfillMinutes
        : gapMinutes;
    final from = liveLifeCount - span;
    return from < 0 ? 0 : from;
  }

  void _onHistoric(List<int> plaintext) => _mergeBuffered(
    'historic',
    plaintext,
    Libre3GlucoseCodec.parseHistorical(Uint8List.fromList(plaintext)),
  );

  void _onClinical(List<int> plaintext) => _mergeBuffered(
    'clinical',
    plaintext,
    Libre3GlucoseCodec.parseClinical(Uint8List.fromList(plaintext)),
  );

  /// Merge a decoded historic/clinical buffer packet into the session history +
  /// archive. Logs the raw plaintext and the decoded records so a wrong stride /
  /// layout is diagnosable on-device.
  void _mergeBuffered(
    String label,
    List<int> plaintext,
    List<Libre3HistoricalRecord> records,
  ) {
    _log(
      'Libre 3 $label notification: ${plaintext.length} B '
      '(${_hex(plaintext)}) → ${records.length} record(s): '
      '${records.map((record) => '${record.secsSinceStart ~/ 60}m=${record.glucoseMgDl}').join(', ')}',
    );
    if (records.isEmpty) {
      return;
    }
    for (final record in records) {
      _byTime[record.secsSinceStart] = record.glucoseMgDl;
    }
    _persistReadings();
    _archiveKnown();
    onUpdate?.call();
  }

  /// Anchor the session start ONCE and keep it stable. The sensor clock is
  /// minute-granular, so recomputing `now - secsSinceStart` every reading would
  /// jitter the start ±60 s and smear the archive's absolute timestamps. Re-anchor
  /// only on a large jump (a swapped sensor / session reset).
  void _anchorSensorStart(int secsSinceStart) {
    final candidate = DateTime.now().subtract(
      Duration(seconds: secsSinceStart),
    );
    final current = _sensorStart ?? store.loadSensorStart(_key);
    if (current == null ||
        current.difference(candidate).abs() > const Duration(minutes: 5)) {
      _sensorStart = candidate;
    } else {
      _sensorStart = current;
    }
  }

  Future<void> _persistSensorStart() async {
    final start = _sensorStart;
    if (_key.isNotEmpty && start != null) {
      await store.saveSensorStart(_key, start);
    }
  }

  Future<void> _persistReadings() async {
    if (_key.isNotEmpty && _byTime.isNotEmpty) {
      await store.saveReadings(_key, _byTime);
    }
  }

  Future<void> _persistLatest(CgmReading reading) async {
    if (_key.isEmpty) {
      return;
    }
    await store.saveLatest(
      _key,
      mgdl: reading.glucoseMgDl,
      trendTenths: reading.trendTenths,
      state: reading.state,
      secsSinceStart: reading.secsSinceStart,
    );
  }

  void _archiveKnown() {
    final start = _sensorStart;
    if (start == null || _byTime.isEmpty) {
      return;
    }
    final byMinute = <int, int>{};
    _byTime.forEach((secs, mgdl) {
      final at = start.add(Duration(seconds: secs));
      byMinute[at.millisecondsSinceEpoch ~/ 60000] = mgdl;
    });
    onArchive?.call(byMinute);
  }

  Future<void> _teardown() async {
    _generation++;
    await _glucoseSub?.cancel();
    await _historicSub?.cancel();
    await _clinicalSub?.cancel();
    await _connSub?.cancel();
    _glucoseSub = _historicSub = _clinicalSub = _connSub = null;
    await _transport?.dispose();
    _transport = null;
  }

  @override
  Future<void> dispose() async {
    await _teardown();
    onConnectionState?.call(false);
  }
}
