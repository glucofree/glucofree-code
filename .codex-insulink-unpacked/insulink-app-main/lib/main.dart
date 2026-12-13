import 'dart:async';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:fitbit_air/fitbit_air.dart';
import 'package:insulink/src/analysis/compression/night_compression_state.dart';
import 'package:insulink/src/analysis/weekly/weekly_stats_page.dart';
import 'package:insulink/src/analysis/weekly/weekly_stats_tap.dart';
import 'package:insulink/src/cgm/service/notification_body_tap.dart';
import 'package:insulink/src/google_health/band/band_battery_state.dart';
import 'package:flutter/material.dart';
import 'package:insulink/src/injection/meal_bolus_nudge.dart';
import 'package:flutter/services.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:insulink/src/auth/account_sync.dart';
import 'package:insulink/src/auth/auth_gate.dart';
import 'package:insulink/src/base/launch_hold.dart';
import 'package:insulink/src/injection/bolus_dispatcher.dart';
import 'package:insulink/src/pump/pump_sync.dart';
import 'package:insulink/src/base/bouncy_scroll_behavior.dart';
import 'package:insulink/src/google_health/google_health_state.dart';
import 'package:insulink/src/google_health/sleep/sleep_notification_tap.dart';
import 'package:insulink/src/google_health/sleep/sleep_page.dart';
import 'package:insulink/src/hba1c/hba1c_state.dart';
import 'package:insulink/src/inventory/inventory_state.dart';
import 'package:insulink/src/cgm/cgm_controller.dart';
import 'package:insulink/src/localization/locale_notifier.dart';
import 'package:insulink/src/localization/locales.dart';
import 'package:insulink/src/pump/pod_controller.dart';
import 'package:insulink/src/pump/pod_store.dart';
import 'package:insulink/src/overview/overview_layout.dart';
import 'package:insulink/src/profile/basal/profile_basal_state.dart';
import 'package:insulink/src/profile/battery/profile_battery_state.dart';
import 'package:insulink/src/profile/bolus/profile_bolus_state.dart';
import 'package:insulink/src/profile/developer/profile_developer_state.dart';
import 'package:insulink/src/profile/glucose/profile_glucose_state.dart';
import 'package:insulink/src/profile/language/profile_language_state.dart';
import 'package:insulink/src/profile/prediction/profile_prediction_state.dart';
import 'package:insulink/src/activity_mode/activity_mode_switch_state.dart';
import 'package:insulink/src/profile/silent/profile_silent_state.dart';
import 'package:insulink/src/profile/theme/profile_theme_state.dart';
import 'package:insulink/src/nutrition/food/food_state.dart';
import 'package:insulink/src/nutrition/hydration/nutrition_state.dart';
import 'package:insulink/src/nutrition/meal/meal_state.dart';
import 'package:insulink/src/nutrition/stats/nutrition_layout_state.dart';
import 'package:insulink/src/sport/activity/health_importer.dart';
import 'package:insulink/src/sport/activity/sport_activity_state.dart';
import 'package:insulink/src/sport/activity/today_layout.dart';
import 'package:insulink/src/sport/sport_state.dart';
import 'package:insulink/src/sport/training/cardio_detail_page.dart';
import 'package:insulink/src/sport/training/cardio_training_state.dart';
import 'package:insulink/src/sport/training/detected_training_tap.dart';
import 'package:insulink/src/sport/training_state.dart';
import 'package:insulink/src/theme/app_theme.dart';
import 'package:insulink/src/vendor_keys/vendor_keys.dart';
import 'package:insulink/src/vendor_keys/vendor_keys_warning.dart';
import 'package:provider/provider.dart';
import 'package:insulink/src/base/release_log_gate.dart';

/// The persisted settings the app needs before its first frame can render.
typedef AppPreferences = ({
  String language,
  String theme,
  bool developer,
  ProfileGlucoseState glucose,
  ProfileBolusState bolus,
  ProfileBasalState basal,
  ProfileSilentState silent,
  ProfileBatteryState battery,
  ProfilePredictionState prediction,
  ActivityModeSwitchState activityMode,
  SportState sport,
  TrainingState training,
  CardioTrainingState cardio,
  GoogleHealthState health,
  Hba1cState hba1c,
  TodayLayoutState todayLayout,
  OverviewLayoutState overviewLayout,
  NutritionState nutrition,
  FoodState food,
  MealState meals,
  NutritionLayoutState nutritionLayout,
  InventoryState inventory,
  PodStore podStore,
});

/// The native splash stays up until [AuthGate] knows its first page
/// ([LaunchHold]), so the launch hands over straight to that page.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const ReleaseLogGate().apply();
  const LaunchHold().hold();
  await Locales.init(["de", "en"]);
  await VendorKeys.ensureLoaded();
  // Required so the UI isolate can exchange data with the foreground-service
  // isolate that owns the BLE connection.
  FlutterForegroundTask.initCommunicationPort();
  FitbitAir.registerLicenses();
  runApp(const InsulinkApp());
}

class InsulinkApp extends StatefulWidget {
  const InsulinkApp({super.key});

  /// Reloads the persisted preferences and rebuilds the provider tree. Used
  /// after sign-in so the settings just pulled from the backend take effect.
  static void reload(BuildContext context) {
    context.findAncestorStateOfType<_InsulinkAppState>()?._reload();
  }

  @override
  State<InsulinkApp> createState() => _InsulinkAppState();
}

class _InsulinkAppState extends State<InsulinkApp> with WidgetsBindingObserver {
  /// Null until the first load finishes — that is the only time the app has
  /// nothing to render. A [_reload] KEEPS the previous value on screen while it
  /// re-reads, so adopting pulled settings never flashes back to the splash.
  AppPreferences? _preferences;

  /// Bumped on every completed [_reload] to key the DATA-provider subtree, so it
  /// is rebuilt from scratch instead of reused.
  ///
  /// Load-bearing: a provider's `create` runs once per ELEMENT, not per build.
  /// Without a fresh key the reloaded state objects are constructed and then
  /// dropped on the floor — the account's settings would only reach the app on
  /// the next cold start. The key sits BELOW both [CgmController] AND the
  /// [MaterialApp] (see [_dataProviders]): a reload must never restart the read
  /// pipeline (CLAUDE.md scan throttle) NOR tear down the [Navigator] — doing so
  /// dropped any pushed page and flashed the whole scaffold a second into launch
  /// when the account pull arrived.
  int _generation = 0;

  /// The theme provider lives ABOVE [MaterialApp] (a reload must not remount the
  /// app), so it is created ONCE and updated in place by [_reload] instead of
  /// being recreated per generation.
  ProfileThemeState? _themeState;

  /// Held here rather than created by its provider, so [_reload] can hand it
  /// the archive an account pull just wrote: it lives above the reload point
  /// (the step stream must not restart) and would otherwise never see it.
  final SportActivityState _activityState = SportActivityState();

  /// Reaches the app's [Navigator] from OUTSIDE it: [_AppLifecycle] sits above
  /// the Navigator (it wraps the [MaterialApp]'s child), so it cannot look one
  /// up, and a notification tap has to be able to push a page.
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);
    _start();
  }

  /// Render from local storage FIRST, then sync. The account pull used to sit in
  /// front of the first frame, which put a cold DNS+TLS handshake plus 14 round
  /// trips between the splash and the app.
  Future<void> _start() async {
    await _reload();
    await _pullAccount();
  }

  Future<void> _reload() async {
    final preferences = await _loadPreferences();
    if (!mounted) {
      return;
    }
    final themeState = _themeState;
    if (themeState == null) {
      _themeState = ProfileThemeState(preferences.theme);
    } else {
      themeState.setThemeMode(
        preferences.theme == "dark" ? ThemeMode.dark : ThemeMode.light,
      );
    }
    setState(() {
      _preferences = preferences;
      _generation++;
    });
    await _activityState.reloadArchive();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _activityState.dispose();
    super.dispose();
  }

  /// The state that does NOT come from [AppPreferences] lives above the loading
  /// point: it survives a [_reload], and it starts during the splash instead of
  /// after it. Keeping [CgmController] up here is load-bearing — a rebuilt one
  /// starts with an empty restart cooldown and can fire a back-to-back service
  /// restart, which trips Android's scan throttle (~30 min without devices, see
  /// CLAUDE.md).
  @override
  Widget build(BuildContext context) {
    final preferences = _preferences;
    return MultiProvider(
      providers: [
        // Step counter — only started when the Sport tab is opened
        // (ensureStarted), not here, to avoid forcing the permission/stream at
        // app start.
        ChangeNotifierProvider.value(value: _activityState),
        // Shared G7 read pipeline + service control, observed by the overview
        // and sensor pages.
        ChangeNotifierProvider(create: (_) => CgmController()..init()),
      ],
      child: preferences == null ? const _SplashHold() : _rootApp(preferences),
    );
  }

  /// The app shell that SURVIVES an account-pull reload: the theme provider,
  /// [MaterialApp] and its [Navigator] are built once and stay mounted. Only the
  /// data providers below (see [_dataProviders]) rebuild per generation, so a
  /// mid-session pull refreshes the pulled settings/history without flashing the
  /// scaffold or dropping a page the user had just opened.
  Widget _rootApp(AppPreferences prefs) {
    return ChangeNotifierProvider<ProfileThemeState>.value(
      value: _themeState!,
      child: Consumer<ProfileThemeState>(
        builder: (context, themeState, _) =>
            LocaleBuilder(builder: (locale) => _app(prefs, themeState, locale)),
      ),
    );
  }

  Widget _app(
    AppPreferences prefs,
    ProfileThemeState themeState,
    Locale? locale,
  ) {
    return MaterialApp(
      title: 'Insulink',
      navigatorKey: _navigatorKey,
      scrollBehavior: const BouncyScrollBehavior(),
      themeMode: themeState.themeMode,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      home: const VendorKeysWarning(child: AuthGate()),
      debugShowCheckedModeBanner: false,
      localizationsDelegates: Locales.delegates,
      supportedLocales: Locales.supportedLocales,
      locale: locale,
      builder: (context, child) => _dataProviders(prefs, child!),
    );
  }

  /// The reloadable state providers, keyed by [_generation] so a pull rebuilds
  /// them from the freshly pulled storage. It wraps the [MaterialApp]'s
  /// [Navigator] (`child`) rather than sitting above [MaterialApp], so the
  /// Navigator — which carries its own GlobalKey — keeps its route stack across
  /// the rebuild while the providers below it adopt the new state.
  Widget _dataProviders(AppPreferences prefs, Widget child) {
    return MultiProvider(
      key: ValueKey(_generation),
      providers: [
        ChangeNotifierProvider(
          create: (_) => ProfileLanguageState(prefs.language),
        ),
        ChangeNotifierProvider(
          create: (_) => ProfileDeveloperState(prefs.developer),
        ),
        ChangeNotifierProvider(create: (_) => prefs.glucose),
        ChangeNotifierProvider(create: (_) => prefs.bolus),
        ChangeNotifierProvider(create: (_) => prefs.basal),
        ChangeNotifierProvider(create: (_) => prefs.silent),
        ChangeNotifierProvider(create: (_) => prefs.battery),
        ChangeNotifierProvider(create: (_) => prefs.prediction),
        ChangeNotifierProvider(create: (_) => prefs.activityMode),
        ChangeNotifierProvider(create: (_) => prefs.sport),
        ChangeNotifierProvider(create: (_) => prefs.training),
        ChangeNotifierProvider(create: (_) => prefs.cardio),
        ChangeNotifierProvider(create: (_) => prefs.health..init()),
        ChangeNotifierProvider(create: (_) => BandBatteryState()..load()),
        ChangeNotifierProvider(create: (_) => prefs.hba1c),
        ChangeNotifierProvider(create: (_) => prefs.todayLayout),
        ChangeNotifierProvider(create: (_) => prefs.overviewLayout),
        ChangeNotifierProvider(create: (_) => prefs.nutrition),
        ChangeNotifierProvider(create: (_) => prefs.food),
        ChangeNotifierProvider(create: (_) => prefs.meals),
        ChangeNotifierProvider(
          create: (context) => NightCompressionState(
            meals: prefs.meals,
            glucose: context.read<CgmController>(),
          )..load(),
        ),
        ChangeNotifierProvider(create: (_) => prefs.nutritionLayout),
        ChangeNotifierProvider(create: (_) => prefs.inventory),
        // The pod delivery lock and the paired pod's state, observed by the
        // pump device page.
        ChangeNotifierProvider(
          create: (_) => PodController(store: prefs.podStore),
        ),
        // Carries a confirmed bolus to the pod after the sheet that asked for it
        // has closed, so it has to live above the page tree.
        ChangeNotifierProxyProvider<PodController, BolusDispatcher>(
          create: (context) => BolusDispatcher(
            controller: context.read<PodController>(),
            meals: prefs.meals,
          ),
          update: (_, controller, previous) =>
              previous ??
              BolusDispatcher(controller: controller, meals: prefs.meals),
        ),
      ],
      child: _AppLifecycle(navigatorKey: _navigatorKey, child: child),
    );
  }

  /// Adopts what the account holds server-side (settings changed on the web
  /// panel or another device) AFTER the app is already on screen. It takes as
  /// long as it takes — no time budget, because nothing waits for it.
  ///
  /// Every branch writes into the same secure storage the preferences are read
  /// from, so comparing storage across the pull says whether anything that feeds
  /// the provider tree actually arrived: an unchanged account leaves the running
  /// tree untouched, and only a real settings change costs a [_reload].
  ///
  /// Never throws: a failed sync must only mean "keep the local data", and the
  /// next start retries.
  /// Runs on EVERY cold start so a settings/panel change made elsewhere lands on
  /// the next open. It stays cheap because the one heavy branch — re-pulling and
  /// re-decoding the durable glucose/event history — is throttled inside
  /// [AccountSync]; the light branches (settings, sport, nutrition, inventory,
  /// health) are small JSON and run every time. The before/after compare over the
  /// preference keys (never the `g7.*` archive) still gates the one expensive
  /// [_reload] to a real settings change.
  Future<void> _pullAccount() async {
    const storage = FlutterSecureStorage();
    if ((await storage.read(key: "authentication_token") ?? "").isEmpty) {
      return;
    }
    try {
      final before = _preferenceKeys(await storage.readAll());
      await AccountSync().pullAll(
        null,
        withHistory: await AccountSync.historyDue(),
      );
      if (!mapEquals(before, _preferenceKeys(await storage.readAll()))) {
        await _reload();
      }
    } catch (exception) {
      debugPrint("account sync skipped: $exception");
    }
  }

  /// The storage entries that feed [AppPreferences], with the CGM data dropped.
  ///
  /// [_reload] rebuilds the whole provider tree, so it must only fire for a real
  /// settings change. The glucose archive/live keys (`g7.*`) are NOT preferences
  /// — [CgmController], above the reload point, owns them — yet the account pull
  /// rewrites the glucose history on EVERY launch. Comparing the whole store
  /// therefore reloaded the entire app a second time on every start (the second
  /// hitch on open). Ignoring the CGM keys leaves the compare to the settings the
  /// reload actually adopts.
  Map<String, String> _preferenceKeys(Map<String, String> all) {
    return {
      for (final entry in all.entries)
        if (!entry.key.startsWith("g7.")) entry.key: entry.value,
    };
  }

  /// The silent state needs both its mode and its window, and the raw read
  /// resolves a lapsed mute for us — so it can't use the one-value loader.
  Future<ProfileSilentState> _silentState() async {
    final stored = await ProfileSilentState.loadRaw();
    return ProfileSilentState(stored.mode, stored.window);
  }

  Future<AppPreferences> _loadPreferences() async {
    const storage = FlutterSecureStorage();
    final language =
        await storage.read(key: "language") ??
        PlatformDispatcher.instance.locale.languageCode;
    final theme =
        await storage.read(key: "theme") ??
        (PlatformDispatcher.instance.platformBrightness == Brightness.dark
            ? "dark"
            : "light");
    return (
      language: language,
      theme: theme,
      developer: await ProfileDeveloperState.load(),
      glucose: await ProfileGlucoseState.load(),
      bolus: await ProfileBolusState.load(),
      basal: await ProfileBasalState.load(),
      silent: await _silentState(),
      battery: await ProfileBatteryState.load(),
      prediction: await ProfilePredictionState.load(),
      activityMode: await ActivityModeSwitchState.load(),
      sport: await SportState.load(),
      training: await TrainingState.load(),
      cardio: await CardioTrainingState.load(),
      health: await GoogleHealthState.load(),
      hba1c: await Hba1cState.load(),
      todayLayout: await TodayLayoutState.load(),
      overviewLayout: await OverviewLayoutState.load(),
      nutrition: await NutritionState.load(),
      food: await FoodState.load(),
      meals: await MealState.load(),
      nutritionLayout: await NutritionLayoutState.load(),
      inventory: await InventoryState.load(),
      podStore: await PodStore.open(),
    );
  }
}

/// Fills the screen while the preferences load. Flutter tears the native splash
/// down as soon as it paints its FIRST frame, so an empty widget there is a
/// visible black flash between splash and app. Painting the scaffold background
/// makes that frame indistinguishable from the app that follows.
///
/// The persisted theme is exactly what is still being loaded, so this goes by
/// the OS brightness — the same fallback `_loadPreferences` uses when no theme
/// is stored.
class _SplashHold extends StatelessWidget {
  const _SplashHold();

  @override
  Widget build(BuildContext context) {
    final dark =
        PlatformDispatcher.instance.platformBrightness == Brightness.dark;
    return ColoredBox(
      color: dark
          ? AppTheme.dark.scaffoldBackgroundColor
          : AppTheme.light.scaffoldBackgroundColor,
    );
  }
}

/// Sits just below the provider tree so it can read the shared state, and runs
/// the once-per-open / on-resume side effects: start the live step counter (if
/// already permitted) so the overview counts without opening the Sport tab, and
/// re-read the pending auto-detected trainings the background service may have
/// written while we were away.
class _AppLifecycle extends StatefulWidget {
  const _AppLifecycle({required this.navigatorKey, required this.child});

  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;

  @override
  State<_AppLifecycle> createState() => _AppLifecycleState();
}

class _AppLifecycleState extends State<_AppLifecycle>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    DetectedTrainingTap.requested.addListener(_openDetectedTraining);
    WeeklyStatsTap.requested.addListener(_openWeeklyStats);
    SleepNotificationTap.requested.addListener(_openSleepPage);
    unawaited(NotificationBodyTap.start());
    FlutterForegroundTask.addTaskDataCallback(_onServiceData);
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  @override
  void dispose() {
    DetectedTrainingTap.requested.removeListener(_openDetectedTraining);
    WeeklyStatsTap.requested.removeListener(_openWeeklyStats);
    SleepNotificationTap.requested.removeListener(_openSleepPage);
    FlutterForegroundTask.removeTaskDataCallback(_onServiceData);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Re-reads the meal log and the pod store once the service has booked what a
  /// notification button asked for.
  ///
  /// The resume reload alone missed it. The tap is carried out on the service's
  /// next watchdog tick, usually AFTER the user unlocked and the resume reload had
  /// already run, and with the app open there is no resume at all. The insulin
  /// page and chart then lacked the dose, and the next meal saved in the app
  /// wrote the stale list over it.
  void _onServiceData(Object data) {
    if (data is Map && data['t'] == 'meals') {
      unawaited(_reloadBookedDose());
    }
  }

  Future<void> _reloadBookedDose() async {
    final pod = context.read<PodController>();
    await context.read<MealState>().reload();
    await pod.store.reload();
    pod.notifyRunningBolusChanged();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refresh();
    } else if (state == AppLifecycleState.paused) {
      // Final backup of today's steps before we're backgrounded/killed, so they
      // reach the account and survive a reinstall.
      if (mounted) {
        context.read<SportActivityState>().flushToday();
      }
      const MealBolusNudge().send();
    }
  }

  void _refresh() {
    if (!mounted) {
      return;
    }
    context.read<SportActivityState>().startIfPermitted();
    unawaited(_reloadCardio());
    _openWeeklyStats();
    // Re-read the meal log: the background service writes to it when the user
    // accepts a countermeasure from a pre-warning notification, and this state
    // holds the log in memory. Without this the new meal is invisible AND the
    // next one logged in the app saves the stale list over it.
    unawaited(context.read<MealState>().reload());
    // A dose the app was still sending when it was killed. Resolved against the
    // pod rather than assumed either way — the one thing that must not happen is
    // the app quietly forgetting that insulin might be running.
    unawaited(context.read<BolusDispatcher>().resolveStranded());
    // Catches up the account copy of a pod's key when it never landed: the
    // ordinary mirror only runs off a successful pod operation, and a pod that
    // is paired but not yet activated never produces one.
    unawaited(PumpSync().ensureMirrored(context.read<PodController>().store));
    unawaited(_refreshHealth());
    _openSleepPage();
  }

  /// Re-read what the detection service wrote, THEN show a training the user
  /// tapped its notification for. In that order: a tap that launched the app
  /// names a detection this state has not read yet.
  Future<void> _reloadCardio() async {
    await context.read<CardioTrainingState>().reloadPending();
    if (mounted) {
      _openDetectedTraining();
    }
  }

  /// Open the sleep page the "last night" notification was tapped for. A tap
  /// that launched the app can land before the navigator exists; it then
  /// stays requested and [_refresh] opens it after the first frame.
  void _openSleepPage() {
    final navigator = widget.navigatorKey.currentState;
    if (!SleepNotificationTap.requested.value || navigator == null) {
      return;
    }
    SleepNotificationTap.requested.value = false;
    navigator.push(MaterialPageRoute<void>(builder: (_) => const SleepPage()));
  }

  /// Open the detected training a notification tap asked for, as if it had been
  /// opened from the Sport tab. Silently drops a training that is gone by now
  /// (rejected from the notification's own button, deleted elsewhere).
  void _openDetectedTraining() {
    final id = DetectedTrainingTap.requested.value;
    if (id == null || !mounted) {
      return;
    }
    final training = context.read<CardioTrainingState>().trainingById(id);
    if (training == null) {
      return;
    }
    DetectedTrainingTap.requested.value = null;
    widget.navigatorKey.currentState?.push(
      MaterialPageRoute<void>(
        builder: (_) => CardioDetailPage(training: training),
      ),
    );
  }

  /// Open the weekly review a tap on the weekly summary asked for. Kept asked
  /// for until a navigator exists: a tap that launched the app lands before
  /// the first frame, and the post-frame refresh tries again.
  void _openWeeklyStats() {
    final navigator = widget.navigatorKey.currentState;
    if (!WeeklyStatsTap.requested.value || !mounted || navigator == null) {
      return;
    }
    WeeklyStatsTap.requested.value = false;
    navigator.push(
      MaterialPageRoute<void>(builder: (_) => const WeeklyStatsPage()),
    );
  }

  /// Refreshes the Google Health metrics and, while connected, imports today's
  /// steps/distance/calories into the Today tiles — so a relaunch or resume
  /// updates them without waiting for the Sport tab to be opened. Sequential:
  /// the `health` plugin has a single activity-result channel, so the metrics
  /// refresh and the import must not overlap.
  /// The metrics refresh is throttled + shared inside [GoogleHealthState] (a full
  /// import froze the UI thread on open — see there). It returns false on a
  /// throttled no-op, so today's steps import only runs when metrics actually
  /// refreshed.
  Future<void> _refreshHealth() async {
    final health = context.read<GoogleHealthState>();
    if (!await health.refreshIfConnected()) {
      return;
    }
    if (!mounted) {
      return;
    }
    await HealthImporter().import(
      context.read<SportState>(),
      context.read<SportActivityState>(),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
