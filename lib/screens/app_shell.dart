/// The app's top-level shell: bottom navigation across Today, Trends,
/// Story, and Modes. The demo banner is pinned here, above all four
/// tabs — a single, unmissable element rather than four copies that
/// could drift out of sync. Each tab keeps its own state when you
/// switch away and back (IndexedStack builds every tab once and keeps
/// them alive, rather than disposing and rebuilding on every switch).
///
/// Liquid-glass notes: the dark stage ([HuxBackground]) is painted
/// ONCE here behind everything; screens never paint their own. The nav
/// bar is the app's ONE real BackdropFilter — `extendBody: true` lets
/// tab content scroll behind it, so the blur has something genuine to
/// refract (see hux_glass.dart for why panels elsewhere fake it).

import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform, kDebugMode;
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase;
import 'package:material_ui/material_ui.dart';
import '../theme/hux_fonts.dart';

import '../core/auth/supabase_config.dart';
import '../core/circles/circles.dart';
import '../core/gym/gym_log.dart';
import '../core/gym/splits.dart';
import '../core/plans/today_verdict.dart';
import '../core/home/home_widget_bridge.dart';
import '../core/auth/auth_service.dart';
import '../core/environment/environment_service.dart';
import '../core/food/food_log_service.dart';
import '../core/calendar/free_busy.dart';
import '../core/coach/card_ledger.dart';
import '../core/mind/daily_wisdom.dart';
import '../core/reps/rep_counter.dart';
import '../core/run/gps_source.dart';
import '../core/run/run_tracker.dart';
import '../core/ring/health_adapter/health_kit_changes.dart';
import '../core/timeline/timeline_loader.dart';
import 'timeline/timeline_screen.dart';
import '../core/coach/coach_context.dart';
import '../core/coach/coach_nudges.dart';
import '../core/coach/weekly_checkin.dart';
import '../core/meaning/daily_readout.dart';
import '../core/meaning/hux_charge.dart';
import '../core/nudges/wake_alarm.dart';
import '../core/nudges/smart_notifier.dart';
import '../core/progress/week_score_loader.dart';
import '../core/cycle/cycle_health_source.dart';
import '../core/cycle/cycle_service.dart';
import '../core/coach/coach_service.dart';
import '../core/food/meal_analyzer.dart';
import '../core/home/home_extras.dart';
import '../core/legal/privacy_service.dart';
import '../core/nudges/nudge_service.dart';
import '../core/plans/plan_library.dart';
import '../core/plans/plan_progress.dart';
import '../core/plans/speaker.dart';
import '../core/plans/voice_cues.dart';
import '../core/progress/progress_service.dart';
import '../core/journal/journal.dart';
import '../core/journeys/journey_service.dart';
import '../core/meaning/day_plan.dart';
import '../core/meaning/readout_service.dart';
import '../core/meaning/weekly_story.dart';
import '../core/modes/mode_service.dart';
import '../core/profile/feature_catalog.dart';
import '../core/profile/profile_service.dart';
import '../core/profile/user_profile.dart';
import '../core/ring/data_source.dart';
import '../core/media/exercise_clips.dart';
import '../core/storage/health_store.dart';
import '../core/sync/sync_service.dart';
import '../core/vault/doc_reader.dart';
import '../core/vault/doc_scanner.dart';
import '../core/vault/vault_service.dart';
import '../theme/hux_glass.dart';
import '../theme/hux_tokens.dart';
import '../theme/hux_theme_controller.dart';
import '../theme/hux_ui.dart';
import '../widgets/hux/hux_3d.dart';
import '../widgets/hux/hux_kit.dart';
import 'home/plan_sheet.dart';
import 'hubs/plans_hub.dart';
import 'hubs/progress_hub.dart';
import 'air_heat_screen.dart';
import 'briefing_screen.dart';
import 'cycle/cycle_screen.dart';
import 'journeys/journey_today_screen.dart';
import 'journeys/journeys_screen.dart';
import 'coach/coach_screen.dart';
import 'legal/privacy_account_screen.dart';
import 'food/food_screen.dart';
import 'for_you.dart';
import 'health_sources_screen.dart';
import 'reminder_health_screen.dart';
import 'journal_screen.dart';
import 'circles/circles_screen.dart';
import 'gym/gym_session_screen.dart';
import 'gym/gym_split_screen.dart';
import 'gym/runners_stretch.dart';
import 'gym/workout_settings_screen.dart';
import 'face/accuracy_session_screen.dart';
import 'plans/plan_detail_screen.dart';
import 'plans/session_player_screen.dart';
import 'mind/breathing_screen.dart';
import 'reps/rep_camera_screen.dart';
import 'mind/wisdom_screen.dart';
import 'plans/plans_screen.dart';
import 'sit_nudge_screen.dart';
import 'walk_nudge_screen.dart';
import 'vault/vault_screen.dart';
import 'vault/recovery_screen.dart';
import 'vault/vault_widgets.dart' show VaultLock;
import '../core/vault/incoming_files.dart';
import '../core/vault/vault_models.dart' show DoseSlot;
import '../core/vault/med_schedule.dart';
import '../core/nudges/notifier.dart';
import 'face/face_check_screen.dart';
import 'modes_screen.dart';
import 'onboarding/onboarding_screen.dart';
import 'today_screen.dart';

class AppShell extends StatefulWidget {
  final HealthStore store;
  final SyncService syncService;
  final ReadoutService readoutService;
  final WeeklyStoryService storyService;
  final ModeService modeService;

  /// Which [RingAdapter] the composition root wired up — decides the
  /// banner's text and color. Defaults to [RingDataSource.mock] so
  /// every existing caller/test that predates this field is unaffected.
  final RingDataSource dataSource;

  /// Busy times from the phone's calendar, for Today's verdict (off
  /// until the user turns it on).
  final CalendarAccess calendar;

  /// Optional so every existing caller/test that predates sign-in stays
  /// unaffected — when null, the banner simply has no sign-out icon
  /// (there's no `app.dart`-level auth gate to return to).
  final AuthService? authService;

  /// Optional, like [authService]: without it there's no "For you"
  /// section and no Explore screen (every pre-personalisation test).
  final ProfileService? profileService;

  /// Photo meal analysis; null = photo logging shows "coming soon".
  final MealAnalyzer? mealAnalyzer;

  /// Backend call for the coach; null = coach shows "not set up".
  final FunctionInvoker? coachInvoke;

  /// Called after "Delete data on this phone" so first-run screens
  /// (privacy notice, questions) show again.
  final VoidCallback? onLocalDataDeleted;

  /// Reminders; null = nudge features show "coming soon".
  final NudgeService? nudgeService;

  /// Air & heat outlooks; null = "coming soon".
  final EnvironmentService? environmentService;

  /// Health Vault; null = no Vault row in Profile.
  final VaultService? vaultService;

  /// The Vault's optional AI helper for hard-to-read text.
  final DocStructurer? docStructurer;

  /// Home syncs on open/resume (see TodayScreen.autoSync). The app
  /// turns this on; widget tests leave it off.
  final bool autoSync;

  const AppShell({
    super.key,
    required this.store,
    required this.syncService,
    required this.readoutService,
    required this.storyService,
    required this.modeService,
    this.dataSource = RingDataSource.mock,
    this.calendar = const NoCalendar(),
    this.authService,
    this.profileService,
    this.mealAnalyzer,
    this.coachInvoke,
    this.onLocalDataDeleted,
    this.nudgeService,
    this.environmentService,
    this.vaultService,
    this.docStructurer,
    this.autoSync = false,
  });

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;

  late final JournalService _journal = JournalService(widget.store);
  late final FoodLogService _foodLog = FoodLogService(widget.store);
  late final PlanProgressService _plans = PlanProgressService(
    widget.store,
    onDone: (id) {
      final name = planById(id)?.name ?? 'a guided walk';
      _circles?.shareActivity(name);
      final note = TodayPlanner.afterSession(done: name);
      widget.nudgeService?.scheduleCoachNote(title: note.title, body: note.body);
    },
  );

  /// Circles need a signed-in account on the HUX server; none in widget tests.
  late final CirclesService? _circles = widget.authService == null || !SupabaseConfig.isConfigured
      ? null
      : CirclesService(SupabaseCirclesBackend(Supabase.instance.client));
  late final ProgressService _progress = ProgressService(widget.store);
  late final JourneyService _journeys = JourneyService(widget.store);
  late final CycleService _cycle = CycleService(widget.store, source: HealthCycleSource());
  late final HomeExtrasLoader _homeExtras = HomeExtrasLoader(
    store: widget.store,
    foodLog: _foodLog,
    nudges: widget.nudgeService,
    environment: widget.environmentService,
    plans: _plans,
    journal: _journal,
    journeys: _journeys,
    cycle: _cycle,
    vault: widget.vaultService,
    demo: widget.dataSource == RingDataSource.mock,
    calendar: widget.calendar,
  );
  late final PrivacyService _privacy = PrivacyService(
    widget.store,
    auth: widget.authService,
    stopReminders: widget.nudgeService?.cancelAll,
    wipeVault: widget.vaultService?.wipe,
    exportVault: widget.vaultService?.export,
  );
  late final CoachService _coach = CoachService(
    widget.store,
    invoke: widget.coachInvoke,
    loadContext: CoachContextLoader(
      store: widget.store,
      readouts: widget.readoutService,
      profiles: widget.profileService,
      cycle: _cycle,
      health: widget.vaultService?.coachLines,
    ).load,
  );

  /// IndexedStack keeps Today's State alive when you switch away —
  /// that's the point, tab state survives. But it also means Today
  /// never re-reads the store on its own if something changed it
  /// elsewhere (e.g. starting a mode from the Modes tab). Ping this
  /// every time Today becomes the visible tab so it refreshes instead
  /// of silently showing what it looked like when it was last built.
  final _todayRefresh = ValueNotifier<int>(0);

  /// Pinged when the Coach / Progress tabs become visible again, so
  /// IndexedStack-kept screens don't go stale.
  final _coachRefresh = ValueNotifier<int>(0);
  final _progressRefresh = ValueNotifier<int>(0);

  /// A question waiting for the Coach tab (from the Home "coach noticed" card).
  final _coachDraft = ValueNotifier<CoachDraft?>(null);

  /// Which part of the Progress tab is showing (Trends / Story / Streaks).
  final _progressSection = ValueNotifier<ProgressSection>(ProgressSection.score);

  static const _homeTab = 0;
  static const _coachTab = 1;
  static const _plansTab = 2;
  static const _progressTab = 3;

  @override
  void dispose() {
    _life?.dispose();
    IncomingFiles.arrivals.removeListener(_openIncoming);
    _todayRefresh.dispose();
    _coachRefresh.dispose();
    _progressRefresh.dispose();
    _coachDraft.dispose();
    _progressSection.dispose();
    super.dispose();
  }

  /// The name the user gave in onboarding (loaded once, refreshed after
  /// editing answers).
  String? _profileName;

  @override
  void initState() {
    super.initState();
    _loadName();
    if (widget.autoSync) {
      // The app, not widget tests.
      _runWeekly();
      _life = AppLifecycleListener(
        onResume: () {
          NudgeEngagement(widget.store).recordOpen().catchError((Object _) {});
          _replanIfTravelled();
        },
      );
      WidgetsBinding.instance.addPostFrameCallback((_) => _smartNudges());
      // PDFs and photos shared into HUX from WhatsApp, Files or email.
      IncomingFiles.listen();
      IncomingFiles.arrivals.addListener(_openIncoming);
      WidgetsBinding.instance.addPostFrameCallback((_) => _openIncoming());
    }
  }

  bool _incomingBusy = false;

  /// Each shared file opens Health Records, read and ready to review.
  Future<void> _openIncoming() async {
    final vault = widget.vaultService;
    if (_incomingBusy || vault == null || !mounted) return;
    _incomingBusy = true;
    try {
      for (final path in await IncomingFiles.take()) {
        if (!mounted) return;
        await Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => VaultScreen(
            vault: vault,
            scanner: DeviceDocScanner(),
            structurer: widget.docStructurer,
            journeys: _journeys,
            store: widget.store,
            incomingPath: path,
          ),
        ));
      }
    } finally {
      _incomingBusy = false;
    }
  }

  late final WeeklyCheckIn _weekly = WeeklyCheckIn(
    widget.store,
    _coach,
    score: () => loadWeekScore(widget.store, _progress),
    sleepDebtMin: () async => (await _coach.previewContext()).sleepDebtMin,
  );

  /// Each readout: re-plan tonight's reminders and the sleep quiet hours.
  /// Latest readout's Charge: journeys adapt to it.
  HuxCharge? _charge;

  void _onReadout(DailyReadout r) {
    _charge = r.charge;
    _publishWidget(r.charge);
    final n = widget.nudgeService;
    final bed = r.plan?.bedtime;
    if (n == null) return;
    () async {
      try {
        await n.refreshEvening(bed?.bedtime);
        if (bed != null) await n.learnQuiet(bed: bed.bedtime, wake: bed.bedtime.add(bed.sleepGoal));
      } catch (_) {}
    }();
  }

  /// Reminders the user never acts on get paused (and we say so).
  Future<void> _smartNudges() async {
    final n = widget.nudgeService;
    if (n == null) return;
    try {
      await NudgeEngagement(widget.store).recordOpen();
      if (!await n.backOffIgnored() || !mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        duration: const Duration(seconds: 8),
        content: const Text("Walk reminders paused — you weren't using them this week."),
        action: SnackBarAction(label: 'Keep them', onPressed: () => n.resumeWalk()),
      ));
    } catch (_) {}
  }

  AppLifecycleListener? _life;

  /// Sunday evening: the coach's weekly message, and next week's reminder.
  Future<void> _runWeekly() async {
    try {
      if (await _weekly.postIfDue()) _coachRefresh.value++;
      await widget.nudgeService?.setWeeklyCheckIn(await _coach.hasConsent());
    } catch (_) {
      // A bonus: never break the app over it.
    }
  }

  Future<void> _loadName() async {
    try {
      final n = (await widget.profileService?.loadProfile())?.name;
      if (mounted && n != _profileName) setState(() => _profileName = n);
    } catch (_) {}
  }

  /// Greeting name: the one they told us; else the email's first word,
  /// but ONLY when it's clearly a first name ("mohan.r@…" → "Mohan").
  /// "mohanreddyt786@…" gives no name — better "Evening" than a wrong one.
  String? get _firstName {
    final given = _profileName?.split(' ').first;
    if (given != null && given.isNotEmpty) return given;
    final email = widget.authService?.currentUser?.email;
    if (email == null || !email.contains('@')) return null;
    final m = RegExp(r'^([A-Za-z]{2,10})(?:[._-]|$)').firstMatch(email.split('@').first);
    final word = m?.group(1);
    if (word == null) return null;
    return word[0].toUpperCase() + word.substring(1).toLowerCase();
  }

  void _onDestinationSelected(int index) {
    final changed = index != _index;
    setState(() => _index = index);
    if (index == 0) _todayRefresh.value++;
    if (changed && index == _coachTab) {
      _coachRefresh.value++;
      if (widget.autoSync) _runWeekly();
    }
    if (changed && index == _progressTab) _progressRefresh.value++;
  }

  /// Journeys: the running one's Today screen, or the picker.
  Future<void> _openJourneys() async {
    final diet = (await widget.profileService?.loadProfile())?.diet;
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => JourneysScreen(
        journeys: _journeys,
        nudges: widget.nudgeService,
        diet: diet,
        cycle: _cycle,
        morningCharge: _charge?.morningCharge,
        shortSleep: _charge?.shortSleep ?? false,
        food: _foodLog,
      ),
    ));
    _todayRefresh.value++;
  }

  /// From the Home card: straight to today's journey day.
  Future<void> _openJourneyToday() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => JourneyTodayScreen(
        journeys: _journeys,
        nudges: widget.nudgeService,
        cycle: _cycle,
        morningCharge: _charge?.morningCharge,
        shortSleep: _charge?.shortSleep ?? false,
        food: _foodLog,
      ),
    ));
    _todayRefresh.value++;
  }

  /// Cycle (opt-in, private): intro + set-up the first time.
  Future<void> _openCycle() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => CycleScreen(cycle: _cycle, nudges: widget.nudgeService),
    ));
    _todayRefresh.value++;
  }

  /// Opens Life modes (no longer a tab: it lives under Plans).
  Future<void> _openModes() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => Scaffold(
        appBar: AppBar(title: const Text('Life modes')),
        body: ModesScreen(modeService: widget.modeService),
      ),
    ));
    _todayRefresh.value++; // a started/ended mode changes Home
  }

  void _showProgress(ProgressSection section) {
    Navigator.of(context).popUntil((route) => route.isFirst);
    _progressSection.value = section;
    _onDestinationSelected(_progressTab);
  }

  /// Opens a feature, then refreshes Home (a meal, journal entry or plan
  /// session logged there changes the agenda and food card).
  Future<void> _openFeature(FeatureId id) async {
    if (id == FeatureId.familyCircle && _circles != null) return _openCircles();
    await _openFeatureInner(id);
    _todayRefresh.value++;
  }

  Future<void> _openFeatureInner(FeatureId id) async {
    final profiles = widget.profileService;
    try {
      await profiles?.recordOpen(id);
    } catch (_) {
      // Usage counts only re-rank cards; never block opening a feature.
    }
    if (!mounted) return;

    final info = FeatureCatalog.of(id);
    if (!info.isAvailable) {
      final voted = (await profiles?.votedFeatures())?.contains(id) ?? false;
      if (!mounted) return;
      await showComingSoonSheet(
        context,
        info: info,
        alreadyVoted: voted,
        onVote: () async {
          await profiles?.vote(id);
        },
      );
      return;
    }

    // Features with their own screen open it on top.
    if (id == FeatureId.healthRecords || id == FeatureId.medicineReminders || id == FeatureId.doctorReport) {
      await _openVault();
      return;
    }
    if (id == FeatureId.faceCheck) {
      final vault = widget.vaultService;
      if (vault == null) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => FaceCheckScreen(vault: vault, store: widget.store),
      ));
      return;
    }
    if (id == FeatureId.cycleTracker) {
      await _openCycle();
      return;
    }
    if (id == FeatureId.indianJournal) {
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => JournalScreen(journal: _journal),
      ));
      return;
    }
    if (id == FeatureId.aiCoach) {
      Navigator.of(context).popUntil((route) => route.isFirst);
      _onDestinationSelected(_coachTab);
      return;
    }
    if (id == FeatureId.streaksMonthly) {
      _showProgress(ProgressSection.streaks);
      return;
    }
    if (id == FeatureId.sleepRegularity) {
      _showProgress(ProgressSection.trends);
      return;
    }
    if (id == FeatureId.weeklyStory) {
      _showProgress(ProgressSection.story);
      return;
    }
    if (id == FeatureId.shaadiMode ||
        id == FeatureId.examMode ||
        id == FeatureId.nightShiftMode ||
        id == FeatureId.fastingMode) {
      await _openModes();
      return;
    }
    if (id == FeatureId.airAndHeatAlerts && widget.environmentService != null) {
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => AirHeatScreen(env: widget.environmentService!),
      ));
      return;
    }
    if (id == FeatureId.beginnerWalkPlan || id == FeatureId.zeroTo5k) {
      final profile = await profiles?.loadProfile();
      final goals = profile?.goals ?? const <Goal>[];
      final recommended = recommendedPlanIds(
        elder: goals.contains(Goal.activeElder) ||
            profile?.dayType == DayType.retired ||
            profile?.audience == Audience.parent,
        fitGoal: goals.contains(Goal.getFit) || id == FeatureId.zeroTo5k,
        weightOrSugar: goals.contains(Goal.loseWeight) || goals.contains(Goal.sugarBp),
        desk: profile?.dayType == DayType.desk,
      );
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => PlansScreen(
          progress: _plans,
          recommended: recommended,
          language: CueLanguageTts.fromProfile(profile?.language),
          speakerFactory: TtsSpeaker.new,
        ),
      ));
      return;
    }
    if (id == FeatureId.sitTooLong && widget.nudgeService != null) {
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => SitNudgeScreen(nudges: widget.nudgeService!),
      ));
      return;
    }
    if (id == FeatureId.walkAfterMeal && widget.nudgeService != null) {
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => WalkNudgeScreen(nudges: widget.nudgeService!),
      ));
      return;
    }
    if (id == FeatureId.proteinGap) {
      final profile = await profiles?.loadProfile();
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => FoodScreen(
          foodLog: _foodLog,
          analyzer: widget.mealAnalyzer,
          diet: profile?.diet,
          language: profile?.language,
          onMealLogged: widget.nudgeService == null
              ? null
              : (meal) => widget.nudgeService!.onMealLogged(meal.loggedAt.toLocal()),
        ),
      ));
      return;
    }

    // Plan cards that live on Home open as a sheet with today's numbers.
    if (id == FeatureId.nextStepTargets || id == FeatureId.effortTarget || id == FeatureId.targetBedtime) {
      DayPlan? plan;
      try {
        plan = (await widget.readoutService.today()).plan;
      } catch (_) {
        // No readout yet: the sheet explains it fills in with data.
      }
      if (!mounted) return;
      final nudges = widget.nudgeService;
      bool? evening;
      try {
        evening = await nudges?.eveningRemindersOn();
      } catch (_) {}
      WakeAlarmSettings? wake;
      try {
        wake = await nudges?.wakeSettings();
      } catch (_) {}
      if (!mounted) return;
      await showPlanSheet(
        context,
        id: id,
        plan: plan,
        onOpenWalks: () => _openFeature(FeatureId.beginnerWalkPlan),
        eveningReminders: evening,
        onEveningReminders: nudges == null
            ? null
            : (on) => nudges.setEveningReminders(on, bed: plan?.bedtime?.bedtime),
        wakeAlarm: wake,
        onWakeAlarm: nudges?.saveWakeSettings,
      );
      return;
    }

    // Anything else lives on Home.
    Navigator.of(context).popUntil((route) => route.isFirst);
    _onDestinationSelected(_homeTab);
  }

  Future<void> _editAnswers() async {
    final profiles = widget.profileService;
    if (profiles == null) return;
    final current = await profiles.loadProfile() ?? const UserProfile();
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (routeContext) => OnboardingScreen(
        initial: current,
        onDone: (profile) async {
          await profiles.saveProfile(profile);
          if (routeContext.mounted) Navigator.of(routeContext).pop();
        },
      ),
    ));
    // Featured cards and the greeting depend on the answers: refresh.
    await _loadName();
    _todayRefresh.value++;
  }

  Future<void> _openPrivacy() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => PrivacyAccountScreen(
        privacy: _privacy,
        coach: _coach,
        foodLog: _foodLog,
        onLocalDataDeleted: () {
          Navigator.of(context).popUntil((r) => r.isFirst);
          widget.onLocalDataDeleted?.call();
        },
      ),
    ));
  }

  void _openExplore() {
    final profiles = widget.profileService;
    if (profiles == null) return;
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => ExploreScreen(
        profileService: profiles,
        onOpen: _openFeature,
        onEditAnswers: _editAnswers,
      ),
    ));
  }

  // ---- sheets ------------------------------------------------------------

  /// The "+" button: four quick actions as tiles.
  Future<void> _openQuickLog() async {
    final picked = await showModalBottomSheet<FeatureId>(
      context: context,
      showDragHandle: true,
      // Six tiles are taller than the default half-height sheet.
      isScrollControlled: true,
      backgroundColor: HuxColors.bg,
      builder: (c) {
        Widget tile(FeatureId id, Hux3D object, Color color, String title, String sub) => Expanded(
              child: Semantics(
                button: true,
                label: '$title. $sub',
                excludeSemantics: true,
                child: Material(
                  color: Color.alphaBlend(color.withValues(alpha: 0.13), HuxColors.card),
                  borderRadius: BorderRadius.circular(22),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => Navigator.pop(c, id),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 12, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Hux3DObject(object, color: color, size: 52),
                          const SizedBox(height: 6),
                          Text(title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: huxInk)),
                          const SizedBox(height: 2),
                          Text(sub,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 14, color: huxMuted)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(HuxSpacing.lg, 0, HuxSpacing.lg, HuxSpacing.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 12),
                  child: Text('Add', style: huxSora(textStyle: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: huxInk))),
                ),
                Row(
                  children: [
                    tile(FeatureId.proteinGap, Hux3D.bowl, HuxColors.ringFood, 'Meal', 'Snap or type'),
                    const SizedBox(width: 10),
                    tile(FeatureId.indianJournal, Hux3D.book, const Color(0xFFB08800), 'Journal',
                        'Chai, late dinner…'),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    tile(FeatureId.beginnerWalkPlan, Hux3D.shoe, HuxColors.ringSteps, 'Walk',
                        'Guided, with voice'),
                    const SizedBox(width: 10),
                    tile(FeatureId.aiCoach, Hux3D.bubble, HuxColors.accentPink, 'Ask coach',
                        'Sleep, energy, food'),
                  ],
                ),
                if (widget.vaultService != null) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      tile(FeatureId.healthRecords, Hux3D.clipboard, HuxColors.accentIndigo,
                          'Records', 'Scan a report'),
                      if (Platform.isIOS) ...[
                        const SizedBox(width: 10),
                        tile(FeatureId.faceCheck, Hux3D.person, HuxColors.accentPurple, 'Face check',
                            '3-second weekly scan'),
                      ],
                    ],
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
    if (picked != null && mounted) await _openFeature(picked);
  }

  /// After travel to a new time zone, re-set medicine reminders (and let
  /// Home re-plan nudges) so they keep their local times.
  Future<void> _replanIfTravelled() async {
    try {
      if (!await LocalNotifier().refreshTimeZone()) return;
      await widget.vaultService?.syncReminders();
      _todayRefresh.value++;
    } catch (_) {}
  }

  /// "Yes, taken" on Home's missed-dose card: ticks the user's own
  /// medicines due at that dose time today.
  Future<void> _tickDose(DoseSlot slot) async {
    final vault = widget.vaultService;
    if (vault == null) return;
    try {
      final now = DateTime.now();
      final due = MedSchedule.today((await vault.load()).of(null).medicines, now)[slot] ?? const [];
      for (final m in due) {
        await vault.setTaken(m, slot, now, true);
      }
    } catch (_) {}
  }

  /// Recovery check-ins from the Progress strip, behind the same lock as
  /// Health Records.
  /// Circles: small groups paired by code (needs sign-in).
  Future<void> _openCircles() async {
    final circles = _circles;
    if (circles == null) return;
    if (circles.backend.myId == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Sign in to use Circles.')));
      return;
    }
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => CirclesScreen(service: circles)));
  }

  /// Bundled 3D exercise clips, read once.
  ClipCatalog? _clipCatalog;

  /// The clip catalog with the user's trainer choice. With [ask], asks
  /// "Man or woman?" once when the user hasn't picked yet.
  Future<ClipChoice> _clipChoice({bool ask = false}) async {
    final catalog = _clipCatalog ??= await ClipCatalog.load();
    if (ask && catalog.length > 0 && await TrainerPrefs.get(widget.store) == null && mounted) {
      final t = await askTrainerOnce(context, catalog);
      if (t != null) await TrainerPrefs.set(widget.store, t);
    }
    return ClipChoice.load(widget.store, catalog: catalog);
  }

  /// A gym split from the Plans shelf (sessions kept on the phone).
  Future<void> _openGym(String splitId) async {
    final split = splitById(splitId);
    if (split == null) return;
    final clips = await _clipChoice(ask: true);
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => GymSplitScreen(
        split: split,
        log: GymLog(widget.store),
        onFinished: (day, result) => _afterGym(split, day, result),
        countWithCamera: _countWithCamera,
        clips: clips,
      ),
    ));
  }

  /// "Coach noticed" dismissed: every reason hides this card now; the
  /// ledger decides what comes next (card_ledger.dart).
  Future<void> _dismissCoachNudge(CoachNudge n, DismissReason reason) async {
    final messenger = ScaffoldMessenger.of(context);
    await CoachNudgeStore(widget.store).hide(n.id);
    await CardLedger(widget.store).dismissed(n.id, reason);
    _todayRefresh.value++;
    if (reason == DismissReason.stop) {
      messenger.showSnackBar(const SnackBar(content: Text('Tips like this are off for 30 days.')));
    }
  }

  /// Home-screen widget: Charge and today's session (never health records).
  Future<void> _publishWidget(HuxCharge? charge) async {
    try {
      final now = DateTime.now();
      final training = await TrainingContext.load(gym: GymLog(widget.store), plans: _plans);
      final verdict = TodayPlanner.build(
        charge: charge,
        training: training,
        now: now,
        useCharge: await VerdictPrefs.useCharge(widget.store),
      );
      await HomeWidgetBridge.publish(WidgetSnapshot.from(
        charge: charge,
        verdict: verdict,
        demo: widget.dataSource == RingDataSource.mock,
        now: now,
      ));
    } catch (_) {
      // The widget is a bonus.
    }
  }

  /// After a saved gym session: tell Circles, and leave tomorrow's note.
  void _afterGym(GymSplit split, GymDay day, ({int sets, int bests}) result) {
    _circles?.shareActivity(day.name.replaceAll(' (light)', ''));
    final note = TodayPlanner.afterSession(
      done: day.name,
      sets: result.sets,
      bests: result.bests,
      next: GymLog.nextDay(split, day.id).name,
    );
    widget.nudgeService?.scheduleCoachNote(title: note.title, body: note.body);
    _todayRefresh.value++;
    _publishWidget(_charge);
  }

  /// Today's verdict → its session (light when Charge is low).
  Future<void> _startToday(TodaySession s) async {
    switch (s.kind) {
      case TodayKind.gym:
        final split = splitById(s.splitId ?? '');
        final day = split?.days.where((d) => d.id == s.dayId).firstOrNull;
        if (split == null || day == null) return;
        final clips = await _clipChoice(ask: true);
        if (!mounted) return;
        final result = await Navigator.of(context).push(MaterialPageRoute<({int sets, int bests})>(
          builder: (_) => GymSessionScreen(
            split: split,
            day: s.light ? TodayPlanner.lighter(day) : day,
            log: GymLog(widget.store),
            light: s.light,
            countWithCamera: _countWithCamera,
            clips: clips,
          ),
        ));
        if (result != null) _afterGym(split, day, result);
      case TodayKind.walkPlan:
        if (s.planId != null && s.sessionIndex != null) {
          await _playSession(s.planId!, s.sessionIndex!);
        } else if (s.planId != null) {
          await _openPlan(s.planId!);
        }
        _todayRefresh.value++;
      case TodayKind.easyWalk:
        await _openFeature(FeatureId.beginnerWalkPlan);
      case TodayKind.startSomething:
        _onDestinationSelected(_plansTab);
      case TodayKind.done:
        break;
    }
  }

  /// One session straight from Today (a repeated running week).
  Future<void> _playSession(String planId, int index) async {
    final plan = planById(planId);
    if (plan == null || index < 0 || index >= plan.sessions.length) return;
    final profile = await widget.profileService?.loadProfile();
    final clips = await _clipChoice(ask: homePlanIds.contains(planId));
    if (!mounted) return;
    final finished = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => SessionPlayerScreen(
        plan: plan,
        session: plan.sessions[index],
        language: CueLanguageTts.fromProfile(profile?.language),
        speaker: TtsSpeaker(),
        gps: runPlanIds.contains(planId) ? const PhoneGps() : null,
        runLog: runPlanIds.contains(planId) ? RunLog(widget.store) : null,
        clips: clips,
      ),
    ));
    if (finished != true) return;
    await _plans.markDone(planId, index);
    if (!stretchAfterPlanIds.contains(planId)) return;
    if (mounted) await offerRunnersStretch(context, planId: planId, store: widget.store, clips: clips);
  }

  /// One guided plan straight from a Plans shelf.
  Future<void> _openPlan(String planId) async {
    final plan = planById(planId);
    if (plan == null) return;
    final profile = await widget.profileService?.loadProfile();
    final clips = await _clipChoice(ask: homePlanIds.contains(planId));
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => PlanDetailScreen(
        plan: plan,
        progress: _plans,
        language: CueLanguageTts.fromProfile(profile?.language),
        speakerFactory: TtsSpeaker.new,
        clips: clips,
      ),
    ));
  }

  /// Mind tools from the Plans shelf.
  Future<void> _openMind(String id) async {
    switch (id) {
      case 'breathing':
        await _openBreathing();
      case 'wisdom':
        final c = _charge;
        final low = c != null && (c.level == ChargeLevel.low || c.level == ChargeLevel.veryLow || c.shortSleep);
        await Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => WisdomScreen(
            log: WisdomLog(widget.store),
            lowDay: low,
            onBreathe: _openBreathing,
            onWindDown: () => _openPlan('wind_down_10'),
            onPlans: () async {
              // Today's session lives on Today.
              Navigator.of(context).popUntil((r) => r.isFirst);
              _onDestinationSelected(0);
            },
          ),
        ));
    }
  }

  /// Camera reps from Home workouts.
  Future<void> _openReps(String exercise) async {
    final e = RepExercise.values.where((x) => x.name == exercise).firstOrNull;
    if (e == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final r = await _countWithCamera(e);
    if (r != null && mounted) messenger.showSnackBar(SnackBar(content: Text('Done: ${r.summary}.')));
  }

  /// Opens the camera counter, keeps the count in the rep log, returns it.
  Future<RepResult?> _countWithCamera(RepExercise e) async {
    final log = RepLog(widget.store);
    final last = await log.lastBefore(e, DateTime.now());
    final clipId = e.clipId;
    final demo = clipId == null ? null : (await _clipChoice()).of(clipId);
    if (!mounted) return null;
    final r = await Navigator.of(context).push<RepResult>(MaterialPageRoute(
      builder: (_) => RepCameraScreen(exercise: e, speaker: TtsSpeaker(), lastTime: last, demo: demo),
    ));
    if (r != null) await log.add(r);
    return r;
  }

  Future<void> _openBreathing() async {
    await Navigator.of(context).push(MaterialPageRoute<bool>(builder: (_) => const BreathingScreen()));
  }

  Future<void> _openRecovery() async {
    final vault = widget.vaultService;
    if (vault == null) return;
    final consent = await vault.consent();
    if (consent != null && consent.lock && await VaultLock.available() && !await VaultLock.unlock()) return;
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => RecoveryScreen(vault: vault, journeys: _journeys),
    ));
    _progressRefresh.value++;
  }

  /// Data sources: which app sends what. Also opened from source chips.
  /// "Find a free time in my calendar": asks the phone for access when
  /// turned on; stays off if the user says no.
  Future<void> _setCalendar(bool on) async {
    final messenger = ScaffoldMessenger.of(context);
    var allowed = true;
    if (on && widget.dataSource != RingDataSource.mock) {
      allowed = await widget.calendar.ready(ask: true);
    }
    await CalendarPrefs.set(widget.store, on && allowed);
    if (!mounted) return;
    if (on && !allowed) {
      messenger.showSnackBar(const SnackBar(
          content: Text("Calendar access is off. You can allow it in your phone's Settings, then try again.")));
    }
    _todayRefresh.value++;
  }

  /// iPhone reading Apple Health (not demo data).
  bool get _iosHealth => defaultTargetPlatform == TargetPlatform.iOS && widget.dataSource != RingDataSource.mock;

  /// Coach-card types the user stopped (or HUX culled for low use),
  /// with a way to bring each back.
  Future<void> _openTipsOff() async {
    final ledger = CardLedger(widget.store);
    var off = await ledger.off();
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => StatefulBuilder(
        builder: (sheet, setSheet) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Tips you turned off', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Text(
                  off.isEmpty
                      ? 'None. Every kind of tip is on.'
                      : 'HUX also turns a tip off on its own if you rarely use it.',
                  style: const TextStyle(fontSize: 14),
                ),
                const SizedBox(height: 8),
                for (final type in off)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(CardLedger.nameOf(type)),
                    trailing: TextButton(
                      onPressed: () async {
                        await ledger.turnOn(type);
                        final next = await ledger.off();
                        setSheet(() => off = next);
                      },
                      child: const Text('Turn on'),
                    ),
                  ),
                if (off.length > 1)
                  TextButton(
                    onPressed: () async {
                      await ledger.reset();
                      setSheet(() => off = const []);
                    },
                    child: const Text('Turn all back on'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _openSources() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => HealthSourcesScreen(
        store: widget.store,
        onSync: () async {
          await widget.syncService.syncNow();
          _todayRefresh.value++;
        },
      ),
    ));
    _todayRefresh.value++;
  }

  /// Health Records (the encrypted Vault). One way in from the menu, the
  /// + sheet and All features.
  Future<void> _openVault() async {
    final vault = widget.vaultService;
    if (vault == null) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => VaultScreen(
        vault: vault,
        scanner: DeviceDocScanner(),
        structurer: widget.docStructurer,
        journeys: _journeys,
        store: widget.store,
      ),
    ));
  }

  /// The avatar on Home: account, privacy, answers, all features, sign out.
  Future<void> _openMe() async {
    final email = widget.authService?.currentUser?.email;
    // Cycle shows here only for people who use it or asked for it.
    var showCycle = false;
    try {
      showCycle = (await _cycle.load()).settings.enabled ||
          ((await widget.profileService?.loadProfile())?.goals.contains(Goal.cycleHealth) ?? false);
    } catch (_) {}
    if (!mounted) return;
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: HuxColors.bg,
      builder: (c) {
        Widget row(String key, String label, Hux3D object, Color color, {String? detail}) => InkWell(
              onTap: () => Navigator.pop(c, key),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 10, 8),
                child: Row(
                  children: [
                    Hux3DObject(object, color: color, size: 40, animate: false),
                    const SizedBox(width: 10),
                    Expanded(
                        child: Text(label,
                            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: huxInk))),
                    if (detail != null) Text(detail, style: TextStyle(fontSize: 14, color: huxMuted)),
                    const SizedBox(width: 4),
                    Icon(Icons.chevron_right_rounded, color: huxMuted, size: 20),
                  ],
                ),
              ),
            );
        final rows = <Widget>[
          if (widget.nudgeService != null) row('briefing', 'Morning briefing', Hux3D.sun, HuxColors.ringHabit),
          row('reminders', 'Reminder check', Hux3D.clock, HuxColors.ringHabit),
          row('timeline', 'Your day', Hux3D.calendar, HuxColors.accentPink),
          if (widget.vaultService != null)
            row('vault', 'Health Records', Hux3D.clipboard, HuxColors.accentIndigo, detail: 'Encrypted'),
          if (showCycle) row('cycle', 'Cycle', Hux3D.drop, HuxColors.accentPink, detail: 'Private'),
          // Same menu in demo and real mode.
          row('sources', 'Data sources', Hux3D.phone, HuxColors.ringSteps),
          row('workouts', 'Workouts', Hux3D.dumbbell, HuxColors.ringHeart),
          // Debug builds only: Phase 4 face accuracy sessions.
          if (kDebugMode && widget.vaultService != null)
            row('accuracy', 'Face accuracy (debug)', Hux3D.chart, HuxColors.accentIndigo),
          row('tips', 'Tips you turned off', Hux3D.bubble, HuxColors.accentIndigo),
          row('privacy', 'Privacy & account', Hux3D.shield, HuxColors.accentIndigo),
          if (widget.profileService != null) ...[
            row('answers', 'Edit my answers', Hux3D.person, HuxColors.accentPurple),
            row('explore', 'All features', Hux3D.cube, HuxColors.ringSteps),
          ],
        ];
        final name = _firstName ?? 'Your account';
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(HuxSpacing.lg, 0, HuxSpacing.lg, HuxSpacing.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 56,
                      height: 56,
                      alignment: Alignment.center,
                      decoration: const BoxDecoration(color: huxNight, shape: BoxShape.circle),
                      child: Text(name[0].toUpperCase(),
                          style: huxSora(textStyle: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: Colors.white))),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: huxSora(textStyle: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: huxInk))),
                          if (email != null)
                            Text(email,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 14, color: huxMuted)),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                HuxTile(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const HuxTileLabel('Appearance'),
                      const SizedBox(height: 8),
                      SegmentedButton<HuxThemeChoice>(
                        showSelectedIcon: false,
                        segments: [
                          for (final t in HuxThemeChoice.values)
                            ButtonSegment(
                              value: t,
                              label: Text(t.label),
                              icon: Icon(switch (t) {
                                HuxThemeChoice.auto => Icons.brightness_auto_rounded,
                                HuxThemeChoice.light => Icons.light_mode_rounded,
                                HuxThemeChoice.dark => Icons.dark_mode_rounded,
                              }, size: 18),
                            ),
                        ],
                        selected: {HuxThemeController.instance.choice},
                        onSelectionChanged: (s) {
                          Navigator.pop(c);
                          HuxThemeController.instance.setChoice(s.first);
                        },
                      ),
                      const SizedBox(height: 6),
                      Text('Auto: light by day, dark from 7 PM to 6 AM.',
                          style: TextStyle(fontSize: 13, color: huxMuted)),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                HuxTile(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      for (var i = 0; i < rows.length; i++) ...[
                        if (i > 0) Divider(height: 1, indent: 62, endIndent: 16, color: HuxColors.hairline),
                        rows[i],
                      ],
                    ],
                  ),
                ),
                if (widget.authService != null) ...[
                  const SizedBox(height: 12),
                  HuxTile(
                    padding: EdgeInsets.zero,
                    child: InkWell(
                      onTap: () => Navigator.pop(c, 'signout'),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(vertical: 15),
                        child: Text('Sign out',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: HuxColors.rundown)),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
    if (!mounted) return;
    switch (action) {
      case 'briefing':
        await Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => BriefingScreen(
            nudges: widget.nudgeService!,
            // iPhone with Apple Health: send it when the night lands.
            arrivalNote: _iosHealth ? HealthKitChanges.arrivalNote : null,
            setArrivalNote: _iosHealth ? HealthKitChanges.setArrivalNote : null,
          ),
        ));
      case 'vault':
        await _openVault();
      case 'cycle':
        await _openCycle();
      case 'reminders':
        await Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => ReminderHealthScreen(store: widget.store, notifier: LocalNotifier()),
        ));
      case 'sources':
        await _openSources();
      case 'tips':
        await _openTipsOff();
      case 'accuracy':
        final vault = widget.vaultService;
        if (!kDebugMode || vault == null) return;
        await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => AccuracySessionScreen(vault: vault)));
      case 'workouts':
        final catalog = _clipCatalog ??= await ClipCatalog.load();
        if (!mounted) return;
        await Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => WorkoutSettingsScreen(store: widget.store, catalog: catalog),
        ));
      case 'timeline':
        await Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => TimelineScreen(
            loader: TimelineLoader(store: widget.store, food: _foodLog, journal: _journal),
          ),
        ));
      case 'privacy':
        await _openPrivacy();
      case 'answers':
        await _editAnswers();
      case 'explore':
        _openExplore();
      case 'signout':
        try {
          await widget.authService?.signOut();
        } catch (e) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasProfiles = widget.profileService != null;
    return Scaffold(
      // Content scrolls behind the floating nav bar; each tab's scrollable
      // adds HuxGlass.navClearance of bottom padding.
      extendBody: true,
      backgroundColor: Colors.transparent,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const HuxBackground(),
          SafeArea(
            bottom: false,
            child: Column(
              children: [
                // Only demo / unofficial-ring builds show a source strip.
                if (widget.dataSource != RingDataSource.health) _SourceBanner(source: widget.dataSource),
                Expanded(
                  child: IndexedStack(
                    index: _index,
                    children: [
                      for (final (i, tab) in [
                      TodayScreen(
                        store: widget.store,
                        syncService: widget.syncService,
                        readoutService: widget.readoutService,
                        modeService: widget.modeService,
                        refreshSignal: _todayRefresh,
                        profileService: widget.profileService,
                        onOpenFeature: hasProfiles ? _openFeature : null,
                        onSeeAllFeatures: hasProfiles ? _openExplore : null,
                        greetingName: _firstName,
                        onOpenProfile: _openMe,
                        onAsk: () => _onDestinationSelected(_coachTab),
                        extrasLoader: _homeExtras.load,
                        autoSync: widget.autoSync,
                        onOpenJourney: _openJourneyToday,
                        onOpenCycle: _openCycle,
                        morningCheckIn: widget.autoSync, // on in the app, off in widget tests
                        onReadout: _onReadout,
                        onCoachNudge: (n) {
                          CardLedger(widget.store).accepted(n.id);
                          _coachDraft.value = CoachDraft(n.topic, n.prompt);
                          _onDestinationSelected(_coachTab);
                        },
                        onUsedCoachNudge: (n) => CardLedger(widget.store).accepted(n.id),
                        onHideCoachNudge: _dismissCoachNudge,
                        onTickMissedDose: widget.vaultService == null ? null : _tickDose,
                        onOpenSources: _openSources,
                        onStartToday: _startToday,
                        onVerdictUseCharge: (on) async {
                          await VerdictPrefs.setUseCharge(widget.store, on);
                          _todayRefresh.value++;
                          _publishWidget(_charge);
                        },
                        onVerdictUseCalendar: _setCalendar,
                      ),
                      CoachScreen(
                        coach: _coach,
                        embedded: true,
                        refreshSignal: _coachRefresh,
                        onNotNow: () => _onDestinationSelected(0),
                        draft: _coachDraft,
                      ),
                      PlansHub(
                        onOpenFeature: _openFeature,
                        onOpenModes: _openModes,
                        onOpenJourneys: _openJourneys,
                        onOpenPlan: _openPlan,
                        onOpenGym: _openGym,
                        onOpenMind: _openMind,
                        onOpenReps: _openReps,
                        onOpenCircles: _circles == null ? null : _openCircles,
                        onOpenRecovery: widget.vaultService == null ? null : _openRecovery,
                        faceCheck: Platform.isIOS,
                        onSeeAll: hasProfiles ? _openExplore : null,
                      ),
                      ProgressHub(
                        store: widget.store,
                        storyService: widget.storyService,
                        progress: _progress,
                        section: _progressSection,
                        refreshSignal: _progressRefresh,
                        vault: widget.vaultService,
                        onOpenRecovery: _openRecovery,
                        onOpenFaceCheck: () async {
                          await _openFeature(FeatureId.faceCheck);
                          _progressRefresh.value++;
                        },
                      ),
                      ].indexed)
                        // Hidden tabs keep their state but stop animating
                        // (spinners, typing dots) — saves battery and
                        // lets widget tests settle.
                        TickerMode(enabled: i == _index, child: tab),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: HuxPillNavBar(
        index: _index,
        onSelect: _onDestinationSelected,
        onPlus: _openQuickLog,
        items: const [
          HuxNavItem(Icons.home_outlined, Icons.home_rounded, 'Home'),
          HuxNavItem(Icons.chat_bubble_outline_rounded, Icons.chat_bubble_rounded, 'Coach'),
          HuxNavItem(Icons.event_note_outlined, Icons.event_note_rounded, 'Plans'),
          HuxNavItem(Icons.insights_outlined, Icons.insights_rounded, 'Progress'),
        ],
      ),
    );
  }
}

/// Unmissable — screenshots of this build must never be mistaken for
/// real ring data, on any tab. Text and color both follow [source]
/// truthfully: mock stays the original amber "DEMO" banner; the
/// health-app source shows no banner in v1 (see AppShell).
class _SourceBanner extends StatelessWidget {
  final RingDataSource source;

  const _SourceBanner({required this.source});

  Color get _background => switch (source) {
        RingDataSource.mock => HuxColors.demoAmber,
        RingDataSource.health => HuxColors.devBlueGrey,
      };

  // Amber is light: dark ink. Blue-grey and purple are dark: white text.
  Color get _foreground => switch (source) {
        RingDataSource.mock => HuxColors.ink,
        RingDataSource.health => HuxColors.onVivid,
      };

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: _background,
      padding: const EdgeInsets.symmetric(vertical: HuxSpacing.xs, horizontal: HuxSpacing.lg),
      child: Text(
        source.bannerText,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700, color: _foreground),
      ),
    );
  }
}
