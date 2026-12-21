/// Everything the richer Home needs beyond the daily readout: a timed
/// agenda, today's food totals, and 7-day sleep/steps mini trends.
/// Every source is optional — if one fails or isn't set up, the rest
/// still show (Home must never break because, say, the weather is down).
library;

import '../checkin/sleep_checkin.dart';
import '../calendar/free_busy.dart';
import '../coach/card_ledger.dart';
import '../modes/mode.dart';
import '../coach/coach_nudges.dart';
import '../ring/health_sources.dart';
import '../ring/value_source.dart';
import '../gym/gym_log.dart';
import '../plans/today_verdict.dart';
import '../environment/environment_service.dart';
import '../environment/india_aqi.dart';
import '../environment/outlook.dart';
import '../food/food_log_service.dart';
import '../journal/journal.dart';
import '../cycle/cycle_service.dart';
import '../journeys/journey_service.dart';
import '../journeys/workout_log.dart';
import '../water/water_log.dart';
import 'home_insights.dart';
import '../meaning/day_plan.dart';
import '../meaning/profile_tuning.dart';
import '../meaning/sleep_debt.dart';
import '../meaning/step_target.dart';
import '../profile/profile_service.dart';
import '../nudges/nudge_planner.dart';
import '../nudges/nudge_service.dart';
import '../plans/plan_progress.dart';
import '../profile/feature_catalog.dart';
import '../storage/health_store.dart';
import '../vault/med_schedule.dart';
import '../vault/vault_models.dart';
import '../vault/vault_service.dart';
import '../trends/night_row.dart';

enum AgendaKind { air, walk, plan, journal, medicine }

/// A dose time that passed (30+ min ago) with its medicines not ticked.
/// No names: Home only says "Morning medicines".
class MissedDose {
  final DoseSlot slot;
  final int count;
  final String time;
  const MissedDose(this.slot, this.count, this.time);
}

class AgendaEntry {
  /// Minutes since local midnight (for ordering and "past" styling).
  final int minuteOfDay;
  final String time;
  final AgendaKind kind;
  final String title;
  final String? detail;
  final bool done;

  /// What a tap opens.
  final FeatureId? feature;

  const AgendaEntry({
    required this.minuteOfDay,
    required this.time,
    required this.kind,
    required this.title,
    this.detail,
    this.done = false,
    this.feature,
  });
}

class FoodToday {
  final int meals;
  final double kcal;
  final double proteinG;
  final double carbsG;
  final double fatG;
  final double proteinGoalG;

  const FoodToday({
    required this.meals,
    required this.kcal,
    required this.proteinG,
    required this.carbsG,
    required this.fatG,
    required this.proteinGoalG,
  });
}

class HomeExtras {
  final List<AgendaEntry> agenda;
  final FoodToday? food;

  /// Last 7 nights' sleep in minutes, oldest first (null = no data).
  final List<int?> sleep7;

  /// Last 7 days' steps including today, oldest first.
  final List<int?> steps7;

  /// The active journey's ONE line for Home (null = none running).
  final JourneyHomeSummary? journey;

  /// Cycle's ONE line for Home (null = off or hidden).
  final CycleHomeSummary? cycle;

  /// Shapes for the UI 2.0 Home: sleep windows, resting HR, steps by
  /// hour, and the Why factors.
  final HomeInsights insights;

  /// "Coach noticed": one pattern from the user's history (null = none).
  final CoachNudge? coachNudge;

  /// Last 7 nights' shortfall vs your need (null = fewer than 3 nights).
  final SleepDebt? sleepDebt;

  /// Today's walking distance in metres (null = no app sends it).
  final double? distanceTodayM;

  /// Water glasses today and the goal (null = Home has no water tile).
  final WaterToday? water;

  /// The latest missed dose time today, for "Did you take…?" on Home.
  final MissedDose? missedDose;

  /// Where each number came from ("From Oura", "Demo data").
  final SourceLabels sources;

  /// The gym split and walk plan the user follows, for Today's verdict.
  final TrainingContext training;

  /// "Adjust plans to my Charge" (the user's switch in Why this?).
  final bool verdictUsesCharge;

  /// "Find a free time in my calendar" (off by default).
  final bool calendarOn;

  /// Heat, air and a fast today, for Today's verdict.
  final TodayConditions conditions;

  /// Today's busy times, only when [calendarOn] and access is granted.
  /// Kept in memory for the verdict; never stored.
  final List<BusyBlock>? busyToday;

  const HomeExtras({
    this.agenda = const [],
    this.food,
    this.sleep7 = const [],
    this.steps7 = const [],
    this.journey,
    this.cycle,
    this.insights = HomeInsights.empty,
    this.coachNudge,
    this.sleepDebt,
    this.distanceTodayM,
    this.water,
    this.missedDose,
    this.sources = SourceLabels.empty,
    this.training = TrainingContext.none,
    this.verdictUsesCharge = true,
    this.calendarOn = false,
    this.busyToday,
    this.conditions = TodayConditions.none,
  });

  static const empty = HomeExtras();
}

class HomeExtrasLoader {
  final HealthStore store;
  final FoodLogService? foodLog;
  final NudgeService? nudges;
  final EnvironmentService? environment;
  final PlanProgressService? plans;
  final JournalService? journal;
  final JourneyService? journeys;
  final CycleService? cycle;

  /// Health Records: today's dose times from confirmed prescriptions.
  final VaultService? vault;

  /// Demo mode: every source chip says "Demo data".
  final bool demo;
  final DateTime Function() now;

  /// The phone's calendar (busy times only). Demo mode uses fixed times.
  final CalendarAccess calendar;

  HomeExtrasLoader({
    required this.store,
    this.foodLog,
    this.nudges,
    this.environment,
    this.plans,
    this.journal,
    this.journeys,
    this.cycle,
    this.vault,
    this.demo = false,
    this.calendar = const NoCalendar(),
    DateTime Function()? now,
  }) : now = now ?? DateTime.now;

  Future<HealthSourceReport> _sourceReport() async {
    try {
      return await HealthSourcesStore(store).load();
    } catch (_) {
      return HealthSourceReport.empty;
    }
  }

  // One weather/air fetch per hour is plenty for Home.
  static ({DateTime at, String city, Outlooks outlooks})? _airCache;

  static String _clock(int minuteOfDay) => TimeOfDayHm(minuteOfDay ~/ 60, minuteOfDay % 60).label;

  Future<HomeExtras> load() async {
    final at = now();
    final agenda = <AgendaEntry>[];
    MissedDose? missed;
    var heat = HeatLevel.none;
    var airPoor = false;
    WalkWindow? bestWalk;
    var rain = RainLevel.none;
    var wetHours = const <int>{};

    // Best time to walk (air & heat), when a city is set.
    try {
      final env = environment;
      final city = await env?.city();
      if (env != null && city != null) {
        final cached = _airCache;
        final Outlooks o;
        if (cached != null && cached.city == city.name && at.difference(cached.at).inMinutes < 60) {
          o = cached.outlooks;
        } else {
          o = await env.outlooks(city);
          _airCache = (at: at, city: city.name, outlooks: o);
        }
        heat = o.today.heat;
        airPoor = o.today.aqiCategory?.moveIndoors ?? false;
        bestWalk = o.today.bestWalk;
        rain = o.today.rain;
        wetHours = o.today.wetHours;
        final walk = o.today.bestWalk;
        if (walk != null) {
          agenda.add(AgendaEntry(
            minuteOfDay: walk.startHour * 60,
            time: _clock(walk.startHour * 60),
            kind: AgendaKind.air,
            title: 'Best time to walk',
            detail: '${walk.label} in ${city.name}',
            feature: FeatureId.airAndHeatAlerts,
          ));
        } else if (o.today.alertWorthy) {
          agenda.add(AgendaEntry(
            minuteOfDay: 7 * 60,
            time: _clock(7 * 60),
            kind: AgendaKind.air,
            title: 'Move workouts indoors today',
            detail: o.today.advice,
            feature: FeatureId.airAndHeatAlerts,
          ));
        }
      }
    } catch (_) {
      // Weather is a bonus; never block Home on it.
    }

    // Walks after lunch and dinner (your reminder times, or suggestions).
    try {
      final s = await nudges?.walkSettings() ?? WalkNudgeSettings.defaults;
      final on = s.enabled;
      final times = on
          ? [for (final n in const NudgePlanner().dailyWalkNudges(s)) (at: n.at, title: n.title)]
          : [
              (at: s.lunch.plusMinutes(20), title: '10-min walk after lunch'),
              (at: s.dinner.plusMinutes(20), title: '10-min walk after dinner'),
            ];
      for (final t in times) {
        agenda.add(AgendaEntry(
          minuteOfDay: t.at.minutesOfDay,
          time: t.at.label,
          kind: AgendaKind.walk,
          title: t.title,
          detail: on ? 'Reminder on' : 'Helps your sugar after meals · tap to set a reminder',
          feature: FeatureId.walkAfterMeal,
        ));
      }
    } catch (_) {
      // Optional.
    }

    // The next session of a plan you've started.
    try {
      final all = await plans?.allProgress() ?? const {};
      for (final p in all.values) {
        final plan = p.plan;
        final next = p.nextIndex;
        if (plan == null || next == null || p.completed.isEmpty) continue;
        final session = plan.sessions[next];
        agenda.add(AgendaEntry(
          minuteOfDay: 18 * 60,
          time: _clock(18 * 60),
          kind: AgendaKind.plan,
          title: '${plan.name}: week ${session.week}, day ${session.day}',
          detail: '${session.minutes} min guided session',
          feature: FeatureId.beginnerWalkPlan,
        ));
        break;
      }
    } catch (_) {
      // Optional.
    }

    // Evening journal.
    try {
      final j = journal;
      if (j != null) {
        final logged = (await j.tagsFor(at)).isNotEmpty;
        agenda.add(AgendaEntry(
          minuteOfDay: 21 * 60 + 30,
          time: _clock(21 * 60 + 30),
          kind: AgendaKind.journal,
          title: logged ? 'Journal done for today' : 'Journal today',
          detail: logged ? null : 'Chai, late dinner, sweets — 10 seconds',
          done: logged,
          feature: FeatureId.indianJournal,
        ));
      }
    } catch (_) {
      // Optional.
    }

    // Medicines due today (the user's own), one entry per dose time. Names
    // stay inside Health Records: Home says "Morning medicines", not which.
    try {
      final v = vault;
      if (v != null && await v.consent() != null) {
        final data = (await v.load()).of(null);
        for (final e in MedSchedule.today(data.medicines, at).entries) {
          final t = MedSchedule.timeFor(e.key, beforeFood: e.value.any((m) => m.food == FoodTiming.before));
          final done = e.value.every((m) => data.isTaken(m, e.key, at));
          final n = e.value.length;
          final nowMin = at.hour * 60 + at.minute;
          if (!done && t.minutesOfDay + 30 <= nowMin && (missed == null || e.key.index > missed.slot.index)) {
            missed = MissedDose(e.key, n, _clock(t.minutesOfDay));
          }
          agenda.add(AgendaEntry(
            minuteOfDay: t.minutesOfDay,
            time: _clock(t.minutesOfDay),
            kind: AgendaKind.medicine,
            title: done ? '${e.key.label} medicines taken' : '${e.key.label} medicines',
            detail: done ? null : '$n to take · tap to tick off',
            done: done,
            feature: FeatureId.medicineReminders,
          ));
        }
      }
    } catch (_) {
      // Optional: a locked-out Vault just shows no medicines.
    }

    agenda.sort((a, b) => a.minuteOfDay.compareTo(b.minuteOfDay));

    // Food today.
    FoodToday? food;
    try {
      final f = foodLog;
      if (f != null) {
        final meals = await f.mealsFor(at);
        final t = await f.totalFor(at);
        food = FoodToday(
          meals: meals.length,
          kcal: t.kcal,
          proteinG: t.proteinG,
          carbsG: t.carbsG,
          fatG: t.fatG,
          proteinGoalG: await f.proteinGoal(),
        );
      }
    } catch (_) {
      // Optional.
    }

    // 7-day mini trends.
    var sleep7 = <int?>[];
    var steps7 = <int?>[];
    try {
      final utc = at.toUtc();
      final today = localDayKey(at);
      final sessions = await SleepCheckInService.nightsBetween(store, utc.subtract(const Duration(days: 9)), utc);
      final byNight = <DateTime, int>{};
      for (final s in sessions) {
        final k = nightKeyFor(s.bedtime);
        final m = s.totalSleep.inMinutes;
        if (m > (byNight[k] ?? -1)) byNight[k] = m;
      }
      // Nights ending this morning: night keys today-7 .. today-1.
      sleep7 = [for (var i = 7; i >= 1; i--) byNight[today.subtract(Duration(days: i))]];

      final snaps = await store.snapshotsBetween(utc.subtract(const Duration(days: 8)), utc.add(const Duration(minutes: 1)));
      final totals = StepTargetCalculator.dailyTotals(snaps);
      steps7 = [for (var i = 6; i >= 0; i--) totals[today.subtract(Duration(days: i))]];
    } catch (_) {
      // Optional.
    }

    JourneyHomeSummary? journey;
    try {
      journey = await journeys?.homeSummary();
    } catch (_) {
      journey = null;
    }

    CycleHomeSummary? cycleLine;
    try {
      cycleLine = await cycle?.homeSummary();
    } catch (_) {
      cycleLine = null;
    }

    var insights = HomeInsights.empty;
    try {
      final utc = at.toUtc();
      final local = at.toLocal();
      final midnight = DateTime(local.year, local.month, local.day).toUtc();
      insights = HomeInsights.compute(
        sessions: await SleepCheckInService.nightsBetween(store, utc.subtract(const Duration(days: 24)), utc),
        todaySnapshots: await store.snapshotsBetween(midnight, utc.add(const Duration(minutes: 1))),
        now: at,
      );
    } catch (_) {
      // Optional: Home falls back to fewer tiles.
    }

    SleepDebt? debt;
    try {
      final known = sleep7.whereType<int>().toList()..sort();
      if (known.isNotEmpty) {
        var tuning = ProfileTuning.standard;
        try {
          tuning = ProfileTuning.of(await ProfileService(store).loadProfile());
        } catch (_) {}
        final usual = Duration(minutes: known[known.length ~/ 2]);
        debt = SleepDebt.of(sleep7, need: DayPlanner.needFor(usual, minimum: tuning.minSleep));
      }
    } catch (_) {
      // Optional.
    }

    CoachNudge? nudge;
    try {
      final f = foodLog;
      nudge = CoachNudges.pick(
        mealsByDay: f == null ? const {} : await f.allMeals(),
        today: localDayKey(at),
        nights7: insights.nights7,
        sleep7: sleep7,
        steps7: steps7,
        proteinGoalG: f == null ? 0 : await f.proteinGoal(),
        hidden: await CoachNudgeStore(store, now: now).hidden(),
      );
      // Daily cap, cooldown, muted and switched-off types (card_ledger.dart).
      final ledger = CardLedger(store, now: now);
      final n = nudge;
      if (n != null) {
        if (await ledger.canShow(n.id)) {
          await ledger.shown(n.id);
        } else {
          nudge = null;
        }
      }
    } catch (_) {
      // Optional.
    }

    WaterToday? water;
    try {
      water = WaterToday(
        glasses: await WaterLog(store, now: now).today(),
        goal: WaterGoal.of(weightKg: await WorkoutLog(store, now: now).latestWeight(), heat: heat),
      );
    } catch (_) {
      // Optional.
    }

    final report = await _sourceReport();
    var training = TrainingContext.none;
    try {
      training = await TrainingContext.load(gym: GymLog(store), plans: plans);
    } catch (_) {
      // Home still shows the rest.
    }
    FastingConfig? fast;
    try {
      final f = await store.loadFastingState();
      if (f != null && f.isActiveOn(at)) fast = f;
    } catch (_) {
      // Optional.
    }
    var calendarOn = false;
    List<BusyBlock>? busy;
    try {
      calendarOn = await CalendarPrefs.on(store);
      if (calendarOn) {
        final cal = demo ? DemoCalendar(now: now) : calendar;
        if (await cal.ready()) {
          final day = DateTime(at.year, at.month, at.day);
          busy = await cal.busy(day, day.add(const Duration(days: 1)));
        }
      }
    } catch (_) {
      // The verdict works without it.
    }
    return HomeExtras(
        calendarOn: calendarOn,
        busyToday: busy,
        conditions: TodayConditions(
            heat: heat, airPoor: airPoor, bestWalk: bestWalk, fast: fast, rain: rain, wetHours: wetHours),
        training: training,
        verdictUsesCharge: await VerdictPrefs.useCharge(store),
        sources: demo ? SourceLabels.demoData : SourceLabels.fromReport(report),
        missedDose: missed,
        water: water,
        coachNudge: nudge,
        sleepDebt: debt,
        distanceTodayM: report.distanceOn(at.toLocal()),
        agenda: agenda,
        food: food,
        sleep7: sleep7,
        steps7: steps7,
        journey: journey,
        cycle: cycleLine,
        insights: insights);
  }
}
