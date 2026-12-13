// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart'
    show
        LicenseEntryWithLineBreaks,
        LicenseRegistry,
        defaultTargetPlatform,
        kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'aidex_connection.dart';
import 'ble_diagnostics.dart';
import 'dexcom_g7_connection.dart';
import 'care_data.dart';
import 'care_history.dart';
import 'care_page.dart';
import 'care_report.dart';
import 'care_report_page.dart';
import 'care_visit_page.dart';
import 'clinical_cloud_panel.dart';
import 'clinical_sync.dart';
import 'color_picker_dialog.dart';
import 'connections_page.dart';
import 'dexcom_connection.dart';
import 'direct_sensor_connection.dart';
import 'glucose.dart';
import 'meal_context.dart';
import 'monitor_notifications.dart';
import 'trend_chart.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(const [
      'GlucoFree',
    ], await rootBundle.loadString('LICENSE'));
  });
  final preferences = await SharedPreferences.getInstance();
  if (bleDiagnosticsEnabled) {
    runApp(
      CgmApp(
        preferences: preferences,
        source: const UnavailableGlucoseSource(),
      ),
    );
    return;
  }
  final connection = AidexConnection();
  final origin = ClinicalSync.configuredOrigin(
    const String.fromEnvironment('CGM_CLINICAL_ORIGIN'),
  );
  final clinical = connection.supported && origin != null
      ? ClinicalSync(origin)
      : null;
  const backendUrl = String.fromEnvironment('CGM_BACKEND_URL');
  final dexcomOrigin =
      kIsWeb &&
          const bool.fromEnvironment('CGM_LOCAL_SANDBOX') &&
          Uri.base.scheme == 'http' &&
          Uri.base.host == 'localhost' &&
          Uri.base.origin == backendUrl
      ? Uri.base
      : ClinicalSync.configuredOrigin(backendUrl);
  final mobile =
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);
  final dexcom =
      dexcomOrigin != null &&
          (mobile || (kIsWeb && dexcomOrigin.origin == Uri.base.origin))
      ? DexcomConnection(
          dexcomOrigin,
          sessionStorage: mobile ? const FlutterSecureStorage() : null,
        )
      : null;
  final dexcomBle = !kIsWeb && mobile ? DexcomG7Connection() : null;
  runApp(
    CgmApp(
      preferences: preferences,
      source: connection,
      aidex: connection,
      clinical: clinical,
      dexcom: dexcom,
      dexcomBle: dexcomBle,
      showAccountOnStart: true,
    ),
  );
  if (clinical != null) {
    unawaited(
      clinical.initialize().then((_) {
        connection.addListener(() => clinical.capture(connection.history));
        clinical.capture(connection.history);
        if (dexcomBle != null) {
          dexcomBle.addListener(() => clinical.capture(dexcomBle.history));
          clinical.capture(dexcomBle.history);
        }
      }),
    );
  }
  if (dexcom != null) unawaited(dexcom.restoreAccount(includeReadings: true));
}

const _defaultAccent = Color(0xff78e5bf);
const _appVersion = '0.8.0-alpha';
// Preserve colors saved by older versions as a preset index.
const _legacyAccents = [
  _defaultAccent,
  Color(0xff88c8ff),
  Color(0xffffab93),
  Color(0xffc0a4f0),
  Color(0xffffc56f),
  Color(0xffeea4c3),
];
const _windows = [1, 3, 6, 12, 24];
const _destinations = [
  (Icons.timeline_rounded, 'Andamento'),
  (Icons.tune_rounded, 'Preferenze'),
  (Icons.link_rounded, 'Connessioni'),
  (Icons.book_outlined, 'Diario'),
  (Icons.calculate_outlined, 'Carboidrati'),
];
const _widgetChannel = MethodChannel('org.glucofree.cgm_app/widgets');
const _portalColors = {
  ClinicalService.clarity: Color(0xff55b888),
  ClinicalService.libreView: Color(0xff559ee0),
  ClinicalService.careLink: Color(0xffe1a251),
  ClinicalService.pancares: Color(0xffb28bdc),
};

enum AlertTone {
  bell('Campana'),
  doublePulse('Doppio impulso'),
  chime('Tre note'),
  urgent('Allarme urgente'),
  local('File locale');

  const AlertTone(this.label);
  final String label;
}

enum AlertMode {
  soundAndVibration('Suono e vibrazione', sound: true, vibration: true),
  soundOnly('Solo suono', sound: true),
  vibrationOnly('Solo vibrazione', vibration: true),
  visualOnly('Né suono né vibrazione');

  const AlertMode(this.label, {this.sound = false, this.vibration = false});
  final String label;
  final bool sound;
  final bool vibration;
}

class CgmApp extends StatefulWidget {
  const CgmApp({
    super.key,
    required this.preferences,
    required this.source,
    this.dexcom,
    this.aidex,
    this.clinical,
    this.dexcomBle,
    this.showAccountOnStart = false,
  });

  final SharedPreferences preferences;
  final GlucoseSource source;
  final DexcomConnection? dexcom;
  final DexcomG7Connection? dexcomBle;
  final DirectSensorConnection? aidex;
  final ClinicalSync? clinical;
  final bool showAccountOnStart;

  @override
  State<CgmApp> createState() => _CgmAppState();
}

class _CgmAppState extends State<CgmApp> {
  late final SharedPreferences _preferences = widget.preferences;
  late bool _light = _preferences.getBool('light') ?? false;
  late GlucoseUnit _unit = (_preferences.getBool('mmol') ?? false)
      ? GlucoseUnit.mmolL
      : GlucoseUnit.mgDl;
  late int _hours = _windows.contains(_preferences.getInt('hours'))
      ? _preferences.getInt('hours')!
      : 6;
  late bool _advanced =
      _preferences.getBool('alertsAdvanced') ?? widget.aidex == null;
  late bool _customTarget = _preferences.getBool('target') ?? true;
  late int _customLow = (_preferences.getInt('low') ?? 70).clamp(55, 100);
  late int _customHigh = (_preferences.getInt('high') ?? 180).clamp(120, 250);
  bool get _target => !_advanced || _customTarget;
  int get _low => _advanced ? _customLow : 70;
  int get _high => _advanced ? _customHigh : 180;
  late int _alertLow = (_preferences.getInt('monitorAlertLow') ?? 70).clamp(
    55,
    100,
  );
  late int _alertHigh = (_preferences.getInt('monitorAlertHigh') ?? 180).clamp(
    120,
    250,
  );
  late bool _customStatus = _preferences.getBool('monitorStatus') ?? true;
  bool get _statusNotification => !_advanced || _customStatus;
  late bool _alerts = _preferences.getBool('alerts') ?? true;
  bool get _alertsEnabled => !_advanced || _alerts;
  late final _enabled = {
    for (final alert in DemoAlert.values)
      alert: _preferences.getBool('alert.${alert.name}') ?? true,
  };
  late Color _appAccent = Color(
    _preferences.getInt('customAccent') ??
        _legacyAccents[(_preferences.getInt('accent') ?? 0).clamp(
              0,
              _legacyAccents.length - 1,
            )]
            .toARGB32(),
  );
  late int _widgetBackground =
      _preferences.getInt('widgetBackground') ?? 0xff171b1b;
  late int _widgetAccent =
      _preferences.getInt('widgetAccent') ?? _appAccent.toARGB32();
  late double _widgetBackgroundOpacity =
      (_preferences.getInt('widgetBackgroundOpacity') ?? 100)
          .clamp(60, 100)
          .toDouble();
  late int? _chartAccent = _preferences.getInt('chartAccent');
  late SensorModel _sensor =
      SensorModel.values.asNameMap()[_preferences.getString('sensorModel')] ??
      SensorModel.g7;
  late ClinicalService? _clinicalService = ClinicalService.values
      .asNameMap()[_preferences.getString('clinicalService')];
  late ClinicalService? _activeService = ClinicalService.values
      .asNameMap()[_preferences.getString('activeClinicalService')];
  ClinicalService? get _workspaceService => widget.dexcom?.connected == true
      ? ClinicalService.clarity
      : _activeService;
  AudioPlayer? _player;
  final _serial = TextEditingController();
  late double _volume = (_preferences.getDouble('alertVolume') ?? .6).clamp(
    0,
    1,
  );
  late final _tones = {
    for (final alert in DemoAlert.values)
      alert:
          AlertTone.values.asNameMap()[_preferences.getString(
            'tone.${alert.name}',
          )] ??
          (alert == DemoAlert.urgentLow ? AlertTone.urgent : AlertTone.bell),
  };
  late final _modes = {
    for (final alert in DemoAlert.values)
      alert:
          AlertMode.values.asNameMap()[_preferences.getString(
            'alertMode.${alert.name}',
          )] ??
          switch (_preferences.getString('tone.${alert.name}')) {
            'silent' => AlertMode.visualOnly,
            _ => AlertMode.soundAndVibration,
          },
  };

  bool get _canPreviewVibration =>
      !kIsWeb &&
      (Theme.of(context).platform == TargetPlatform.android ||
          Theme.of(context).platform == TargetPlatform.iOS);

  final _localTones = <DemoAlert, (String, String)>{};
  late SensorAlertTracker _sensorAlerts = SensorAlertTracker();
  String? _sensorAlertSourceKey;
  DirectSensorConnection? _activeAlertSensor;
  (String, DateTime?, GlucoseUnit)? _lastStatus;
  (List<GlucoseReading>, GlucoseUnit, bool, DateTime?)? _lastCloudStatus;
  bool _cloudNotificationBlocked = false;
  bool _statusActive = false;
  bool _monitorUpdateFailed = false;
  final _pendingAlerts = <DemoAlert, String>{};
  bool _flushingAlerts = false;
  Timer? _refresh;
  AppLifecycleListener? _dexcomLifecycle;
  bool _enteredLocally = false;
  bool _showAccountAfterLogout = false;
  bool get _entered =>
      !(_showAccountAfterLogout || widget.showAccountOnStart) ||
      _enteredLocally ||
      _workspaceService != null;

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) {
      _widgetChannel.setMethodCallHandler((call) async {
        if (call.method == 'openRoute') {
          _openWidgetRoute(call.arguments as String?);
        }
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _publishWidgetSnapshot();
      _consumeWidgetRoute();
    });
    _careStore.addListener(_onCareChanged);
    unawaited(_careStore.load());
    widget.aidex?.addListener(_onSensorUpdate);
    widget.dexcomBle?.addListener(_onSensorUpdate);
    if ((widget.aidex?.supported == true) ||
        (widget.dexcomBle?.supported == true)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _onSensorUpdate();
      });
    }
    widget.dexcom?.addListener(_onDexcomUpdate);
    if (MonitorNotifications.available &&
        (widget.aidex?.supported == true || widget.dexcom != null)) {
      MonitorNotifications.channel.setMethodCallHandler((call) async {
        if (call.method == 'openOverview' && mounted) setState(() => _page = 0);
      });
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        try {
          final requested = await MonitorNotifications.takeOverview();
          if (mounted && requested) setState(() => _page = 0);
        } on PlatformException {
          // The default page already opens the overview.
        } on MissingPluginException {
          // Non-Android builds and widget tests have no native bridge.
        }
      });
    }
    if (widget.dexcom != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _updateCloudNotification();
      });
      _dexcomLifecycle = AppLifecycleListener(onResume: _refreshDexcom);
      _refresh = Timer.periodic(
        const Duration(minutes: 5),
        (_) => _refreshDexcom(),
      );
    }
  }

  void _refreshDexcom() {
    final connection = widget.dexcom;
    if (connection == null ||
        !connection.connected ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    unawaited(connection.synchronize());
  }

  @override
  void dispose() {
    _careStore.removeListener(_onCareChanged);
    _careStore.dispose();
    _careHistory.dispose();
    _refresh?.cancel();
    _dexcomLifecycle?.dispose();
    widget.aidex?.removeListener(_onSensorUpdate);
    widget.dexcomBle?.removeListener(_onSensorUpdate);
    widget.dexcom?.removeListener(_onDexcomUpdate);
    if (!kIsWeb) _widgetChannel.setMethodCallHandler(null);
    if (MonitorNotifications.available &&
        ((widget.aidex?.supported == true) ||
            (widget.dexcomBle?.supported == true) ||
            widget.dexcom != null)) {
      MonitorNotifications.channel.setMethodCallHandler(null);
    }
    if (MonitorNotifications.available &&
        (widget.aidex?.supported == true ||
            widget.dexcomBle?.supported == true)) {
      unawaited(_sendMonitoring(MonitorNotifications.stopStatus()));
    }
    _serial.dispose();
    _player?.dispose();
    super.dispose();
  }

  int _page = 0;
  final _navigatorKey = GlobalKey<NavigatorState>();
  (QuickCarbsAction, int)? _quickCarbsAction;
  int _quickActionVersion = 0;
  final _careStore = CareStore();
  final _careHistory = CareHistory();
  int _careTab = 0;
  int _carePageVersion = 0;
  bool _careAddMeal = false;

  void _onCareChanged() {
    if (mounted) setState(() {});
    unawaited(_publishWidgetSnapshot());
  }

  Future<void> _publishWidgetSnapshot() async {
    if (kIsWeb) return;
    final service = _workspaceService;
    final readings = service == ClinicalService.clarity
        ? (widget.dexcom?.history ?? const <GlucoseReading>[])
        : service == null || service == ClinicalService.pancares
        ? (widget.dexcomBle?.hasSession == true
              ? widget.dexcomBle!.history
              : widget.aidex?.history ?? widget.source.history)
        : const <GlucoseReading>[];
    final latest = readings.lastOrNull;
    final today = DateTime.now();
    final todayEvents =
        _careStore.events
            .where(
              (event) =>
                  event.at.year == today.year &&
                  event.at.month == today.month &&
                  event.at.day == today.day,
            )
            .toList()
          ..sort((a, b) => b.at.compareTo(a.at));
    final points = readings.length <= 1
        ? readings.map((reading) => reading.mgDl).toList()
        : readings
              .skip(readings.length > 36 ? readings.length - 36 : 0)
              .map((reading) => reading.mgDl)
              .toList();
    final previous = readings.length > 1 ? readings[readings.length - 2] : null;
    final derivedTrend = latest == null || previous == null
        ? 'Tendenza non disponibile'
        : latest.mgDl - previous.mgDl >= 5
        ? '↗ In salita'
        : latest.mgDl - previous.mgDl <= -5
        ? '↘ In discesa'
        : '→ Stabile';
    final trendLabel = switch (latest?.trend) {
      'doubleUp' => '↑↑ In forte salita',
      'singleUp' => '↑ In salita',
      'fortyFiveUp' => '↗ In salita',
      'flat' => '→ Stabile',
      'fortyFiveDown' => '↘ In discesa',
      'singleDown' => '↓ In discesa',
      'doubleDown' => '↓↓ In forte discesa',
      _ => derivedTrend,
    };
    final carbs = todayEvents.fold<double>(
      0,
      (sum, event) => sum + (event.carbs ?? 0),
    );
    final lastEvent = todayEvents.firstOrNull;
    String eventTime(CareEvent event) =>
        '${event.at.hour.toString().padLeft(2, '0')}:${event.at.minute.toString().padLeft(2, '0')}';
    final diaryExtra = todayEvents.length > 1
        ? '${eventTime(todayEvents[1])} · ${todayEvents[1].label}'
        : 'Unico evento di oggi';
    final carbsSummary = todayEvents
        .where((event) => (event.carbs ?? 0) > 0)
        .take(2)
        .map((event) => '${event.label} · ${event.carbs!.round()} g')
        .join('   ·   ');
    final snapshot = <String, Object?>{
      'glucose': latest?.display(_unit) ?? '—',
      'unit': _unit.label,
      'trend': trendLabel,
      'readingAge': latest == null
          ? 'In attesa di una lettura'
          : 'Lettura delle ${latest.timestamp.hour.toString().padLeft(2, '0')}:${latest.timestamp.minute.toString().padLeft(2, '0')}',
      'points': points,
      'diaryTitle': lastEvent?.label ?? 'Nessun evento oggi',
      'diaryDetail': lastEvent == null
          ? 'Apri il diario'
          : '${lastEvent.at.hour.toString().padLeft(2, '0')}:${lastEvent.at.minute.toString().padLeft(2, '0')} · ${lastEvent.note}',
      'diaryExtra': diaryExtra,
      'carbs': carbs.round().toString(),
      'carbsDetail': '${todayEvents.length} registrazioni oggi',
      'carbsSummary': carbsSummary.isEmpty
          ? 'Nessun pasto con carboidrati'
          : carbsSummary,
      'accent': _appAccent.toARGB32(),
      'widgetAccent': _widgetAccent,
      'widgetBackground': _preferences.getInt('widgetBackground') ?? 0xff171b1b,
      'widgetBackgroundOpacity': _widgetBackgroundOpacity.round(),
    };
    try {
      await _widgetChannel.invokeMethod<void>('saveSnapshot', snapshot);
    } on PlatformException {
      // Widgets are not available in web builds or while the native host is starting.
    } on MissingPluginException {
      // Widgets are not available on this platform configuration.
    }
  }

  Future<void> _consumeWidgetRoute() async {
    if (kIsWeb) return;
    try {
      final route = await _widgetChannel.invokeMethod<String>('takeRoute');
      _openWidgetRoute(route);
    } on PlatformException {
      // The app may start before the native widget channel is ready.
    } on MissingPluginException {
      // The web target has no home screen widgets.
    }
  }

  void _openWidgetRoute(String? route) {
    if (!mounted || route == null) return;
    switch (route) {
      case 'settings':
        setState(() => _page = 1);
      case 'connections':
        setState(() => _page = 2);
      case 'diary':
        _openCare(0);
      case 'carbs':
        _openCarbs();
      default:
        setState(() => _page = 0);
    }
  }

  void _openCare(int tab, {bool addMeal = false}) {
    setState(() {
      _page = 3;
      _careTab = tab;
      _careAddMeal = addMeal;
      _carePageVersion++;
    });
  }

  void _openCarbs([QuickCarbsAction? action]) {
    setState(() {
      _page = 4;
      _quickCarbsAction = action == null
          ? null
          : (action, ++_quickActionVersion);
    });
  }

  void _openReport([CareReport? initialReport]) {
    _navigatorKey.currentState?.push(
      MaterialPageRoute<void>(
        builder: (context) => Scaffold(
          drawer: _appDrawer(standalone: 'Report 90 giorni'),
          appBar: AppBar(
            title: const Text('Report'),
            leading: const BackButton(),
            actions: const [DrawerButton()],
          ),
          body: SafeArea(
            top: false,
            child: CareReportPage(
              loadReport: _loadCareReport,
              unit: _unit,
              initialReport: initialReport,
              onVisitDay: _visitReportDay,
              onPrepareVisit: (report) => _openVisit(null, report),
              openPrivateSharing: widget.clinical == null
                  ? null
                  : _openClinicalSharing,
            ),
          ),
        ),
      ),
    );
  }

  void _openVisit([Future<CareVisitEpisode>? episode, CareReport? report]) {
    _navigatorKey.currentState?.push(
      MaterialPageRoute<void>(
        builder: (context) => CareVisitPage(
          store: _careStore,
          unit: _unit,
          episode: episode,
          initialReport: report,
          loadReport: _loadCareReport,
          openReport: report == null ? _openReport : null,
          drawer: _appDrawer(standalone: 'Prepara la visita'),
        ),
      ),
    );
  }

  void _visitReportDay(CareReport report, CareReportDay day) {
    final start = day.date;
    final midnight = DateTime(start.year, start.month, start.day + 1);
    final end = midnight.isBefore(report.end) ? midnight : report.end;
    _openVisit(
      Future.value(
        careVisitEpisodeFromReport(
          report,
          id: 'report-${start.millisecondsSinceEpoch}',
          title: 'Giornata dal report',
          start: start,
          end: end,
        ),
      ),
      report,
    );
  }

  Future<CareVisitEpisode> _visitDiaryEpisode(CareEvent event) async {
    final start = event.at.subtract(const Duration(hours: 1));
    final end = start.add(const Duration(hours: 5));
    final selected = _workspaceService;
    final dexcom = widget.dexcom;
    var readings = <GlucoseReading>[];
    var source = 'Sensore';
    if (selected == ClinicalService.clarity && dexcom?.connected == true) {
      source = dexcom!.sandbox ? 'Dexcom · dati simulati' : 'Dexcom';
      readings = dexcom.history.toList();
      try {
        if (!readings.any((row) => row.timestamp.isBefore(event.at))) {
          final (history, simulated) = await dexcom.reportHistory();
          readings = history;
          if (simulated) source = 'Dexcom · dati simulati';
        }
      } catch (_) {
        // The diary episode can still be saved using the available readings.
      }
    } else if (selected == null || selected == ClinicalService.pancares) {
      final local = widget.source;
      final bleLocal = widget.dexcomBle;
      if (bleLocal != null && bleLocal.hasSession) {
        source = 'Sensore Bluetooth (G7 diretto)';
        readings = bleLocal.history.toList();
      } else {
        source = local.isSimulated
            ? '${local.name} · dati simulati'
            : 'Sensore Bluetooth';
        readings = local.history.toList();
      }
      if (!local.isSimulated) {
        try {
          final archived = await _careHistory.readWindow(start, end);
          readings = {
            for (final row in [...archived, ...readings])
              row.timestamp.millisecondsSinceEpoch: row,
          }.values.toList();
        } catch (_) {
          // Keep the readings already held by the live source.
        }
      }
    }
    return CareVisitEpisode(
      id: 'diary-${event.id}',
      title: event.label,
      start: start,
      end: end,
      source: source,
      note: event.note,
      readings: [
        for (final row in readings)
          if (!row.timestamp.isBefore(start) && !row.timestamp.isAfter(end))
            row,
      ],
    );
  }

  Widget _appDrawer({String? standalone}) => Drawer(
    child: SafeArea(
      child: Builder(
        builder: (context) {
          Widget link(
            IconData icon,
            String label,
            VoidCallback action, {
            bool selected = false,
          }) => ListTile(
            minLeadingWidth: 24,
            leading: Icon(icon),
            title: Text(label),
            selected: standalone == null ? selected : label == standalone,
            onTap: () {
              final navigation = Navigator.of(context);
              navigation.pop();
              if (label == standalone) return;
              if (standalone != null) {
                navigation.popUntil((route) => route.isFirst);
              }
              action();
            },
          );
          return ListView(
            padding: const EdgeInsets.symmetric(vertical: 12),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Text(
                  'Menu GlucoFree',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              link(
                Icons.timeline_rounded,
                'Andamento',
                () => setState(() => _page = 0),
                selected: _page == 0,
              ),
              link(
                Icons.book_outlined,
                'Diario',
                () => _openCare(0),
                selected: _page == 3 && _careTab == 0,
              ),
              link(
                Icons.medical_information_outlined,
                'Profilo terapeutico',
                () => _openCare(1),
                selected: _page == 3 && _careTab == 1,
              ),
              link(
                Icons.collections_bookmark_outlined,
                'Ricette personali',
                () => _openCare(2),
                selected: _page == 3 && _careTab == 2,
              ),
              link(
                Icons.insert_chart_outlined,
                'Report 90 giorni',
                _openReport,
              ),
              link(Icons.event_note_outlined, 'Prepara la visita', _openVisit),
              const Divider(),
              link(
                Icons.calculate_outlined,
                'Carboidrati',
                _openCarbs,
                selected: _page == 4,
              ),
              link(
                Icons.document_scanner_outlined,
                'Leggi etichetta',
                () => _openCarbs(QuickCarbsAction.label),
              ),
              link(
                Icons.star_outline,
                'Pasti preferiti',
                () => _openCarbs(QuickCarbsAction.favorites),
              ),
              const Divider(),
              link(
                Icons.link_rounded,
                'Connessioni',
                () => setState(() => _page = 2),
                selected: _page == 2,
              ),
              link(
                Icons.tune_rounded,
                'Preferenze',
                () => setState(() => _page = 1),
                selected: _page == 1,
              ),
              if (widget.clinical != null)
                link(
                  Icons.share_outlined,
                  'Condivisione clinica',
                  _openClinicalSharing,
                ),
              const Divider(height: 20),
              link(Icons.logout_rounded, 'Esci', _logout),
            ],
          );
        },
      ),
    ),
  );

  void _openClinicalSharing() {
    final clinical = widget.clinical;
    if (clinical == null || !mounted) return;
    _navigatorKey.currentState?.push(
      MaterialPageRoute<void>(
        builder: (context) => Scaffold(
          appBar: AppBar(title: const Text('Condivisione clinica')),
          body: SafeArea(
            child: _pageContent([
              ClinicalCloudPanel(
                sync: clinical,
                history:
                    widget.aidex?.history ??
                    widget.dexcomBle?.history ??
                    const [],
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Future<MealContext> _loadMealContext(String food) async {
    if (!_careStore.ready) throw StateError('Diario non disponibile');
    final selected = _workspaceService;
    final dexcom = widget.dexcom;
    final bleLocal = widget.dexcomBle;
    final useDexcom =
        selected == ClinicalService.clarity &&
        dexcom?.connected == true &&
        !dexcom!.sandbox;
    final useBle =
        (selected == null || selected == ClinicalService.pancares) &&
        bleLocal != null &&
        bleLocal.hasSession;
    final local = widget.source;
    final useLocal =
        (selected == null || selected == ClinicalService.pancares) &&
        !local.isSimulated &&
        !useBle;
    final source = useDexcom
        ? 'Dexcom, dalle letture disponibili'
        : useBle
        ? 'Sensore G7 diretto, dalle letture disponibili'
        : useLocal
        ? 'Sensore Bluetooth, dalle letture disponibili'
        : null;
    return analyzeMealContext(
      now: DateTime.now(),
      food: food,
      events: _careStore.events,
      profiles: _careStore.profiles,
      source: source,
      read: (start, end) async {
        if (useDexcom) {
          try {
            final (readings, simulated) = await dexcom.reportHistory();
            return simulated ? const [] : readings;
          } catch (_) {
            if (dexcom.sandbox || !dexcom.connected || dexcom.history.isEmpty) {
              rethrow;
            }
            return dexcom.history;
          }
        }
        if (useBle) {
          return bleLocal!.history.toList();
        }
        try {
          final archived = await _careHistory.readWindow(start, end);
          return [...archived, ...local.history];
        } catch (_) {
          if (local.history.isEmpty) rethrow;
          return local.history;
        }
      },
    );
  }

  Future<CareReport> _loadCareReport() async {
    final end = DateTime.now();
    final selected = _workspaceService;
    final connection = widget.dexcom;
    final bleLocal = widget.dexcomBle;
    var readings = <GlucoseReading>[];
    var source = 'Nessuna fonte CGM disponibile';
    var simulated = false;
    String? notice;
    if (selected == ClinicalService.clarity && connection?.connected == true) {
      final dexcom = connection!;
      source = dexcom.name;
      simulated = dexcom.sandbox;
      try {
        (readings, simulated) = await dexcom.reportHistory();
      } catch (_) {
        readings = dexcom.history;
        notice = 'Storico esteso Dexcom non disponibile. Il report usa le letture già caricate.';
      }
    } else if (selected == null || selected == ClinicalService.pancares) {
      final local = widget.source;
      if (bleLocal != null && bleLocal.hasSession) {
        source = 'Sensore G7 diretto · letture in tempo reale';
        readings = bleLocal.history.toList();
      } else if (local.isSimulated) {
        simulated = true;
        source = local.name;
        readings = local.history;
      } else {
        source = 'Sensore Bluetooth · archivio locale';
        try {
          readings = await _careHistory.readWindow(
            careReportReadingStart(end),
            end,
          );
          notice = _careHistory.error;
        } catch (_) {
          notice = 'Archivio locale temporaneamente non disponibile. Mostro le letture recenti.';
        }
        final merged = {
          for (final reading in [...readings, ...local.history])
            reading.timestamp.millisecondsSinceEpoch: reading,
        };
        readings = merged.values.toList(growable: false);
      }
    }
    return analyzeCareReport(
      end: end,
      readings: readings,
      events: _careStore.events,
      profiles: _careStore.profiles,
      source: source,
      simulated: simulated,
      low: _low,
      high: _high,
      notice: notice,
    );
  }

  @override
  Widget build(BuildContext context) {
    final base = ColorScheme.fromSeed(
      seedColor: _appAccent,
      brightness: _light ? Brightness.light : Brightness.dark,
    );
    final scheme = base.copyWith(
      primary: !_light && _appAccent == _defaultAccent
          ? _defaultAccent
          : base.primary,
      surface: _light ? const Color(0xfff4f3ef) : const Color(0xff111316),
      surfaceContainerLowest: _light ? Colors.white : const Color(0xff0d0f12),
      surfaceContainerLow: _light
          ? const Color(0xfffdfcf9)
          : const Color(0xff181b20),
      surfaceContainer: _light
          ? const Color(0xffeeede8)
          : const Color(0xff1d2126),
      surfaceContainerHigh: _light
          ? const Color(0xffe9e7e1)
          : const Color(0xff252a30),
      surfaceContainerHighest: _light
          ? const Color(0xffe0ded7)
          : const Color(0xff30353b),
      onSurface: _light ? const Color(0xff202521) : const Color(0xffeef0f2),
      onSurfaceVariant: _light
          ? const Color(0xff555b56)
          : const Color(0xffafb7bf),
      outline: _light ? const Color(0xff7c8179) : const Color(0xff79838e),
      outlineVariant: _light
          ? const Color(0xffd7d8d0)
          : const Color(0xff383f47),
    );
    final theme = ThemeData(colorScheme: scheme, useMaterial3: true);
    final controlShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(8),
    );
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'GlucoFree',
      navigatorKey: _navigatorKey,
      locale: const Locale('it'),
      supportedLocales: const [Locale('it')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: theme.copyWith(
        textTheme: theme.textTheme.copyWith(
          headlineMedium: theme.textTheme.headlineMedium?.copyWith(
            fontSize: 32,
            height: 1.15,
            letterSpacing: -.7,
            fontWeight: FontWeight.w600,
            color: scheme.onSurface,
          ),
          titleLarge: theme.textTheme.titleLarge?.copyWith(
            fontSize: 20,
            height: 1.2,
            letterSpacing: -.2,
            fontWeight: FontWeight.w600,
            color: scheme.onSurface,
          ),
          bodyMedium: theme.textTheme.bodyMedium?.copyWith(height: 1.42),
        ),
        chipTheme: theme.chipTheme.copyWith(
          backgroundColor: scheme.surfaceContainerLow,
          selectedColor: scheme.primaryContainer,
          side: BorderSide(color: scheme.outlineVariant),
          shape: controlShape,
          showCheckmark: false,
          labelStyle: TextStyle(
            color: scheme.onSurface,
            fontWeight: FontWeight.w600,
          ),
          secondaryLabelStyle: TextStyle(
            color: scheme.onPrimaryContainer,
            fontWeight: FontWeight.w600,
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            shape: controlShape,
            minimumSize: const Size(48, 48),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            shape: controlShape,
            minimumSize: const Size(48, 48),
            side: BorderSide(color: scheme.outline),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
            shape: controlShape,
            minimumSize: const Size(48, 48),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          ),
        ),
        inputDecorationTheme: theme.inputDecorationTheme.copyWith(
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 13,
          ),
        ),
        dialogTheme: theme.dialogTheme.copyWith(
          backgroundColor: scheme.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: scheme.outlineVariant),
          ),
        ),
        snackBarTheme: const SnackBarThemeData(
          behavior: SnackBarBehavior.floating,
        ),
      ),
      home: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 960;
          final rail = wide && _entered;
          final body = ListenableBuilder(
            listenable: Listenable.merge([
              if (widget.aidex != null) widget.aidex!,
              if (widget.dexcomBle != null) widget.dexcomBle!,
              if (widget.dexcom != null) widget.dexcom!,
              if (widget.clinical != null) widget.clinical!,
            ]),
            builder: (context, _) => Builder(builder: _pageBody),
          );
          return Scaffold(
            drawer: _entered ? _appDrawer() : null,
            appBar: !_entered
                ? null
                : AppBar(
                    titleSpacing: 0,
                    toolbarHeight: 64,
                    scrolledUnderElevation: 0,
                    backgroundColor: scheme.surface,
                    bottom: PreferredSize(
                      preferredSize: const Size.fromHeight(1),
                      child: Divider(height: 1, color: scheme.outlineVariant),
                    ),
                    title: Padding(
                      padding: EdgeInsets.symmetric(horizontal: wide ? 28 : 18),
                      child: Row(
                        children: [
                          CustomPaint(
                            size: const Size(29, 22),
                            painter: _TraceMark(scheme.primary, scheme.surface),
                          ),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Text(
                              'GlucoFree',
                              style: TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w600,
                                letterSpacing: -.35,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (widget.source.isSimulated)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                border: Border.all(
                                  color: scheme.outlineVariant,
                                ),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                'Demo',
                                style: TextStyle(
                                  color: scheme.onSurfaceVariant,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          const SizedBox(width: 12),
                          Text(
                            _appVersion,
                            style: TextStyle(
                              color: scheme.onSurfaceVariant,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
            body: rail
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      NavigationRail(
                        backgroundColor: scheme.surfaceContainerLow,
                        leading: const SizedBox(height: 16),
                        extended: true,
                        minExtendedWidth: 192,
                        indicatorColor: scheme.primaryContainer,
                        indicatorShape: controlShape,
                        selectedIndex: _page,
                        onDestinationSelected: (index) => index == 3
                            ? _openCare(0)
                            : setState(() => _page = index),
                        destinations: [
                          for (final (icon, label) in _destinations)
                            NavigationRailDestination(
                              icon: Icon(icon),
                              label: Text(label),
                            ),
                        ],
                      ),
                      VerticalDivider(
                        width: 1,
                        thickness: 1,
                        color: scheme.outlineVariant,
                      ),
                      Expanded(child: body),
                    ],
                  )
                : body,
            bottomNavigationBar: !_entered || rail
                ? null
                : DecoratedBox(
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerLow,
                      border: Border(
                        top: BorderSide(color: scheme.outlineVariant),
                      ),
                    ),
                    child: NavigationBar(
                      height: 66,
                      elevation: 0,
                      backgroundColor: Colors.transparent,
                      indicatorColor: scheme.primaryContainer,
                      selectedIndex: _page,
                      onDestinationSelected: (index) => index == 3
                          ? _openCare(0)
                          : setState(() => _page = index),
                      indicatorShape: controlShape,
                      destinations: [
                        for (final (icon, label) in _destinations)
                          NavigationDestination(icon: Icon(icon), label: label),
                      ],
                    ),
                  ),
          );
        },
      ),
    );
  }

  Widget _pageBody(BuildContext context) {
    if (!_entered) {
      if (widget.dexcom?.restoringAccount == true) {
        return const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text('Ripristino accesso Dexcom…'),
            ],
          ),
        );
      }
      return _accountStart(context);
    }
    return switch (_page) {
      0 => _overview(context),
      1 => _settings(context),
      2 => _connectionSettings(context),
      4 => QuickCarbsPage(
        backend: widget.dexcom?.origin,
        saveMeal: _careStore.putEvent,
        loadMealContext: _loadMealContext,
        unit: _unit,
        store: _careStore,
        action: _quickCarbsAction,
        onActionConsumed: () => _quickCarbsAction = null,
      ),
      _ => CarePage(
        key: ValueKey(_carePageVersion),
        store: _careStore,
        onVisitEvent: (event) => _openVisit(_visitDiaryEpisode(event)),
        backend: widget.dexcom?.origin,
        initialTab: _careTab,
        addMeal: _careAddMeal,
      ),
    };
  }

  Widget _connectionSettings(BuildContext context) {
    final service = _workspaceService;
    final direct = widget.aidex ?? widget.dexcomBle;
    if (direct != null &&
        (service == null || service == ClinicalService.pancares)) {
      return _directSensorSettings(context, direct);
    }
    return _pageContent([
      if (service == null || service != ClinicalService.pancares)
        ConnectionsPage(
          model: _sensor,
          service: service,
          onModel: (value) {
            setState(() => _sensor = value);
            _preferences.setString('sensorModel', value.name);
          },
          dexcom: widget.dexcom,
          dexcomBle: widget.dexcomBle,
        )
      else
        const FollowerServicesPanel(service: ClinicalService.pancares),
      if (service != null) ...[
        const SizedBox(height: 16),
        _accountPanel(context),
      ],
    ]);
  }

  Widget _directSensorSettings(
    BuildContext context,
    DirectSensorConnection connection,
  ) {
    final theme = Theme.of(context);
    final isG7 = connection is DexcomG7Connection;
    return _pageContent([
      Text('Connessioni', style: theme.textTheme.headlineMedium),
      const SizedBox(height: 20),
      _panel(context, [
        Text(
          isG7 ? 'Dexcom G7 · Bluetooth diretto' : 'AiDEX / LinX',
          style: theme.textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        if (connection.supported) ...[
          if (isG7) ...[
            const Text(
              'Inserisci il codice di abbinamento a 4 cifre dell’applicatore G7.',
            ),
            const SizedBox(height: 12),
            if (connection.hasSession) ...[
              Chip(
                label: Text(connection.status),
                avatar: const Icon(
                  Icons.check_circle_rounded,
                  size: 16,
                  color: Color(0xff78e5bf),
                ),
                backgroundColor: const Color(0xff78e5bf)
                    .withValues(alpha: 0.15),
                side: BorderSide(
                  color: const Color(0xff78e5bf).withValues(alpha: 0.4),
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                icon: const Icon(Icons.bluetooth_disabled_rounded, size: 18),
                onPressed: connection.busy ? null : connection.disconnect,
                label: const Text('Disconnetti sensore'),
              ),
            ] else ...[
              OutlinedButton.icon(
                icon: const Icon(Icons.bluetooth_rounded, size: 18),
                onPressed: connection.busy ? null : () {},
                label: const Text('Abbina sensore G7 via BLE'),
              ),
              const SizedBox(height: 8),
              Text(
                'Usa la schermata Connessioni per avviare l’abbinamento.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ] else ...[
            const Text(
              'Inserisci il seriale di un sensore con una sessione già avviata.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _serial,
              enabled: !connection.busy,
              textCapitalization: TextCapitalization.characters,
              autocorrect: false,
              enableSuggestions: false,
              onChanged: (_) => connection.clearSearch(),
              decoration: const InputDecoration(labelText: 'Numero di serie'),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  onPressed: connection.busy
                      ? null
                      : () {
                          FocusScope.of(context).unfocus();
                          connection.search(_serial.text);
                        },
                  child: const Text('Cerca sensore'),
                ),
                if (connection.canConnect)
                  FilledButton(
                    onPressed: connection.connect,
                    child: const Text('Abbina sensore'),
                  ),
                if (connection.hasSession)
                  OutlinedButton(
                    onPressed: connection.disconnect,
                    child: const Text('Disconnetti'),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 12),
        ],
        Semantics(
          liveRegion: true,
          child: _statusTag(
            context,
            Icons.bluetooth_rounded,
            connection.status,
          ),
        ),
      ]),
      const SizedBox(height: 16),
      _accountPanel(context),
      const SizedBox(height: 16),
      _panel(context, [FollowerServicesPanel(service: _workspaceService)]),
      if (widget.clinical case final sync?) ...[
        const SizedBox(height: 16),
        _panel(context, [
          ClinicalCloudPanel(sync: sync, history: connection.history),
        ]),
      ],
    ]);
  }

  Widget _aidexSettings(
    BuildContext context,
    DirectSensorConnection connection,
  ) {
    final theme = Theme.of(context);
    return _pageContent([
      Text('Connessioni', style: theme.textTheme.headlineMedium),
      const SizedBox(height: 20),
      _panel(context, [
        Text('AiDEX / LinX', style: theme.textTheme.titleLarge),
        const SizedBox(height: 8),
        if (connection.supported) ...[
          const Text(
            'Inserisci il seriale di un sensore con una sessione già avviata.',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _serial,
            enabled: !connection.busy,
            textCapitalization: TextCapitalization.characters,
            autocorrect: false,
            enableSuggestions: false,
            onChanged: (_) => connection.clearSearch(),
            decoration: const InputDecoration(labelText: 'Numero di serie'),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(
                onPressed: connection.busy
                    ? null
                    : () {
                        FocusScope.of(context).unfocus();
                        connection.search(_serial.text);
                      },
                child: const Text('Cerca sensore'),
              ),
              if (connection.canConnect)
                FilledButton(
                  onPressed: connection.connect,
                  child: const Text('Abbina sensore'),
                ),
              if (connection.hasSession)
                OutlinedButton(
                  onPressed: connection.disconnect,
                  child: const Text('Disconnetti'),
                ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        Semantics(
          liveRegion: true,
          child: _statusTag(
            context,
            Icons.bluetooth_rounded,
            connection.status,
          ),
        ),
      ]),
      const SizedBox(height: 16),
      _accountPanel(context),
      const SizedBox(height: 16),
      _panel(context, [FollowerServicesPanel(service: _workspaceService)]),
      if (widget.clinical case final sync?) ...[
        const SizedBox(height: 16),
        _panel(context, [
          ClinicalCloudPanel(sync: sync, history: connection.history),
        ]),
      ],
    ]);
  }

  Widget _accountStart(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final service = _clinicalService;
    final dexcom = service == ClinicalService.clarity ? widget.dexcom : null;
    return SafeArea(
      child: LayoutBuilder(
        builder: (context, viewport) => SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: (viewport.maxHeight - 48).clamp(0.0, double.infinity),
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: _panel(context, [
                  Row(
                    children: [
                      CustomPaint(
                        size: const Size(29, 22),
                        painter: _TraceMark(
                          colors.primary,
                          colors.surfaceContainerLow,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text('GlucoFree', style: theme.textTheme.titleMedium),
                    ],
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'Accedi al tuo account',
                    style: theme.textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Scegli il servizio del tuo sensore. Inserirai le credenziali sul sito del produttore.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text('Servizio', style: theme.textTheme.titleSmall),
                  const SizedBox(height: 8),
                  LayoutBuilder(
                    builder: (context, layout) {
                      final width = layout.maxWidth;
                      final columns =
                          width >= 250 &&
                          MediaQuery.textScalerOf(context).scale(14) <= 18;
                      return Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final entry in _portalColors.entries)
                            SizedBox(
                              width: columns ? (width - 8) / 2 : width,
                              child: _loginProvider(
                                context,
                                entry.key,
                                entry.value,
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 20),
                  if (dexcom != null)
                    ..._dexcomAccount(dexcom, fullWidth: true)
                  else
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: service == null
                            ? null
                            : () => _openWorkspacePortal(context, service),
                        child: Text(
                          service == null
                              ? 'Accedi'
                              : 'Accedi a ${service.label}',
                        ),
                      ),
                    ),
                  const SizedBox(height: 16),
                  const Divider(height: 1),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: TextButton(
                      onPressed: () => setState(() {
                        _enteredLocally = true;
                        _showAccountAfterLogout = false;
                      }),
                      child: const Text('Continua senza account'),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _loginProvider(
    BuildContext context,
    ClinicalService service,
    Color accent,
  ) {
    final colors = Theme.of(context).colorScheme;
    final selected = _clinicalService == service;
    return Semantics(
      selected: selected,
      child: OutlinedButton(
        onPressed: () => _selectClinicalService(service),
        style: OutlinedButton.styleFrom(
          backgroundColor: Color.alphaBlend(
            accent.withValues(alpha: selected ? .24 : .08),
            colors.surfaceContainerLow,
          ),
          foregroundColor: colors.onSurface,
          side: BorderSide(color: selected ? accent : colors.outlineVariant),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          minimumSize: const Size(0, 56),
          alignment: Alignment.centerLeft,
        ),
        child: Row(
          children: [
            Icon(
              selected ? Icons.check_rounded : Icons.circle,
              size: selected ? 16 : 8,
              color: selected ? colors.onSurface : accent,
            ),
            SizedBox(width: selected ? 4 : 12),
            Expanded(child: Text(service.label)),
          ],
        ),
      ),
    );
  }

  void _selectClinicalService(ClinicalService service) {
    setState(() => _clinicalService = service);
    _preferences.setString('clinicalService', service.name);
  }

  Future<void> _openWorkspacePortal(
    BuildContext context,
    ClinicalService service,
  ) async {
    if (!await openServicePortal(context, service.portal) || !mounted) return;
    setState(() {
      _activeService = service;
      _page = 0;
      _showAccountAfterLogout = false;
    });
    await _preferences.setString('activeClinicalService', service.name);
  }

  Future<void> _changeService() async {
    final dexcom = widget.dexcom;
    if (dexcom?.connected == true) {
      await dexcom!.disconnect();
      if (!mounted || dexcom.connected) return;
    }
    if (!mounted) return;
    setState(() {
      _enteredLocally = false;
      _activeService = null;
      _page = 0;
    });
    await _preferences.remove('activeClinicalService');
  }

  Future<void> _logout() async {
    final dexcom = widget.dexcom;
    if (dexcom?.busy == true) return;
    if (dexcom != null) await dexcom.signOut();
    if (!mounted) return;
    setState(() {
      _enteredLocally = false;
      _showAccountAfterLogout = true;
      _activeService = null;
      _page = 0;
    });
    await _preferences.remove('activeClinicalService');
    if (MonitorNotifications.available) {
      unawaited(_sendMonitoring(MonitorNotifications.stopCloudStatus()));
    }
  }

  Widget _accountPanel(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final workspace = _workspaceService;
    final selected = workspace ?? _clinicalService;
    return _panel(context, [
      Text('Portale del diabetologo', style: theme.textTheme.titleLarge),
      const SizedBox(height: 6),
      if (workspace != null)
        Text(workspace.label)
      else ...[
        Text(
          'Scegli il servizio che usa il tuo centro diabetologico.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final entry in _portalColors.entries)
              ChoiceChip(
                label: Text(entry.key.label),
                avatar: entry.key == _clinicalService
                    ? Icon(
                        Icons.check_rounded,
                        size: 14,
                        color: colors.onSurface,
                      )
                    : Icon(Icons.circle, size: 8, color: entry.value),
                selected: entry.key == _clinicalService,
                showCheckmark: false,
                backgroundColor: Color.alphaBlend(
                  entry.value.withValues(alpha: .12),
                  colors.surfaceContainerLow,
                ),
                selectedColor: Color.alphaBlend(
                  entry.value.withValues(alpha: .25),
                  colors.surfaceContainerLow,
                ),
                side: BorderSide(
                  color: Color.alphaBlend(
                    entry.value.withValues(
                      alpha: entry.key == _clinicalService ? 1 : .52,
                    ),
                    colors.surfaceContainerLow,
                  ),
                ),
                onSelected: (selected) {
                  if (!selected) return;
                  _selectClinicalService(entry.key);
                },
              ),
          ],
        ),
      ],
      if (selected case final service?) ...[
        const SizedBox(height: 14),
        Divider(height: 1, color: colors.outlineVariant),
        const SizedBox(height: 14),
        if ((service, widget.dexcom)
            case (ClinicalService.clarity, final dexcom?)
            when workspace == null)
          ..._dexcomAccount(dexcom),
        const Text('Il caricamento da GlucoFree è ancora da abilitare.'),
        if (service != ClinicalService.clarity || widget.dexcom == null)
          const Text('Accesso gestito nel browser.'),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            icon: const Icon(Icons.open_in_new_rounded),
            onPressed: () => workspace == null
                ? _openWorkspacePortal(context, service)
                : openServicePortal(context, service.portal),
            label: Text('Accedi a ${service.label}'),
          ),
        ),
      ],
      if (workspace != null)
        TextButton(
          onPressed: widget.dexcom?.busy == true ? null : _changeService,
          child: const Text('Cambia servizio'),
        ),
    ]);
  }

  List<Widget> _dexcomAccount(
    DexcomConnection connection, {
    bool fullWidth = false,
  }) => [
    if (connection.connected)
      Text(
        connection.sandbox
            ? 'Account Dexcom collegato · Sandbox'
            : 'Account Dexcom collegato · sola lettura',
      ),
    if (connection.message case final message?)
      Semantics(liveRegion: true, child: Text(message)),
    const SizedBox(height: 8),
    Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (connection.connected)
          TextButton(
            onPressed: connection.busy ? null : connection.disconnect,
            child: const Text('Scollega account'),
          )
        else if (connection.awaitingBrowser) ...[
          FilledButton(
            onPressed: connection.busy
                ? null
                : () async {
                    await connection.finish();
                    if (mounted && connection.connected) {
                      setState(() {
                        _enteredLocally = false;
                        _showAccountAfterLogout = false;
                        _activeService = null;
                        _page = 0;
                      });
                      await _preferences.remove('activeClinicalService');
                    }
                  },
            child: const Text('Ho completato l’accesso'),
          ),
          TextButton(
            onPressed: connection.busy ? null : connection.cancelAttempt,
            child: const Text('Annulla'),
          ),
        ] else
          SizedBox(
            width: fullWidth ? double.infinity : null,
            child: FilledButton(
              onPressed: connection.busy ? null : connection.connect,
              child: Text(
                fullWidth ? 'Accedi con Dexcom' : 'Collega account Dexcom',
              ),
            ),
          ),
      ],
    ),
    const SizedBox(height: 12),
  ];

  Widget _overview(BuildContext context) {
    final connection = widget.dexcom;
    final service = _workspaceService;
    final showCloud =
        service == ClinicalService.clarity && connection?.connected == true;
    final localSensor = service == null || service == ClinicalService.pancares;
    final aidex = localSensor ? widget.aidex : null;
    final dexcomBleLocal = localSensor ? widget.dexcomBle : null;
    final dexcom = service == ClinicalService.clarity ? connection : null;
    final bleSource = aidex ?? dexcomBleLocal;
    final source = showCloud
        ? connection!
        : localSensor
        ? (bleSource ?? widget.source)
        : const UnavailableGlucoseSource();
    final readings = source.history;
    final latest = readings.lastOrNull;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    if (latest == null) {
      final waiting =
          (aidex?.hasSession == true) ||
          (dexcomBleLocal?.hasSession == true) ||
          dexcom?.busy == true;
      return _pageContent([
        Text('Andamento del glucosio', style: theme.textTheme.headlineMedium),
        const SizedBox(height: 12),
        _panel(context, [
          Icon(
            waiting ? Icons.sensors_rounded : Icons.sensors_off_rounded,
            size: 30,
            color: colors.onSurfaceVariant,
          ),
          const SizedBox(height: 14),
          Text(
            waiting
                ? 'In attesa delle letture…'
                : 'Nessuna lettura disponibile',
            style: theme.textTheme.titleLarge,
          ),
          if (aidex != null || dexcom?.message != null) ...[
            const SizedBox(height: 6),
            Text(
              aidex?.status ?? dexcomBleLocal?.status ?? dexcom!.message!,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
          if (showCloud) ...[
            Text(
              connection!.sandbox
                  ? 'Ambiente di prova Dexcom · Dati simulati'
                  : 'Storico cloud Dexcom · Letture in differita',
            ),
            OutlinedButton(
              onPressed: connection.busy ? null : connection.synchronize,
              child: const Text('Aggiorna letture'),
            ),
            _dexcomSyncStatus(connection),
          ] else if ((aidex?.hasSession != true &&
                  dexcomBleLocal?.hasSession != true) &&
              dexcom?.connected != true) ...[
            if (service != null && !localSensor)
              Text('${service.label} · Accesso gestito nel browser.'),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => setState(() => _page = 2),
              icon: const Icon(Icons.arrow_forward_rounded, size: 18),
              iconAlignment: IconAlignment.end,
              label: const Text('Configura connessione'),
            ),
          ],
        ]),
        const SizedBox(height: 16),
        _careActions(),
      ], compact: true);
    }
    final previous = readings.length > 1 ? readings[readings.length - 2] : null;
    final delta = previous == null ? null : latest.mgDl - previous.mgDl;
    final (trend, trendIcon) = source.isSimulated
        ? switch (delta) {
            null => ('Tendenza non disponibile', Icons.remove_rounded),
            >= 3 => ('In salita', Icons.trending_up_rounded),
            <= -3 => ('In discesa', Icons.trending_down_rounded),
            _ => ('Stabile', Icons.trending_flat_rounded),
          }
        : switch (latest.trend) {
            'doubleUp' ||
            'singleUp' ||
            'fortyFiveUp' => ('In salita', Icons.trending_up_rounded),
            'doubleDown' ||
            'singleDown' ||
            'fortyFiveDown' => ('In discesa', Icons.trending_down_rounded),
            'flat' => ('Stabile', Icons.trending_flat_rounded),
            _ => ('Tendenza non disponibile', Icons.remove_rounded),
          };
    final since = latest.timestamp.subtract(Duration(hours: _hours));
    final filtered = readings
        .where((reading) => !reading.timestamp.isBefore(since))
        .toList();

    final stale =
        (aidex != null && !aidex.hasCurrentReading) ||
        (dexcomBleLocal != null && !dexcomBleLocal.hasCurrentReading);
    final reading = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Valore glucosio gigante in cima
        Text(
          stale ? 'Ultima lettura disponibile' : 'Ultima lettura',
          style: theme.textTheme.titleSmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 6),
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              aidex == null ? latest.display(_unit) : _unit.format(latest.mgDl),
              style: TextStyle(
                fontSize: 64,
                height: 1,
                letterSpacing: -1.6,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
                color: _glucoseColor(latest.mgDl, _low, _high, stale, colors),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              _unit.label,
              style: theme.textTheme.titleMedium?.copyWith(
                color: colors.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        // Trend e stato su una riga
        Row(
          children: [
            _statusTag(context, trendIcon, trend),
            const SizedBox(width: 10),
            Container(height: 20, width: 1, color: colors.outlineVariant),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                source.isSimulated || dexcom?.sandbox == true
                    ? 'Dati simulati'
                    : showCloud
                    ? 'Letture in differita'
                    : 'Sensore Bluetooth',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          source.isSimulated
              ? 'Lettura delle ${_time(latest.timestamp)}'
              : _readingTime(context, latest.timestamp, historical: showCloud),
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: 14),
        // Chip di stato sensore
        if (aidex != null || widget.dexcomBle != null) ...[
          _sensorStatusChip(context, aidex, widget.dexcomBle, colors),
          const SizedBox(height: 10),
        ],
      ],
    );
    final meals = _careStore.events
        .where(
          (event) =>
              event.kind == 'meal' &&
              !event.at.isBefore(since) &&
              !event.at.isAfter(latest.timestamp),
        )
        .toList();
    final history = _panel(context, [
      Text('Andamento del glucosio', style: theme.textTheme.titleMedium),
      const SizedBox(height: 8),
      reading,
      const SizedBox(height: 12),
      TrendChart(
        readings: filtered,
        mealTimes: meals.map((meal) => meal.at).toList(growable: false),
        start: since,
        duration: Duration(hours: _hours),
        low: _low,
        high: _high,
        unit: _unit,
        showTarget: _target,
        accent: _chartAccent == null ? null : Color(_chartAccent!),
      ),
      const SizedBox(height: 8),
      Semantics(
        container: true,
        label: 'Intervallo del grafico',
        child: _choices<int>(_windows, _hours, (hours) => '$hours h', (hours) {
          setState(() => _hours = hours);
          _preferences.setInt('hours', hours);
        }, singleLine: true),
      ),
      if (_careStore.ready && !source.isSimulated && dexcom?.sandbox != true)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => _openVisit(
              Future.value(
                CareVisitEpisode(
                  id: 'chart-${latest.timestamp.millisecondsSinceEpoch}-$_hours',
                  title: 'Intervallo del grafico',
                  start: since,
                  end: latest.timestamp,
                  source: source.name,
                  readings: filtered,
                ),
              ),
            ),
            icon: const Icon(Icons.bookmark_add_outlined),
            label: const Text('Porta alla visita'),
          ),
        ),
      if (meals.isNotEmpty) ...[
        const SizedBox(height: 10),
        Text('Pasti nel grafico', style: theme.textTheme.labelLarge),
        Wrap(
          spacing: 12,
          children: [
            for (final meal in meals)
              TextButton(
                onPressed: () => _openCare(0),
                child: Text('${_time(meal.at)} · ${meal.label}'),
              ),
          ],
        ),
      ],
      if (_target) ...[
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Icon(
              Icons.horizontal_rule_rounded,
              size: 17,
              color: _chartAccent == null
                  ? colors.primary
                  : Color(_chartAccent!),
            ),
            Text(
              'Fascia impostata · ${_unit.format(_low)}–${_unit.format(_high)} ${_unit.label}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ],
    ], padding: 16);
    return _pageContent([
      history,
      const SizedBox(height: 16),
      _careActions(),
      const SizedBox(height: 16),
      if (!showCloud) ...[
        Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              source.name,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            if (source.isSimulated)
              _statusTag(
                context,
                _alertsEnabled
                    ? Icons.notifications_none_rounded
                    : Icons.notifications_off_outlined,
                _alertsEnabled
                    ? 'Avvisi demo attivi'
                    : 'Solo avviso urgente demo',
              ),
          ],
        ),
        const SizedBox(height: 8),
      ],
      if (aidex != null) ...[
        Text(aidex.status),
        if (!aidex.hasCurrentReading)
          const Text(
            'Il valore mostrato è storico. Attendi una nuova lettura.',
          ),
        const SizedBox(height: 8),
      ] else if (dexcomBleLocal != null) ...[
        Text(dexcomBleLocal.status),
        if (!dexcomBleLocal.hasCurrentReading)
          const Text(
            'Il valore mostrato è storico. Attendi una nuova lettura.',
          ),
        const SizedBox(height: 8),
      ] else if (!source.isSimulated) ...[
        Text(
          dexcom?.sandbox == true
              ? 'Ambiente di prova Dexcom · Dati simulati'
              : 'Storico cloud · ${latest.model == null ? "Dexcom" : "Dexcom ${latest.model}"} · Letture non in tempo reale.',
        ),
        if (dexcom?.message case final message?) Text(message),
        if (dexcom != null) _dexcomSyncStatus(dexcom),
        if (_cloudNotificationBlocked && _statusNotification)
          TextButton(
            onPressed: _enableAndroidNotifications,
            child: const Text('Abilita la notifica dello storico Dexcom'),
          ),
        OutlinedButton(
          onPressed: dexcom?.busy == true ? null : dexcom?.synchronize,
          child: const Text('Aggiorna letture'),
        ),
        const SizedBox(height: 8),
      ],
    ], compact: true);
  }

  Widget _careActions() => Wrap(
    spacing: 8,
    runSpacing: 4,
    children: [
      FilledButton.tonalIcon(
        onPressed: () => setState(() => _page = 4),
        icon: const Icon(Icons.photo_camera_outlined),
        label: const Text('Carboidrati da foto'),
      ),
      OutlinedButton.icon(
        onPressed: () => _openCare(0, addMeal: true),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Aggiungi pasto'),
      ),
      OutlinedButton.icon(
        onPressed: _openReport,
        icon: const Icon(Icons.bar_chart_rounded),
        label: const Text('Report 90 giorni'),
      ),
    ],
  );

  Widget _dexcomSyncStatus(DexcomConnection connection) {
    final check = connection.lastReadingsCheck;
    if (connection.busy) return const Text('Controllo letture in corso…');
    if (check == null) return const SizedBox.shrink();
    final time = _time(check);
    final label = DateUtils.isSameDay(check, DateTime.now())
        ? time
        : '${MaterialLocalizations.of(context).formatCompactDate(check)} · $time';
    return Text('Ultimo controllo Dexcom · $label');
  }

  Color _glucoseColor(
    int mgDl,
    int low,
    int high,
    bool stale,
    ColorScheme colors,
  ) {
    if (stale) return colors.onSurface;
    if (mgDl <= _urgentLowMgDl) return const Color(0xffff6b6b); // rosso urgente
    if (mgDl < low) return const Color(0xffffd166); // ambra basso
    if (mgDl > high) return const Color(0xffffd166); // ambra alto
    return colors.primary; // verde acqua nella norma
  }

  static const int _urgentLowMgDl = 50;

  Widget _sensorStatusChip(
    BuildContext context,
    DirectSensorConnection? aidex,
    DexcomG7Connection? dexcomBle,
    ColorScheme colors,
  ) {
    final connected =
        (aidex?.hasSession == true) || (dexcomBle?.hasSession == true);
    final status = aidex?.status ?? dexcomBle?.status ?? 'Nessun sensore';
    final color = connected ? const Color(0xff78e5bf) : colors.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: connected
            ? const Color(0xff78e5bf).withValues(alpha: 0.15)
            : colors.surfaceContainerLowest,
        border: Border.all(
          color: connected
              ? const Color(0xff78e5bf).withValues(alpha: 0.4)
              : colors.outlineVariant,
        ),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              boxShadow: connected
                  ? [
                      BoxShadow(
                        color: color.withValues(alpha: 0.5),
                        blurRadius: 8,
                        spreadRadius: 1,
                      ),
                    ]
                  : null,
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              status,
              style: themeTextStyle(context).copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: connected ? color : colors.onSurfaceVariant,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  TextStyle themeTextStyle(BuildContext context) {
    return Theme.of(context).textTheme.bodyMedium ?? const TextStyle();
  }

  Widget _settings(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final service = _workspaceService;
    final appearance = _panel(context, [
      Text('Aspetto e letture', style: theme.textTheme.titleLarge),
      const SizedBox(height: 16),
      Text('Tema', style: theme.textTheme.titleSmall),
      _choices([false, true], _light, (light) => light ? 'Chiaro' : 'Scuro', (
        light,
      ) {
        setState(() => _light = light);
        _preferences.setBool('light', light);
      }),
      const SizedBox(height: 16),
      Text('Colore dell’app', style: theme.textTheme.titleSmall),
      Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          ChoiceChip(
            label: const Text('Verde acqua predefinito'),
            avatar: const Icon(Icons.circle, size: 12, color: _defaultAccent),
            selected: _appAccent == _defaultAccent,
            onSelected: (selected) {
              if (!selected) return;
              setState(() => _appAccent = _defaultAccent);
              _preferences.setInt('customAccent', _defaultAccent.toARGB32());
            },
          ),
          OutlinedButton(
            onPressed: () => _editColor(context, chart: false),
            child: const Text('Personalizza colore dell’app'),
          ),
        ],
      ),
      const SizedBox(height: 12),
      Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          OutlinedButton(
            onPressed: () => _editColor(context, chart: true),
            child: const Text('Colore del grafico'),
          ),
          if (_chartAccent != null)
            TextButton(
              onPressed: () {
                setState(() => _chartAccent = null);
                _preferences.remove('chartAccent');
              },
              child: const Text('Ripristina grafico'),
            ),
        ],
      ),
      const SizedBox(height: 12),
      Text('Sfondo dei widget', style: theme.textTheme.titleSmall),
      Wrap(
        spacing: 8,
        children: [
          for (final (label, color) in <(String, int)>[
            ('Scuro', 0xff171b1b),
            ('Nero', 0xff000000),
            ('Chiaro', 0xfff1f3f2),
          ])
            ChoiceChip(
              label: Text(label),
              avatar: Icon(Icons.circle, size: 12, color: Color(color)),
              selected: _widgetBackground == color,
              onSelected: (selected) {
                if (!selected) return;
                setState(() => _widgetBackground = color);
                _preferences.setInt('widgetBackground', color);
                unawaited(_publishWidgetSnapshot());
              },
            ),
          OutlinedButton(
            onPressed: () => _editWidgetBackground(context),
            child: const Text('Personalizza'),
          ),
        ],
      ),
      const SizedBox(height: 16),
      Text('Colore degli elementi', style: theme.textTheme.titleSmall),
      Text(
        'Colore di numeri, tendenza, grafico e icone',
        style: theme.textTheme.bodySmall?.copyWith(
          color: colors.onSurfaceVariant,
        ),
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final (label, color) in <(String, int)>[
            ('Menta', 0xff78e5bf),
            ('Azzurro', 0xff78b7ef),
            ('Corallo', 0xffff9a83),
          ])
            ChoiceChip(
              label: Text(label),
              avatar: Icon(Icons.circle, size: 12, color: Color(color)),
              selected: _widgetAccent == color,
              onSelected: (selected) {
                if (!selected) return;
                setState(() => _widgetAccent = color);
                _preferences.setInt('widgetAccent', color);
                unawaited(_publishWidgetSnapshot());
              },
            ),
          OutlinedButton(
            onPressed: () => _editWidgetAccent(context),
            child: const Text('Personalizza'),
          ),
        ],
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: Text(
              'Opacità dello sfondo',
              style: theme.textTheme.titleSmall,
            ),
          ),
          Text('${_widgetBackgroundOpacity.round()}%'),
        ],
      ),
      Slider(
        value: _widgetBackgroundOpacity,
        min: 60,
        max: 100,
        divisions: 8,
        label: '${_widgetBackgroundOpacity.round()}%',
        semanticFormatterCallback: (value) =>
            'Opacità dello sfondo, ${value.round()} percento',
        onChanged: (value) => setState(() => _widgetBackgroundOpacity = value),
        onChangeEnd: (value) {
          final opacity = value.round();
          _preferences.setInt('widgetBackgroundOpacity', opacity);
          unawaited(_publishWidgetSnapshot());
        },
      ),
      Text(
        'Minimo 60% per mantenere leggibili dati e collegamenti.',
        style: theme.textTheme.bodySmall?.copyWith(
          color: colors.onSurfaceVariant,
        ),
      ),
      const SizedBox(height: 16),
      Text('Unità di misura', style: theme.textTheme.titleSmall),
      _choices(GlucoseUnit.values, _unit, (unit) => unit.label, (unit) {
        setState(() => _unit = unit);
        _preferences.setBool('mmol', unit == GlucoseUnit.mmolL);
        _onSensorUpdate();
        _updateCloudNotification();
      }),
      const SizedBox(height: 8),
      Divider(color: colors.outlineVariant),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Mostra fascia nel grafico'),
        value: _target,
        onChanged: !_advanced
            ? null
            : (value) {
                setState(() => _customTarget = value);
                _preferences.setBool('target', value);
              },
      ),
      if (_advanced) ...[
        _threshold('Fascia del grafico · minimo', _low, 55, 100, (value) {
          setState(() => _customLow = value);
        }, (value) => _preferences.setInt('low', value)),
        _threshold('Fascia del grafico · massimo', _high, 120, 250, (value) {
          setState(() => _customHigh = value);
        }, (value) => _preferences.setInt('high', value)),
      ] else
        Text(
          'Fascia preimpostata · ${_unit.format(70)}–${_unit.format(180)} ${_unit.label}',
        ),
    ]);
    final demoAlerts = _alertSettings(context);
    return _pageContent([
      Text('Preferenze', style: theme.textTheme.headlineMedium),
      const SizedBox(height: 20),
      if (service != null && service != ClinicalService.pancares)
        _responsivePair(appearance, _workspacePreferences(context, service))
      else if (widget.aidex != null)
        _responsivePair(appearance, demoAlerts)
      else if (widget.source.isSimulated) ...[
        _responsivePair(appearance, demoAlerts),
        const SizedBox(height: 16),
        _panel(context, [
          Row(
            children: [
              Icon(Icons.lock_outline_rounded, color: colors.primary, size: 18),
              const SizedBox(width: 8),
              Text('Privacy', style: theme.textTheme.titleSmall),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'La demo usa letture simulate. Salva sul dispositivo solo le tue preferenze di visualizzazione e avvisi.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ]),
      ] else ...[
        _responsivePair(appearance, demoAlerts),
        const SizedBox(height: 12),
        const Text(
          'Suoni e vibrazioni si provano con eventi simulati. Le letture in differita non generano avvisi clinici.',
        ),
      ],
      const SizedBox(height: 16),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton(
          onPressed: () =>
              showLicensePage(context: context, applicationName: 'GlucoFree'),
          child: const Text('Licenze open source'),
        ),
      ),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(Icons.language_rounded, color: colors.primary),
        title: const Text('Sito web GlucoFree'),
        subtitle: const Text('glucofree.onrender.com'),
        trailing: const Icon(Icons.open_in_new_rounded),
        onTap: () =>
            openServicePortal(context, 'https://glucofree.onrender.com/'),
      ),
    ]);
  }

  bool _alertEnabled(DemoAlert alert) {
    if (alert == DemoAlert.urgentLow) return true;
    return _alertsEnabled && (!_advanced || _enabled[alert]!);
  }

  bool _alertConfiguredEnabled(DemoAlert alert) =>
      alert == DemoAlert.urgentLow || (!_advanced || _enabled[alert]!);

  AlertMode _alertMode(DemoAlert alert) =>
      _advanced ? _modes[alert]! : AlertMode.soundAndVibration;

  AlertTone _alertTone(DemoAlert alert) =>
      _advanced ? _tones[alert]! : AlertTone.bell;

  (String, String)? _localTone(DemoAlert alert) {
    if (!_advanced || _tones[alert] != AlertTone.local) return null;
    if (_localTones[alert] case final selection?) return selection;
    final uri = _preferences.getString('alertFile.${alert.name}');
    final name = _preferences.getString('alertFileName.${alert.name}');
    return uri == null || name == null ? null : (uri, name);
  }

  void _onSensorUpdate() {
    unawaited(_publishWidgetSnapshot());
    final g7 = widget.dexcomBle;
    final aidex = widget.aidex;
    final liveSensor = g7?.hasSession == true
        ? g7
        : aidex?.hasSession == true
        ? aidex
        : null;
    if (liveSensor != null) {
      _activeAlertSensor = liveSensor;
      unawaited(_careHistory.record(liveSensor.history));
      _processSensorAlerts(
        sourceKey: identical(liveSensor, g7) ? 'dexcomBle' : 'aidexBle',
        hasSession: liveSensor.hasSession,
        sessionEnded: liveSensor.sessionEnded,
        current: liveSensor.hasCurrentReading
            ? liveSensor.history.lastOrNull
            : null,
        history: liveSensor.history,
        status: liveSensor.status,
      );
      return;
    }

    final endedSensor = _activeAlertSensor;
    if (endedSensor != null) {
      _processSensorAlerts(
        sourceKey: identical(endedSensor, g7) ? 'dexcomBle' : 'aidexBle',
        hasSession: false,
        sessionEnded: endedSensor.sessionEnded,
        current: null,
        history: endedSensor.history,
        status: endedSensor.status,
      );
      _activeAlertSensor = null;
      return;
    }

    final cloud = widget.dexcom;
    if (cloud?.connected == true) {
      final latest = cloud!.history.lastOrNull;
      final age = latest == null
          ? null
          : DateTime.now().difference(latest.timestamp);
      final current =
          age != null && !age.isNegative && age <= const Duration(minutes: 10)
          ? latest
          : null;
      _processSensorAlerts(
        sourceKey: 'dexcomCloud',
        hasSession: true,
        sessionEnded: false,
        current: current,
        history: cloud.history,
        status: 'Storico Dexcom aggiornato.',
      );
      return;
    }

    if (_sensorAlertSourceKey != null) {
      _processSensorAlerts(
        sourceKey: _sensorAlertSourceKey!,
        hasSession: false,
        sessionEnded: false,
        current: null,
        history: const [],
        status: 'Sensore disconnesso.',
      );
    }
  }

  void _onDexcomUpdate() {
    _onSensorUpdate();
    _updateCloudNotification();
  }

  void _processSensorAlerts({
    required String sourceKey,
    required bool hasSession,
    required bool sessionEnded,
    required GlucoseReading? current,
    required List<GlucoseReading> history,
    required String status,
  }) {
    if (!MonitorNotifications.available) return;
    if (_sensorAlertSourceKey != sourceKey) {
      _sensorAlertSourceKey = sourceKey;
      _sensorAlerts = SensorAlertTracker(
        lastReading: DateTime.tryParse(
          _preferences.getString('monitorLastReading.$sourceKey') ?? '',
        ),
      );
      _pendingAlerts.clear();
    }
    final previousTime = _sensorAlerts.lastReading;
    final events = _sensorAlerts.update(
      hasSession: hasSession,
      sessionEnded: sessionEnded,
      current: current,
      low: _advanced ? _alertLow : 70,
      high: _advanced ? _alertHigh : 180,
    );
    if (_sensorAlerts.lastReading case final time? when time != previousTime) {
      _preferences.setString(
        'monitorLastReading.$sourceKey',
        time.toIso8601String(),
      );
    }
    if (current != null) {
      final glucoseAlert = current.mgDl <= SensorAlertTracker.urgentLowMgDl
          ? DemoAlert.urgentLow
          : current.mgDl < (_advanced ? _alertLow : 70)
          ? DemoAlert.low
          : current.mgDl > (_advanced ? _alertHigh : 180)
          ? DemoAlert.high
          : null;
      for (final alert in [
        DemoAlert.urgentLow,
        DemoAlert.low,
        DemoAlert.high,
      ]) {
        if (alert != glucoseAlert) _pendingAlerts.remove(alert);
      }
      if (glucoseAlert != null && _pendingAlerts.containsKey(glucoseAlert)) {
        _pendingAlerts[glucoseAlert] =
            '${_unit.format(current.mgDl)} ${_unit.label}';
      }
    }
    for (final event in events) {
      if (!_alertEnabled(event)) continue;
      _pendingAlerts[event] = switch (event) {
        DemoAlert.started => 'Prima lettura corrente ricevuta.',
        DemoAlert.stopped => 'Collegamento con il sensore interrotto.',
        DemoAlert.sensor => 'Il sensore segnala la fine della sessione.',
        DemoAlert.signal => 'Nessuna lettura corrente disponibile.',
        _ => '${_unit.format(current!.mgDl)} ${_unit.label}',
      };
    }
    unawaited(_flushPendingAlerts());
    if (sourceKey == 'dexcomCloud') {
      // Cloud status uses DexcomHistoryService (dataSync), not the Bluetooth
      // foreground service, whose connectedDevice type requires BLE permission.
      if (_statusActive) {
        unawaited(_sendMonitoring(MonitorNotifications.stopStatus()));
        _statusActive = false;
        _lastStatus = null;
        _lastCloudStatus = null;
      }
    } else if (hasSession && !sessionEnded && _statusNotification) {
      final statusState = (status, current?.timestamp, _unit);
      if (_lastStatus != statusState) {
        _lastStatus = statusState;
        _statusActive = true;
        unawaited(
          _sendMonitoring(
            MonitorNotifications.updateStatus(status, current, _unit, history),
          ),
        );
      }
    } else if (_statusActive) {
      _lastStatus = null;
      _statusActive = false;
      unawaited(_sendMonitoring(MonitorNotifications.stopStatus()));
    }
  }

  Future<void> _flushPendingAlerts() async {
    if (_flushingAlerts || !MonitorNotifications.available) return;
    _flushingAlerts = true;
    try {
      while (_pendingAlerts.isNotEmpty) {
        final entry = _pendingAlerts.entries.first;
        if (!_alertEnabled(entry.key)) {
          _pendingAlerts.remove(entry.key);
          continue;
        }
        final mode = _alertMode(entry.key);
        try {
          await MonitorNotifications.notify(
            entry.key,
            body: entry.value,
            tone: mode.sound ? _alertTone(entry.key).name : null,
            file: mode.sound ? _localTone(entry.key)?.$1 : null,
            vibrate: mode.vibration,
          );
          if (_pendingAlerts[entry.key] == entry.value) {
            _pendingAlerts.remove(entry.key);
          }
        } on PlatformException {
          if (mounted && !_monitorUpdateFailed) {
            setState(() => _monitorUpdateFailed = true);
          }
          break;
        } on MissingPluginException {
          break;
        }
      }
    } finally {
      _flushingAlerts = false;
    }
  }

  Future<void> _sendMonitoring(Future<void> request) async {
    try {
      await request;
    } on PlatformException {
      if (mounted && !_monitorUpdateFailed) {
        setState(() => _monitorUpdateFailed = true);
      }
    } on MissingPluginException {
      // Android is the only platform with an installed notification bridge.
    }
  }

  void _updateCloudNotification({bool force = false}) {
    if (!MonitorNotifications.available) return;
    if (_activeAlertSensor?.hasSession == true) return;
    final connection = widget.dexcom;
    if (!_statusNotification || connection?.connected != true) {
      if (_lastCloudStatus != null || (connection != null && force)) {
        _lastCloudStatus = null;
        unawaited(_sendMonitoring(MonitorNotifications.stopCloudStatus()));
      }
      return;
    }
    final data = (
      connection!.history,
      _unit,
      connection.sandbox,
      connection.lastReadingsCheck,
    );
    if (!force && data == _lastCloudStatus) return;
    _lastCloudStatus = data;
    unawaited(
      _sendMonitoring(() async {
        final posted = await MonitorNotifications.updateCloudStatus(
          data.$1.lastOrNull,
          data.$2,
          data.$1,
          sandbox: data.$3,
          origin: connection.origin,
          checkedAt: data.$4,
        );
        if (mounted &&
            _lastCloudStatus == data &&
            _cloudNotificationBlocked == posted) {
          setState(() => _cloudNotificationBlocked = !posted);
        }
      }()),
    );
  }

  Future<void> _enableAndroidNotifications() async {
    String message;
    try {
      final enabled = await MonitorNotifications.requestPermission();
      if (!mounted) return;
      if (enabled) {
        _lastStatus = null;
        setState(() => _monitorUpdateFailed = false);
        _onSensorUpdate();
        _updateCloudNotification(force: true);
      }
      message = enabled
          ? 'Notifiche Android abilitate.'
          : 'Controlla i permessi nelle impostazioni di Android.';
    } on PlatformException {
      message = 'Impossibile verificare il permesso.';
    }
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Widget _alertSettings(BuildContext context) {
    final theme = Theme.of(context);
    return _panel(context, [
      Text('Avvisi', style: theme.textTheme.titleLarge),
      const SizedBox(height: 16),
      Text(
        widget.aidex == null
            ? 'Modalità di prova'
            : 'Gli avvisi seguono le letture correnti di AiDEX/LinX.',
        style: theme.textTheme.bodyMedium,
      ),
      const SizedBox(height: 20),
      _profileChoices(context),
      const SizedBox(height: 12),
      Text(
        _advanced
            ? 'L’avviso a 50 mg/dL o meno è sempre attivo. Puoi personalizzare gli altri avvisi.'
            : 'Grafico e avvisi preimpostati. L’avviso a 50 mg/dL o meno usa il tono urgente.',
      ),
      if (_advanced)
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Abilita gli altri avvisi'),
          value: _alerts,
          onChanged: (value) {
            setState(() => _alerts = value);
            _preferences.setBool('alerts', value);
          },
        ),
      if (_advanced && !_alerts)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            'Gli avvisi sono sospesi. Puoi comunque modificare le preferenze di ciascun avviso.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      const Divider(),
      for (final alert in DemoAlert.values)
        Column(
          children: [
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 12),
              minVerticalPadding: 10,
              title: Text(alert.label),
              subtitle: Text(
                _alertEnabled(alert) ? _alertMode(alert).label : 'Disattivato',
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => _editAlert(context, alert),
            ),
            if (alert != DemoAlert.values.last)
              const Divider(height: 1, indent: 12, endIndent: 12),
          ],
        ),
      if (widget.aidex != null || widget.dexcom != null) ...[
        const Divider(),
        _statusPreference('Su Android, mostra le letture del sensore.'),
        if (MonitorNotifications.available)
          OutlinedButton(
            onPressed: _enableAndroidNotifications,
            child: const Text('Abilita notifiche Android'),
          ),
        if (MonitorNotifications.available) _vibrationControls(),
        if (_monitorUpdateFailed)
          const Text(
            'Android ha segnalato un errore durante l’invio di una notifica.',
          ),
        const SizedBox(height: 8),
        const Text(
          'Avvisi sperimentali. Mantieni attivo il sistema di monitoraggio abituale.',
        ),
      ],
    ]);
  }

  Widget _profileChoices(BuildContext context) => _choices(
    [false, true],
    _advanced,
    (value) => value ? 'Utente avanzato' : 'Nuovo utente',
    (value) => unawaited(_selectAlertProfile(context, value)),
  );

  Widget _workspacePreferences(BuildContext context, ClinicalService service) {
    final dexcom = service == ClinicalService.clarity;
    return _panel(context, [
      Text(
        dexcom ? 'Avvisi' : 'Profilo di personalizzazione',
        style: Theme.of(context).textTheme.titleLarge,
      ),
      const SizedBox(height: 16),
      _profileChoices(context),
      if (dexcom) ...[
        const SizedBox(height: 4),
        const Divider(),
        const SizedBox(height: 8),
        Text(
          'Avvisi per singolo evento',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        if (_advanced)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Abilita gli avvisi ordinari'),
            value: _alerts,
            onChanged: (value) {
              setState(() => _alerts = value);
              _preferences.setBool('alerts', value);
            },
          ),
        if (_advanced && !_alerts)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              'Gli avvisi sono sospesi. Puoi comunque aprire ogni voce e modificarne le impostazioni.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        for (final alert in DemoAlert.values)
          Column(
            children: [
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                minVerticalPadding: 10,
                title: Text(alert.label),
                subtitle: Text(
                  _alertEnabled(alert)
                      ? _alertMode(alert).label
                      : 'Disattivato',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => _editAlert(context, alert),
              ),
              if (alert != DemoAlert.values.last)
                const Divider(height: 1, indent: 12, endIndent: 12),
            ],
          ),
        const Divider(),
        const SizedBox(height: 8),
        _statusPreference(
          'Su Android aggiorna lo storico Dexcom anche in background. '
          'Tocca «Aggiorna» sulla notifica per richiedere un controllo.',
        ),
        if (MonitorNotifications.available)
          OutlinedButton(
            onPressed: _enableAndroidNotifications,
            child: const Text('Abilita notifiche Android'),
          ),
        if (MonitorNotifications.available) _vibrationControls(),
        if (_monitorUpdateFailed)
          const Text(
            'Android ha segnalato un errore durante l’invio di una notifica.',
          ),
      ],
    ]);
  }

  Widget _statusPreference(String subtitle) => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    title: const Text('Notifica silenziosa con grafico'),
    subtitle: Text(subtitle),
    value: _statusNotification,
    onChanged: !_advanced
        ? null
        : (value) async {
            setState(() => _customStatus = value);
            await _preferences.setBool('monitorStatus', value);
            if (!mounted) return;
            _onSensorUpdate();
            _updateCloudNotification(force: true);
          },
  );

  Future<void> _selectAlertProfile(BuildContext context, bool advanced) async {
    if (advanced) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Profilo Utente avanzato'),
          content: Text(
            _workspaceService == null ||
                    _workspaceService == ClinicalService.pancares
                ? 'Puoi disattivare gli avvisi ordinari. L’avviso urgente a 50 mg/dL o meno rimane attivo con suono e vibrazione.'
                : 'Puoi personalizzare la fascia del grafico e le opzioni disponibili per questo servizio.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Annulla'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Passa ad avanzato'),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true) return;
    }
    setState(() => _advanced = advanced);
    _preferences.setBool('alertsAdvanced', advanced);
    _onSensorUpdate();
    _updateCloudNotification(force: true);
  }

  Widget _vibrationControls() => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      OutlinedButton(
        onPressed: _testNotificationVibration,
        child: const Text('Prova vibrazione notifica'),
      ),
      OutlinedButton(
        onPressed: () => _sendMonitoring(MonitorNotifications.vibrate()),
        child: const Text('Prova motore'),
      ),
      TextButton(
        onPressed: () =>
            _sendMonitoring(MonitorNotifications.openVibrationChannel()),
        child: const Text('Impostazioni vibrazione Android'),
      ),
    ],
  );

  Future<void> _testNotificationVibration() =>
      _testAlertNotification(DemoAlert.signal, vibrationOnly: true);

  Future<void> _testAlertNotification(
    DemoAlert alert, {
    bool vibrationOnly = false,
  }) async {
    try {
      final allowed = await MonitorNotifications.requestPermission();
      if (!mounted) return;
      if (!allowed) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Consenti le notifiche a GlucoFree nelle impostazioni di Android.',
            ),
          ),
        );
        return;
      }
      final mode = vibrationOnly ? AlertMode.vibrationOnly : _alertMode(alert);
      await MonitorNotifications.notify(
        alert,
        body: vibrationOnly
            ? 'Prova manuale di vibrazione delle notifiche.'
            : alert.message,
        tone: mode.sound ? _alertTone(alert).name : null,
        file: mode.sound ? _localTone(alert)?.$1 : null,
        vibrate: mode.vibration,
        simulation: true,
        vibrationTest: vibrationOnly,
      );
    } on PlatformException catch (error) {
      if (!mounted) return;
      if (error.code == 'channel_vibration_disabled') {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text(
              'Android ha disattivato la vibrazione del canale di prova.',
            ),
            action: SnackBarAction(
              label: 'Apri impostazioni',
              onPressed: () =>
                  _sendMonitoring(MonitorNotifications.openVibrationChannel()),
            ),
          ),
        );
      } else {
        setState(() => _monitorUpdateFailed = true);
      }
    }
  }

  Future<void> _editAlert(BuildContext context, DemoAlert alert) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (context) => StatefulBuilder(
          builder: (context, refresh) {
            void update(VoidCallback change) {
              setState(change);
              refresh(() {});
            }

            final urgent = alert == DemoAlert.urgentLow;
            final enabled = _alertEnabled(alert);
            final configuredEnabled = _alertConfiguredEnabled(alert);
            final mode = _alertMode(alert);
            final local = _localTone(alert);
            final tone = _alertTone(alert);
            final (str, value, min, max, pref) = switch (alert) {
              DemoAlert.low => (
                'Soglia bassa',
                _advanced ? _alertLow : 70,
                55,
                100,
                'monitorAlertLow',
              ),
              DemoAlert.high => (
                'Soglia alta',
                _advanced ? _alertHigh : 180,
                120,
                250,
                'monitorAlertHigh',
              ),
              _ => ('', 0, 0, 0, ''),
            };
            return Scaffold(
              appBar: AppBar(
                leading: IconButton(
                  tooltip: 'Indietro',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
                title: Text(alert.label),
              ),
              body: SafeArea(
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    if (!_advanced)
                      const Text('Impostazioni del profilo Nuovo utente.'),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Attiva avviso'),
                      value: configuredEnabled,
                      onChanged: !_advanced || urgent
                          ? null
                          : (value) {
                              update(() => _enabled[alert] = value);
                              _preferences.setBool(
                                'alert.${alert.name}',
                                value,
                              );
                            },
                    ),
                    if (pref.isNotEmpty)
                      _threshold(
                        str,
                        value,
                        min,
                        max,
                        (value) {
                          update(() {
                            if (alert == DemoAlert.low) {
                              _alertLow = value;
                            } else {
                              _alertHigh = value;
                            }
                          });
                        },
                        (value) => _preferences.setInt(pref, value),
                        editable: _advanced && configuredEnabled,
                      ),
                    Text(
                      'Modalità avviso',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    DropdownButton<AlertMode>(
                      value: mode,
                      isExpanded: true,
                      items: [
                        for (final item in AlertMode.values)
                          DropdownMenuItem(
                            value: item,
                            child: Text(item.label),
                          ),
                      ],
                      onChanged: !_advanced || !configuredEnabled
                          ? null
                          : (item) {
                              if (item == null) return;
                              update(() => _modes[alert] = item);
                              _preferences.setString(
                                'alertMode.${alert.name}',
                                item.name,
                              );
                            },
                    ),
                    DropdownButton<AlertTone>(
                      isExpanded: true,
                      value: tone,
                      items: [
                        for (final item in AlertTone.values)
                          if (item != AlertTone.local ||
                              tone == AlertTone.local)
                            DropdownMenuItem(
                              value: item,
                              child: Text(
                                item == AlertTone.local
                                    ? local?.$2 ?? 'File locale'
                                    : 'Suoneria · ${item.label}',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                      ],
                      onChanged: !_advanced || !configuredEnabled || !mode.sound
                          ? null
                          : (item) {
                              if (item == null) return;
                              update(() => _tones[alert] = item);
                              _preferences.setString(
                                'tone.${alert.name}',
                                item.name,
                              );
                            },
                    ),
                    if (_advanced &&
                        configuredEnabled &&
                        mode.sound &&
                        MonitorNotifications.available)
                      OutlinedButton.icon(
                        icon: const Icon(Icons.audio_file_outlined),
                        label: const Text('Scegli file audio'),
                        onPressed: () async {
                          try {
                            final selection =
                                await MonitorNotifications.pickSound();
                            if (!mounted ||
                                !context.mounted ||
                                selection == null) {
                              return;
                            }
                            final uri = selection['uri'];
                            final name = selection['name'];
                            if (uri == null || name == null) return;
                            update(() {
                              _localTones[alert] = (uri, name);
                              _tones[alert] = AlertTone.local;
                            });
                            await _preferences.setString(
                              'alertFile.${alert.name}',
                              uri,
                            );
                            await _preferences.setString(
                              'alertFileName.${alert.name}',
                              name,
                            );
                            await _preferences.setString(
                              'tone.${alert.name}',
                              AlertTone.local.name,
                            );
                          } on PlatformException {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('File audio non disponibile.'),
                                ),
                              );
                            }
                          }
                        },
                      ),
                    if (_advanced && mode.sound && !urgent) ...[
                      Text('Volume della prova · ${(_volume * 100).round()}%'),
                      Slider(
                        value: _volume,
                        divisions: 10,
                        onChanged: enabled
                            ? (value) => update(() => _volume = value)
                            : null,
                        onChangeEnd: (value) =>
                            _preferences.setDouble('alertVolume', value),
                      ),
                    ],
                    if (urgent)
                      const Text(
                        'L’avviso scatta a 50 mg/dL o meno. Suono e vibrazione sono sempre attivi nell’app. Il volume effettivo dipende dal livello delle sveglie e dalle impostazioni di Android.',
                      ),
                    if (urgent && MonitorNotifications.available)
                      TextButton(
                        onPressed: () => _sendMonitoring(
                          MonitorNotifications.openAlarmVolume(),
                        ),
                        child: const Text('Apri volume sveglie Android'),
                      ),
                    const SizedBox(height: 12),
                    FilledButton.tonal(
                      onPressed: enabled
                          ? () => _playPreview(context, alert)
                          : null,
                      child: const Text('Prova avviso'),
                    ),
                    if (MonitorNotifications.available)
                      OutlinedButton(
                        onPressed: enabled
                            ? () => _testAlertNotification(alert)
                            : null,
                        child: const Text('Prova notifica Android'),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
    await _player?.stop();
    if (MonitorNotifications.available && widget.aidex?.supported != null) {
      await _sendMonitoring(MonitorNotifications.stopPreview());
    }
  }

  Future<void> _playPreview(BuildContext context, DemoAlert alert) async {
    final mode = _alertMode(alert);
    final tone = _alertTone(alert);
    final volume = _advanced && alert != DemoAlert.urgentLow ? _volume : 1.0;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(content: Text(alert.message)));
    try {
      await Future.wait<void>([
        if (mode.vibration && _canPreviewVibration)
          if (MonitorNotifications.available)
            MonitorNotifications.vibrate()
          else
            HapticFeedback.vibrate(),
        if (mode.sound && volume > 0)
          if (_localTone(alert) case (final uri, _))
            MonitorNotifications.previewFile(uri, volume)
          else
            (_player ??= AudioPlayer()).play(
              AssetSource(
                'sounds/${tone == AlertTone.local ? 'bell' : tone.name}.wav',
              ),
              volume: volume,
            ),
      ]);
    } catch (_) {
      if (!context.mounted) return;
      messenger.showSnackBar(
        const SnackBar(content: Text('Suono o vibrazione non disponibili.')),
      );
    }
  }

  Future<void> _editColor(BuildContext context, {required bool chart}) async {
    final current = chart ? _chartAccent : _appAccent.toARGB32();
    final result = await showDialog<int>(
      context: context,
      builder: (context) => ColorPickerDialog(
        initial: current ?? _appAccent.toARGB32(),
        title: chart ? 'Colore del grafico' : 'Colore dell’app',
        savedColors: _preferences.getStringList('savedColors') ?? const [],
        onSavedColorsChanged: (value) =>
            _preferences.setStringList('savedColors', value),
      ),
    );
    if (!mounted || result == null) return;
    setState(() {
      if (chart) {
        _chartAccent = result;
      } else {
        _appAccent = Color(result);
      }
    });
    await _preferences.setInt(chart ? 'chartAccent' : 'customAccent', result);
    unawaited(_publishWidgetSnapshot());
  }

  Future<void> _editWidgetBackground(BuildContext context) async {
    final result = await showDialog<int>(
      context: context,
      builder: (context) => ColorPickerDialog(
        initial: _widgetBackground,
        title: 'Sfondo dei widget',
        savedColors: _preferences.getStringList('savedColors') ?? const [],
        onSavedColorsChanged: (value) =>
            _preferences.setStringList('savedColors', value),
      ),
    );
    if (!mounted || result == null) return;
    setState(() => _widgetBackground = result);
    await _preferences.setInt('widgetBackground', result);
    unawaited(_publishWidgetSnapshot());
  }

  Future<void> _editWidgetAccent(BuildContext context) async {
    final result = await showDialog<int>(
      context: context,
      builder: (context) => ColorPickerDialog(
        initial: _widgetAccent,
        title: 'Colore degli elementi widget',
        savedColors: _preferences.getStringList('savedColors') ?? const [],
        onSavedColorsChanged: (value) =>
            _preferences.setStringList('savedColors', value),
      ),
    );
    if (!mounted || result == null) return;
    setState(() => _widgetAccent = result);
    await _preferences.setInt('widgetAccent', result);
    unawaited(_publishWidgetSnapshot());
  }

  Widget _pageContent(List<Widget> children, {bool compact = false}) =>
      LayoutBuilder(
        builder: (context, constraints) => SafeArea(
          top: false,
          bottom: false,
          minimum: EdgeInsets.symmetric(
            horizontal: constraints.maxWidth >= 720 ? 32 : 18,
          ),
          child: ListView(
            key: ValueKey(_page),
            padding: EdgeInsets.only(
              top: compact ? 12 : (constraints.maxWidth >= 720 ? 36 : 22),
              bottom: 32,
            ),
            children: [
              Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1080),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: children,
                  ),
                ),
              ),
            ],
          ),
        ),
      );

  Widget _responsivePair(Widget first, Widget second) => LayoutBuilder(
    builder: (context, constraints) => constraints.maxWidth >= 728
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: first),
              const SizedBox(width: 16),
              Expanded(child: second),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [first, const SizedBox(height: 12), second],
          ),
  );

  Widget _statusTag(BuildContext context, IconData icon, String label) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 17, color: colors.onSurfaceVariant),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }

  Widget _panel(
    BuildContext context,
    List<Widget> children, {
    double padding = 18,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surfaceContainerLow,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: EdgeInsets.all(padding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        ),
      ),
    );
  }

  Widget _choices<T>(
    List<T> choices,
    T selected,
    String Function(T) label,
    ValueChanged<T> change, {
    bool singleLine = false,
  }) {
    final chips = [
      for (final choice in choices)
        ChoiceChip(
          label: Text(label(choice)),
          selected: choice == selected,
          onSelected: (active) {
            if (active) change(choice);
          },
        ),
    ];
    if (singleLine) {
      return Row(
        children: [
          for (var index = 0; index < choices.length; index++)
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(
                  right: index == choices.length - 1 ? 0 : 4,
                ),
                child: SizedBox(
                  height: 48,
                  child: ChoiceChip(
                    label: SizedBox(
                      width: double.infinity,
                      child: Text(
                        label(choices[index]),
                        maxLines: 1,
                        textAlign: TextAlign.center,
                      ),
                    ),
                    selected: choices[index] == selected,
                    labelPadding: EdgeInsets.zero,
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    visualDensity: const VisualDensity(
                      horizontal: -2,
                      vertical: 0,
                    ),
                    onSelected: (active) {
                      if (active) change(choices[index]);
                    },
                  ),
                ),
              ),
            ),
        ],
      );
    }
    return Wrap(spacing: 8, runSpacing: 4, children: chips);
  }

  Widget _threshold(
    String label,
    int value,
    int min,
    int max,
    ValueChanged<int> update,
    ValueChanged<int> save, {
    bool editable = true,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('$label · ${_unit.format(value)} ${_unit.label}'),
      Slider(
        value: value.toDouble(),
        min: min.toDouble(),
        max: max.toDouble(),
        divisions: (max - min) ~/ 5,
        semanticFormatterCallback: (value) =>
            '$label, ${_unit.format(value.round())} ${_unit.label}',
        onChanged: editable ? (value) => update(value.round()) : null,
        onChangeEnd: (value) => save(value.round()),
      ),
    ],
  );

  String _time(DateTime date) {
    final local = date.toLocal();
    return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }

  String _readingTime(
    BuildContext context,
    DateTime date, {
    required bool historical,
  }) {
    final local = date.toLocal();
    final now = DateTime.now();
    final clock = _time(local);
    final time = DateUtils.isSameDay(local, now)
        ? clock
        : '${MaterialLocalizations.of(context).formatCompactDate(local)} · $clock';
    final age = now.difference(local);
    if (!historical || age.isNegative || age.inMinutes == 0) {
      return 'Misurata · $time';
    }
    final elapsed = age.inHours == 0
        ? '${age.inMinutes} min'
        : '${age.inHours} h ${(age.inMinutes % 60).toString().padLeft(2, '0')} min';
    return 'Misurata · $time ($elapsed fa)';
  }
}

class _TraceMark extends CustomPainter {
  const _TraceMark(this.color, this.surface);

  final Color color;
  final Color surface;

  @override
  void paint(Canvas canvas, Size size) {
    final point = Offset(size.width - 4, 5);
    final trace = Path()
      ..moveTo(2, size.height - 4)
      ..lineTo(10, 10)
      ..lineTo(15, 13)
      ..lineTo(point.dx, point.dy);
    canvas.drawPath(
      trace,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(point, 3.2, Paint()..color = surface);
    canvas.drawCircle(
      point,
      3.2,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );
  }

  @override
  bool shouldRepaint(_TraceMark oldDelegate) =>
      color != oldDelegate.color || surface != oldDelegate.surface;
}
