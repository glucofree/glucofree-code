import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:insulink/src/cgm/service/service_presence.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'band_device_info.dart';
import 'google_health_archive_merge.dart';
import 'google_health_handoff.dart';
import 'fitbit_heart_rate_monitor.dart';
import 'google_health_importer.dart';
import 'google_health_models.dart';
import 'google_health_sync.dart';
import 'health_permissions.dart';
import 'intraday_pulse_store.dart';
import 'pulse_sync.dart';

/// App-wide state for the Google Health integration: whether it is "connected" (Health
/// Connect read permission granted) and the cached metrics. Self-persists to
/// secure storage (like the Profile*State classes) so the flag and last values
/// survive a relaunch. Provided above the page tree so the Devices sub-page and
/// the Sport section observe the same value.
class GoogleHealthState extends ChangeNotifier with WidgetsBindingObserver {
  static const _kConnected = GoogleHealthHandoff.connectedKey;
  static const _kData = GoogleHealthHandoff.archiveKey;
  static const _storage = FlutterSecureStorage();
  static const _handoff = GoogleHealthHandoff();

  /// Foreground live-HR poll cadence (mirrors the service-isolate cadence). Kept
  /// modest — Google Health syncs into Health Connect slowly, so faster only burns battery.
  static const _liveHrEvery = Duration(seconds: 60);

  /// Full-metrics (incl. sleep) re-read cadence while the Sport page is open —
  /// Health Connect isn't push, so without this the daily metrics only refresh
  /// on page open and go stale on a long-open page.
  static const _metricsEvery = Duration(minutes: 5);

  /// How recently the band must have delivered for its bpm to count as live and
  /// be relayed. A few beats' grace over the band's ~1 Hz, so a short BLE hiccup
  /// does not blink the panel's reading out.
  static const _liveRelayMaxAge = Duration(seconds: 5);

  bool _connected;
  bool _busy = false;
  List<GoogleHealthDay> _archive;
  int? _latestHr;
  int? _latestHrAtMs;
  int? _bandRssi;
  BandDeviceInfo? _bandInfo;
  Timer? _liveTimer;
  Timer? _metricsTimer;

  /// Direct-BLE live pulse (a worn Fitbit), started with the Sport page. Its
  /// ~1 Hz samples are far fresher than Health Connect's slow sync, so they win
  /// [_applyLiveHr]'s newest-timestamp dedup while it streams.
  final FitbitHeartRateMonitor _bleMonitor = FitbitHeartRateMonitor();

  /// Granular intraday pulse archive + its backend sync. The live BLE samples
  /// are flushed here once a minute so the curve is persisted and mirrored to
  /// the account (not just held in the monitor's in-memory buffer).
  static const _pulseStore = IntradayPulseStore();
  DateTime? _lastPulseFlush;

  /// The Health Connect reader. Injectable so a test can stand in for the
  /// platform plugin.
  final GoogleHealthImporter _importer;

  GoogleHealthState(
    this._connected,
    this._archive,
    this._latestHr,
    this._latestHrAtMs, {
    GoogleHealthImporter? importer,
  }) : _importer = importer ?? GoogleHealthImporter();

  /// Registers the callback that receives live-HR pushes from the
  /// foreground-service isolate (see cgm_service `_maybePollHeartRate`). Called
  /// once when the provider is created (analog to `CgmController.init`).
  void init() {
    FlutterForegroundTask.addTaskDataCallback(_onTaskData);
    WidgetsBinding.instance.addObserver(this);
    // Live BLE pulse runs app-wide (not page-scoped) so the heart-rate tile on
    // the overview / sport page shows + animates the real-time value.
    _bleMonitor.addListener(_onBleHr);
    // Exactly one isolate holds the single band link at a time. The service
    // isolate hosts it for as long as the service runs (so bpm streams while the
    // app is backgrounded OR fully closed); this UI monitor only runs when NO
    // service is up, and stands down the moment a service HR push arrives (see
    // [_onTaskData]). No cross-isolate handoff message — the service does not
    // depend on the dying UI isolate to tell it to take over.
    unawaited(_startLocalBandIfNoService());
  }

  /// Start the UI-isolate band reader only when no foreground service is running
  /// to host it. When a service runs it owns the band and feeds us `t:'hr'`
  /// pushes instead, which is what keeps streaming once the app is gone.
  Future<void> _startLocalBandIfNoService() async {
    if (await const ServicePresence().running) {
      return;
    }
    await _bleMonitor.start();
  }

  /// Release the band while the app is away so the service's own reader can hold
  /// it; reclaim it on resume only if no service is running.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_startLocalBandIfNoService());
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      unawaited(_bleMonitor.stop());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _liveTimer?.cancel();
    _metricsTimer?.cancel();
    _bleMonitor.dispose();
    FlutterForegroundTask.removeTaskDataCallback(_onTaskData);
    super.dispose();
  }

  void _onTaskData(Object data) {
    if (data is! Map || data['t'] != 'hr') {
      return;
    }
    // A service HR push means the service now holds the band; stand our own
    // reader down so the two isolates never connect to it at once.
    if (_bleMonitor.isRunning) {
      unawaited(_bleMonitor.stop());
    }
    _bandRssi = data['rssi'] as int?;
    _adoptBandInfo(BandDeviceInfo.fromJson(data['info']));
    _applyLiveHr(data['v'] as int?, data['at'] as int?);
  }

  /// Foreground poll for while the Sport page is open — covers the case where
  /// the CGM foreground service (the background HR host) isn't running. Both
  /// paths feed [_applyLiveHr], deduplicated by timestamp.
  void startLive() {
    _liveTimer?.cancel();
    _metricsTimer?.cancel();
    _liveTimer = Timer.periodic(_liveHrEvery, (_) => _pollLiveHr());
    _metricsTimer = Timer.periodic(_metricsEvery, (_) => refreshIfConnected());
    _pollLiveHr();
  }

  void stopLive() {
    _liveTimer?.cancel();
    _liveTimer = null;
    _metricsTimer?.cancel();
    _metricsTimer = null;
  }

  /// Adopts the live BLE sample into [latestHr] and rebuilds observers on every
  /// monitor change (bpm AND status) so the tile's pulse tracks the live/idle
  /// state, not just fresh values.
  void _onBleHr() {
    _bandRssi = _bleMonitor.rssi;
    _adoptBandInfo(_bleMonitor.deviceInfo);
    _applyLiveHr(
      _bleMonitor.bpm,
      _bleMonitor.lastUpdate?.millisecondsSinceEpoch,
    );
    notifyListeners();
    _relayLivePulse();
    unawaited(_flushLivePulse());
  }

  /// Relays the current bpm to the account so the user's other devices (the web
  /// panel's workout vitals bar) can show it a second later.
  ///
  /// Only a genuinely fresh reading is relayed: [_onBleHr] also fires on status
  /// changes, and re-sending the last bpm then would keep refreshing the
  /// server's cache with a value the band never delivered — a disconnected band
  /// would look live on the panel forever. Going quiet is the signal that lets
  /// the cache expire.
  void _relayLivePulse() {
    final bpm = _bleMonitor.bpm;
    final at = _bleMonitor.lastUpdate;
    if (bpm == null || at == null) {
      return;
    }
    if (DateTime.now().difference(at) > _liveRelayMaxAge) {
      return;
    }
    PulseSync().pushLive(bpm);
  }

  /// Persists + syncs the live BLE samples buffered since the last flush, at
  /// most once a minute (the pulse store buckets to one point per minute, so
  /// flushing faster only rewrites today's blob for no extra resolution).
  Future<void> _flushLivePulse() async {
    final now = DateTime.now();
    final cutoff = _lastPulseFlush;
    if (cutoff != null && now.difference(cutoff).inSeconds < 60) {
      return;
    }
    _lastPulseFlush = now;
    final recent = [
      for (final sample in _bleMonitor.liveHistory)
        if (cutoff == null || sample.at.isAfter(cutoff)) sample,
    ];
    if (recent.isEmpty) {
      return;
    }
    final touched = await _pulseStore.merge(recent);
    PulseSync().push(touched);
  }

  Future<void> _pollLiveHr() async {
    if (!_connected) {
      return;
    }
    final latest = await GoogleHealthImporter().latestHeartRate();
    _applyLiveHr(latest.hr, latest.atMs);
  }

  /// Adopts a fresh HR sample only if it is newer than the current one, then
  /// persists + notifies so the `bpm` tile updates live.
  void _applyLiveHr(int? hr, int? atMs) {
    if (hr == null || atMs == null) {
      return;
    }
    if (_latestHrAtMs != null && atMs <= _latestHrAtMs!) {
      return;
    }
    _latestHr = hr;
    _latestHrAtMs = atMs;
    notifyListeners();
    unawaited(_persist());
  }

  /// The live-BLE Fitbit reader (streams while [startLive] is active). Exposed so
  /// a page can show its real-time bpm + status directly.
  FitbitHeartRateMonitor get liveHrMonitor => _bleMonitor;

  /// Whether a live bpm is arriving right now — the freshest reading is recent,
  /// from EITHER the UI band reader OR the service isolate's `t:'hr'` push. Drives
  /// the animated heart + the "live" banner, so they keep beating when the band is
  /// owned by the service (app backgrounded / band service-owned) and not just
  /// when this isolate's [liveHrMonitor] happens to be streaming.
  bool get hasLiveHr {
    final at = _latestHrAtMs;
    return at != null &&
        DateTime.now().millisecondsSinceEpoch - at <
            _liveHrMaxAge.inMilliseconds;
  }

  /// A band delivers ~1 Hz and the service relays at that rate; a few seconds'
  /// grace rides out a short BLE hiccup without blinking the pulse out.
  static const _liveHrMaxAge = Duration(seconds: 15);

  bool get connected => _connected;
  bool get busy => _busy;
  List<GoogleHealthDay> get archive => _archive;
  int? get latestHr => _latestHr;

  /// The band link's signal strength in dBm, only while its pulse is live: an
  /// RSSI from a link that has since dropped would read as a current one.
  int? get bandRssi => hasLiveHr ? _bandRssi : null;

  /// The band's model, serial and firmware as last read off it. Kept across
  /// disconnects and restarts: none of it changes while the band is away.
  BandDeviceInfo? get bandInfo => _bandInfo;

  /// Takes a freshly read [info] and persists it, if it is new.
  void _adoptBandInfo(BandDeviceInfo? info) {
    if (info == null || jsonEncode(info) == jsonEncode(_bandInfo)) {
      return;
    }
    _bandInfo = info;
    notifyListeners();
    unawaited(_persist());
  }

  int? get todayRestingHr => _latestOf((day) => day.restingHr);
  int? get lastSleepMinutes => _latestOf((day) => day.sleepMinutes);
  int? get latestRespiratoryRate => _latestOf((day) => day.respiratoryRate);

  int? _latestOf(int? Function(GoogleHealthDay) pick) {
    for (final day in _archive.reversed) {
      final value = pick(day);
      if (value != null) {
        return value;
      }
    }
    return null;
  }

  /// Why the last [connect] did not go through, or null after a success.
  ///
  /// Kept here rather than reported as a one-off event because it is not one: a
  /// denied permission or a missing Health Connect is a STANDING condition of
  /// the integration, true until the user changes something in the system
  /// settings. The status box renders it in place of its generic hint.
  GoogleHealthImportResult? get connectFailure => _connectFailure;
  GoogleHealthImportResult? _connectFailure;

  /// Grants Health Connect access + pulls the metrics; only marks connected on
  /// success (so a denied/unavailable result leaves the app unchanged).
  ///
  /// This is where the user asked to be asked: the prompt covers EVERY type the
  /// app reads, including the Sport page's steps/distance/calories/weight, so
  /// nothing pops up later on. The import right after reports the outcome.
  Future<GoogleHealthImportResult> connect() async {
    await HealthPermissions().request();
    final data = await _run();
    final ok = data.result == GoogleHealthImportResult.success;
    if (ok) {
      _connected = true;
      await _persist();
    }
    await _reportAccess(data.result);
    return data.result;
  }

  Future<void> disconnect() async {
    _connected = false;
    _connectFailure = null;
    await _storage.write(key: _kConnected, value: 'false');
    notifyListeners();
  }

  /// A full metrics import (30 days × ~12 Health Connect types) deserializes on
  /// the UI thread and froze it for 100+ ms (measured on a cold start). So an
  /// AUTOMATIC refresh — overview cold start/resume, Sport-tab open, the periodic
  /// timer — runs at most once per [_autoImportThrottle], shared across all of
  /// them by a persisted stamp so opening one screen doesn't re-import for the
  /// next. The tiles render from the persisted archive meanwhile, so this is a
  /// background update; a user pull-to-refresh passes [force] to always fetch.
  static const _autoImportThrottle = Duration(minutes: 15);

  /// Re-reads the metrics when connected. Returns true only when it actually
  /// imported, so callers can skip their follow-up (e.g. the steps import) on a
  /// throttled no-op. No-op when disconnected, throttled (unless [force]),
  /// already importing, or with the app in the background.
  ///
  /// The last two used to report success and stamp the throttle without reading
  /// anything: a refresh that met a running import, or the Sport page's timer
  /// firing in the background (where reads need a permission the user may not
  /// have granted, and the service's `BackgroundSleepImport` is the one that
  /// reads), then made the next resume skip its import, so new sleep could
  /// wait for days. What the service read is adopted first, either way.
  Future<bool> refreshIfConnected({bool force = false}) async {
    if (!_connected) {
      return false;
    }
    await _adoptBackgroundImport();
    if (_busy || !_inForeground) {
      return false;
    }
    if (!force && await _handoff.importedWithin(_autoImportThrottle)) {
      return false;
    }
    final data = await _run();
    await _reportAccess(data.result);
    if (data.result != GoogleHealthImportResult.success) {
      return false;
    }
    await _persist();
    await _handoff.stampImport();
    return true;
  }

  /// Whether Health Connect could serve the service's background import, but
  /// the user has not allowed it yet.
  bool get backgroundAccessMissing => _backgroundAccessMissing;
  bool _backgroundAccessMissing = false;

  /// Keeps the outcome of the last import visible on the device page. A
  /// permission withdrawn in Health Connect used to stop every import silently,
  /// with the old values still on screen as if nothing had happened.
  Future<void> _reportAccess(GoogleHealthImportResult result) async {
    final ok = result == GoogleHealthImportResult.success;
    _connectFailure = ok ? null : result;
    _backgroundAccessMissing = ok && await _importer.backgroundReadsMissing();
    notifyListeners();
  }

  /// Folds in the days the service read while the app was closed
  /// ([GoogleHealthHandoff]), then empties the inbox.
  Future<void> _adoptBackgroundImport() async {
    final inbox = await _handoff.inbox();
    if (inbox.isEmpty) {
      return;
    }
    _archive = GoogleHealthArchiveMerge(_archive).withFresh(inbox);
    await _persist();
    await _handoff.clearInbox(inbox);
    notifyListeners();
  }

  /// Whether the app is on screen. An unknown state (before the first lifecycle
  /// event) counts as on screen, so the cold-start import still runs.
  bool get _inForeground {
    final state = WidgetsBinding.instance.lifecycleState;
    return state != AppLifecycleState.paused &&
        state != AppLifecycleState.hidden &&
        state != AppLifecycleState.detached;
  }

  Future<GoogleHealthImport> _run() async {
    if (_busy) {
      return const GoogleHealthImport(GoogleHealthImportResult.success);
    }
    _busy = true;
    notifyListeners();
    try {
      final data = await _importer.import();
      if (data.result == GoogleHealthImportResult.success) {
        _merge(data);
        GoogleHealthSync().push(_archive);
      }
      return data;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  /// Folds the fresh read in per metric ([GoogleHealthArchiveMerge]): a read
  /// that came back empty never erases a stored night.
  void _merge(GoogleHealthImport data) {
    _archive = GoogleHealthArchiveMerge(_archive).withFresh(data.days);
    if (data.latestHr != null) {
      _latestHr = data.latestHr;
      _latestHrAtMs = data.latestHrAtMs;
    }
  }

  Future<void> _persist() async {
    await _storage.write(key: _kConnected, value: '$_connected');
    await _storage.write(
      key: _kData,
      value: jsonEncode({
        'days': [for (final day in _archive) day.toJson()],
        'hr': _latestHr,
        'hrAt': _latestHrAtMs,
        'band': _bandInfo?.toJson(),
      }),
    );
  }

  /// Merges backend-pulled days into the persisted archive (on sign-in and cold
  /// start), keeping the connected flag and latest HR. The account copy only
  /// fills what this device lacks ([GoogleHealthArchiveMerge.withAccount]): a
  /// night read here whose push never landed is newer than the account's copy
  /// and must survive it. The provider reads this on its next [load]. Static
  /// because the pull runs before/without a provider handle (like the other
  /// sign-in sync pulls).
  static Future<void> mergePersisted(List<GoogleHealthDay> days) async {
    if (days.isEmpty) {
      return;
    }
    final raw = await _storage.read(key: _kData);
    final map = raw == null
        ? <String, dynamic>{}
        : jsonDecode(raw) as Map<String, dynamic>;
    final local = [
      for (final day in (map['days'] as List? ?? []))
        GoogleHealthDay.fromJson((day as Map).cast()),
    ];
    map['days'] = [
      for (final day in GoogleHealthArchiveMerge(local).withAccount(days))
        day.toJson(),
    ];
    await _storage.write(key: _kData, value: jsonEncode(map));
  }

  static Future<GoogleHealthState> load() async {
    final connected = (await _storage.read(key: _kConnected)) == 'true';
    final raw = await _storage.read(key: _kData);
    var archive = <GoogleHealthDay>[];
    int? latestHr;
    int? latestHrAtMs;
    BandDeviceInfo? bandInfo;
    if (raw != null) {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      archive = [
        for (final day in map['days'] as List)
          GoogleHealthDay.fromJson(day as Map<String, dynamic>),
      ];
      latestHr = map['hr'] as int?;
      latestHrAtMs = map['hrAt'] as int?;
      bandInfo = BandDeviceInfo.fromJson(map['band']);
    }
    final withInbox = GoogleHealthArchiveMerge(
      archive,
    ).withFresh(await _handoff.inbox());
    return GoogleHealthState(connected, withInbox, latestHr, latestHrAtMs)
      .._bandInfo = bandInfo;
  }
}
