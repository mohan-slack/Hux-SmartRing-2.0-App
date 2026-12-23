/// Composition root — when the eIoT adapter lands, this is the ONLY
/// file where the swap happens. Everything else talks to interfaces
/// (RingAdapter, HealthStore) and never needs to change.

import 'dart:io';

import 'package:flutter/foundation.dart' show LicenseEntryWithLineBreaks, LicenseRegistry;
import 'package:flutter/services.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'theme/hux_theme_controller.dart';
import 'core/demo/demo_seed.dart';
import 'core/auth/supabase_auth_service.dart';
import 'core/auth/supabase_config.dart';
import 'core/food/meal_analyzer.dart';
import 'core/environment/environment_service.dart';
import 'core/nudges/system_alarm.dart';
import 'core/nudges/notification_budget.dart';
import 'core/oura/oura_auth.dart';
import 'core/oura/oura_sync.dart';
import 'core/whoop/whoop_auth.dart';
import 'core/whoop/whoop_sync.dart';
import 'core/ultrahuman/ultrahuman_auth.dart';
import 'core/ultrahuman/ultrahuman_sync.dart';
import 'core/ring/health_adapter/health_kit_changes.dart';
import 'core/nudges/notifier.dart';
import 'core/nudges/nudge_service.dart';
import 'core/cycle/cycle_service.dart';
import 'core/journeys/journey_service.dart';
import 'core/meaning/readout_service.dart';
import 'core/meaning/weekly_story.dart';
import 'core/modes/mode_service.dart';
import 'core/profile/profile_service.dart';
import 'core/progress/progress_service.dart';
import 'core/ring/data_source.dart';
import 'core/ring/health_adapter/health_store_ring_adapter.dart';
import 'core/ring/mock_ring_adapter.dart';
import 'core/ring/ring_adapter.dart';
import 'core/storage/db_location.dart';
import 'core/storage/sqlite_health_store.dart';
import 'core/storage/source_guard.dart';
import 'core/ring/health_sources.dart';
import 'core/nudges/smart_notifier.dart';
import 'core/sync/sync_service.dart';
import 'widgets/hux_intro.dart';
import 'core/coach/coach_service.dart';
import 'core/vault/doc_reader.dart';
import 'core/vault/vault_crypto.dart';
import 'core/vault/vault_service.dart';

/// Which [RingAdapter] to wire up — 'mock' (simulated demo data) or
/// 'health' (Apple Health / Health Connect, the v1 launch source). Pass
/// `--dart-define=HUX_SOURCE=health` or `=mock` to `flutter run` /
/// `flutter build` to switch. (The provisional Aizo BLE ring adapter
/// lives on the `ring/aizo-ble` git branch, not in v1.)
///
/// RELEASE builds default to 'health' (the v1 launch: real data from the
/// user's health app, no HUX ring yet). Debug builds keep the demo.
const _isRelease = bool.fromEnvironment('dart.vm.product');
const _sourceEnv = String.fromEnvironment('HUX_SOURCE', defaultValue: _isRelease ? 'health' : 'mock');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Fonts ship inside the app (assets/google_fonts/): never fetched from
  // Google at runtime, so they work offline and nothing is sent to Google.
  GoogleFonts.config.allowRuntimeFetching = false;
  LicenseRegistry.addLicense(() async* {
    for (final f in ['OFL-PlusJakartaSans.txt', 'OFL-Sora.txt']) {
      final text = await rootBundle.loadString('assets/google_fonts/$f');
      yield LicenseEntryWithLineBreaks(const ['google_fonts'], text);
    }
  });
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(const ['GNM Head (Google)'], await rootBundle.loadString('assets/face/NOTICE.txt'));
  });

  if (!SupabaseConfig.isConfigured) {
    // Built without `--dart-define-from-file=.env` (or .env is empty).
    runApp(const _SetupErrorApp());
    return;
  }
  await Supabase.initialize(url: SupabaseConfig.url, publishableKey: SupabaseConfig.anonKey);
  final authService = SupabaseAuthService();

  // Kept out of iCloud / Google backups — see db_location.dart.
  final dbPath = await huxDatabasePath();
  final store = await SqliteHealthStore.open(dbPath);

  // Light / dark: the saved choice, or Auto by the clock.
  await HuxThemeController.instance.load(store);

  // The ONE place the source is chosen. Everything below this line
  // only ever talks to the RingAdapter interface — nothing branches on
  // _sourceEnv again. When eIoT delivers their SDK, EIoTRingAdapter
  // joins this switch (or replaces 'mock' as the default) and nowhere
  // else changes.
  final RingDataSource dataSource;
  final RingAdapter ring;
  switch (_sourceEnv) {
    case 'health':
      dataSource = RingDataSource.health;
      ring = HealthStoreRingAdapter(
        onReport: HealthSourcesStore(store).add,
        // Android: catch nights that arrive late or get deleted (Health Connect change tokens).
        readChangesToken: () => store.readSetting('hc_sleep_changes_token_v1'),
        writeChangesToken: (t) => store.writeSetting('hc_sleep_changes_token_v1', t ?? ''),
        // iPhone: the same, from a HealthKit anchored query (AppDelegate.swift).
        iosSleepChanges: HealthKitChanges.sleep,
      );
    default:
      // chaosMode is off for this demo build so behaviour stays
      // predictable; flip it on locally to exercise the reconnect/
      // retry paths.
      dataSource = RingDataSource.mock;
      ring = MockRingAdapter(seed: 42);
  }

  // Switching demo <-> real health data: clear the other source's readings.
  try {
    await guardDataSource(store, dataSource);
  } catch (_) {
    // Never block startup over it.
  }

  // Health apps: re-read 3 whole days each sync (companion apps such as
  // Zepp/Samsung often push data late) starting at local midnight so
  // daily step totals stay whole; first sync pulls 30 days so the
  // baseline isn't empty on day one (Health Connect allows 30 days back).
  // Set below when Oura is configured; runs after each health sync.
  OuraSync? ouraSync;
  WhoopSync? whoopSync;
  UltrahumanSync? ultrahumanSync;
  final syncService = SyncService(
    ring,
    store,
    overlap: const Duration(days: 3),
    firstSyncWindow: const Duration(days: 30),
    alignToDayStart: true,
    afterSync: () async {
      await ouraSync?.run();
      await whoopSync?.run();
      await ultrahumanSync?.run();
    },
  );
  final modeService = ModeService(store);
  // Cycle (opt-in): phase-matched baselines + one discreet reminder.
  final cycleService = CycleService(store);
  final readoutService = ReadoutService(store, modeService: modeService, cycle: cycleService);
  final storyService = WeeklyStoryService(store);
  final profileService = ProfileService(store);
  // Photo meals go through HUX's backend function (the AI key lives
  // there, never in the app). See supabase/functions/analyze-meal.
  Future<Object?> invokeFunction(String name, Map<String, Object?> body) async {
    try {
      final response = await Supabase.instance.client.functions.invoke(name, body: body);
      return response.data;
    } on FunctionException catch (e) {
      // Keep the HTTP status so screens can say WHY (expired sign-in,
      // function not deployed, server error) instead of "couldn't reach".
      debugPrint('Edge function $name failed: ${e.status} ${e.details}');
      throw FunctionCallException(e.status, e.details?.toString());
    }
  }

  // Oura API (optional): nightly HRV, heart rate and breathing that Oura
  // keeps out of Apple Health. Tokens stay on the phone; the oura-auth
  // function only swaps codes using the client secret.
  if (SupabaseConfig.ouraEnabled) {
    final ouraAuth = OuraAuth(
      clientId: SupabaseConfig.ouraClientId,
      redirectUri: SupabaseConfig.ouraRedirectUri,
      invoke: invokeFunction,
      store: SecureOuraTokenStore(),
      browser: (url, scheme) => FlutterWebAuth2.authenticate(url: url, callbackUrlScheme: scheme),
    );
    OuraConnection.auth = ouraAuth;
    ouraSync = OuraSync(auth: ouraAuth, store: store);
  }

  // WHOOP API (optional): nightly HRV, breathing and skin temperature.
  // Same design as Oura: tokens on the phone, whoop-auth swaps codes.
  if (SupabaseConfig.whoopEnabled) {
    final whoopAuth = WhoopAuth(
      clientId: SupabaseConfig.whoopClientId,
      redirectUri: SupabaseConfig.whoopRedirectUri,
      invoke: invokeFunction,
      store: SecureWhoopTokenStore(),
      browser: (url, scheme) => FlutterWebAuth2.authenticate(url: url, callbackUrlScheme: scheme),
    );
    WhoopConnection.auth = whoopAuth;
    whoopSync = WhoopSync(auth: whoopAuth, store: store);
  }

  // Ultrahuman Partner API (optional): nightly HRV, sleep stages, breathing.
  if (SupabaseConfig.ultrahumanEnabled) {
    final uhAuth = UltrahumanAuth(
      clientId: SupabaseConfig.ultrahumanClientId,
      redirectUri: SupabaseConfig.ultrahumanRedirectUri,
      invoke: invokeFunction,
      store: SecureUltrahumanTokenStore(),
      browser: (url, scheme) => FlutterWebAuth2.authenticate(url: url, callbackUrlScheme: scheme),
    );
    UltrahumanConnection.auth = uhAuth;
    ultrahumanSync = UltrahumanSync(auth: uhAuth, store: store);
  }

  final mealAnalyzer = RemoteMealAnalyzer(invokeFunction);
  // Quiet hours follow your sleep; see core/nudges/smart_notifier.dart.
  // Medicines first when iOS's 64-reminder limit is near; see notification_budget.dart.
  final budget = BudgetNotifier(LocalNotifier(), store);
  budget.reconcile().catchError((Object _) {});
  final notifier = SmartNotifier(budget, store);
  final nudgeService = NudgeService(store, notifier, alarm: AlarmKitAlarm.forPlatform());
  // Health Vault: encrypted records next to the database (not backed up).
  final vaultService = VaultService(
    store,
    AesGcmVaultCipher.device(),
    DirVaultFiles(() async => Directory(p.join(p.dirname(dbPath), 'hux-vault'))),
    notifier: notifier,
  );
  // Mock mode with HUX_DEMO_SEED=true (.env.mock): made-up records and gym
  // sessions, once, so every screen has something to show. Never in release.
  if (!_isRelease && demoSeedEnabled && dataSource == RingDataSource.mock) {
    try {
      await DemoSeed.run(store: store, vault: vaultService);
    } catch (_) {
      // Demo only.
    }
  }
  // Medicine courses end by themselves: re-plan on every start.
  vaultService.syncReminders().catchError((Object _) {});
  // Air & heat (Open-Meteo) through the HUX backend function `air-heat`:
  // the commercial API key stays on the server (secret OPEN_METEO_API_KEY)
  // and one cached answer per city serves everyone. Debug builds fall
  // back to the free API if the function isn't deployed yet.
  final environmentService = EnvironmentService(
    store,
    notifier: notifier,
    remote: (body) => invokeFunction('air-heat', body),
  );
  environmentService.refreshAlert().catchError((Object _) {});
  // Rebuild the reminder schedule from saved settings (it can be lost on
  // reinstall/data clear). Never block or crash startup over it.
  nudgeService.resync().catchError((Object _) {});
  // Cycle heads-up moves with every logged period.
  cycleService.applyHeadsUp(nudgeService).catchError((Object _) {});
  // Journey reminders: the wind-down time moves as the bedtime shifts.
  () async {
    try {
      final journeys = JourneyService(store);
      final active = await journeys.active();
      if (active != null) await nudgeService.setJourneyReminders(journeys.reminders(active));
    } catch (_) {
      // Bonus only.
    }
  }();
  // Morning briefing text mentions the current streak (if it's on).
  () async {
    try {
      final streak = await ProgressService(store).streaks();
      await nudgeService.refreshBriefing(streakDays: streak.current);
    } catch (_) {
      // Bonus only.
    }
  }();

  // Brand intro: the full ~3 s version once (first launch, or after
  // "delete my data"); afterwards a quick fade from the launch screen.
  var introMode = IntroMode.quick;
  try {
    if (await store.readSetting('intro_seen_v1') == null) {
      introMode = IntroMode.full;
      await store.writeSetting('intro_seen_v1', '1');
    }
  } catch (_) {
    // Never block start-up over the intro.
  }

  runApp(HuxApp(
    authService: authService,
    store: store,
    syncService: syncService,
    readoutService: readoutService,
    storyService: storyService,
    modeService: modeService,
    dataSource: dataSource,
    profileService: profileService,
    mealAnalyzer: mealAnalyzer,
    // Coach chat: supabase/functions/coach-chat (AI key lives there).
    coachInvoke: invokeFunction,
    nudgeService: nudgeService,
    environmentService: environmentService,
    vaultService: vaultService,
    // Vault's optional AI helper: supabase/functions/doc-read (text only).
    docStructurer: RemoteDocStructurer(invokeFunction),
    introMode: introMode,
  ));
}

/// Shown when the build has no Supabase config, instead of a crash.
class _SetupErrorApp extends StatelessWidget {
  const _SetupErrorApp();

  @override
  Widget build(BuildContext context) => const MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          body: Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'HUX isn\'t configured.\n\nCopy .env.example to .env, fill in SUPABASE_URL and '
                'SUPABASE_PUBLISHABLE_KEY, then run:\n\nflutter run --dart-define-from-file=.env',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
      );
}
