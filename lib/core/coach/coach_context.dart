/// What the coach is told about you: a SMALL summary of numbers and
/// labels — never your name, email, raw readings, timestamps or
/// location. The user sees exactly this list ("What HUX shares") before
/// agreeing, and can turn sharing off at any time.
library;

import '../checkin/sleep_checkin.dart';
import '../cycle/cycle_service.dart';
import '../meaning/day_plan.dart';
import '../meaning/profile_tuning.dart';
import '../meaning/sleep_debt.dart';
import '../food/calorie_budget_service.dart';
import '../water/water_log.dart';
import 'coach_notes.dart';
import '../food/food_log_service.dart';
import '../meaning/readout_service.dart';
import '../profile/profile_service.dart';
import '../profile/user_profile.dart';
import '../progress/progress_service.dart';
import '../storage/health_store.dart';
import '../trends/night_row.dart';

class CoachContext {
  final List<String> goals;
  final String? audience;
  final String? dayType;
  final String? diet;
  final String? fasting;
  final CoachStyle? style;
  final AppLanguage? language;

  /// "morning" / "afternoon" / "evening" / "night" — so advice fits the hour.
  final String partOfDay;

  final int? charge;
  final String? chargeLabel;
  final String? effort;
  final int? stepsToday;
  final int? stepGoal;
  final String? targetBedtime;
  final int? lastNightSleepMin;
  final int? usualSleepMin;
  final int? streakDays;
  final int? moveDaysThisWeek;
  final int? proteinTodayG;
  final int? proteinGoalG;

  /// ONE word ("Luteal"), only if the user turned it on in Cycle.
  final String? cyclePhase;

  /// The phone's clock ("21:33") and day ("Fri"), so advice fits the hour.
  final String? localTime;
  final String? weekday;

  /// Meals logged today, and minutes since the last one.
  final int? mealsToday;
  final int? lastMealMinAgo;

  /// True when last night's sleep looked impossible (e.g. two apps
  /// writing the same night); the sleep numbers are then left out.
  final bool sleepDataOdd;

  /// Last 7 nights' shortfall vs need, in minutes (null = too few nights).
  final int? sleepDebtMin;

  /// Calorie target (only when the user set one up) and kcal logged today.
  final int? kcalTarget;
  final int? kcalToday;

  /// Water glasses (250 ml) logged today; null when none logged.
  final int? waterGlasses;

  /// Lines the user asked the coach to keep in mind (Coach notes).
  final List<String> notes;

  /// Short Health Vault summary, only when the user allowed it there.
  final List<String> health;

  const CoachContext({
    this.goals = const [],
    this.audience,
    this.dayType,
    this.diet,
    this.fasting,
    this.style,
    this.language,
    required this.partOfDay,
    this.charge,
    this.chargeLabel,
    this.effort,
    this.stepsToday,
    this.stepGoal,
    this.targetBedtime,
    this.lastNightSleepMin,
    this.usualSleepMin,
    this.streakDays,
    this.moveDaysThisWeek,
    this.proteinTodayG,
    this.proteinGoalG,
    this.cyclePhase,
    this.localTime,
    this.weekday,
    this.mealsToday,
    this.lastMealMinAgo,
    this.sleepDataOdd = false,
    this.sleepDebtMin,
    this.kcalTarget,
    this.kcalToday,
    this.waterGlasses,
    this.notes = const [],
    this.health = const [],
  });

  /// Sent to the backend. Only filled fields; flat and small.
  Map<String, Object?> toJson() {
    final m = <String, Object?>{
      'partOfDay': partOfDay,
      if (goals.isNotEmpty) 'goals': goals,
      'audience': audience,
      'dayType': dayType,
      'diet': diet,
      'fasting': fasting,
      'charge': charge,
      'chargeLabel': chargeLabel,
      'effortToday': effort,
      'stepsToday': stepsToday,
      'stepGoal': stepGoal,
      'targetBedtime': targetBedtime,
      'lastNightSleepMin': lastNightSleepMin,
      'usualSleepMin': usualSleepMin,
      'streakDays': streakDays,
      'moveDaysThisWeek': moveDaysThisWeek,
      'proteinTodayG': proteinTodayG,
      'proteinGoalG': proteinGoalG,
      'cyclePhase': cyclePhase,
      'localTime': localTime,
      'weekday': weekday,
      'mealsToday': mealsToday,
      'lastMealMinAgo': lastMealMinAgo,
      if (sleepDataOdd) 'sleepDataOdd': true,
      'sleepDebtMin': sleepDebtMin,
      if (kcalTarget != null) 'kcalTarget': kcalTarget,
      if (kcalTarget != null) 'kcalToday': kcalToday,
      if (waterGlasses != null) 'waterGlasses': waterGlasses,
      if (notes.isNotEmpty) 'notes': notes,
      if (health.isNotEmpty) 'health': health,
    };
    m.removeWhere((_, v) => v == null);
    return m;
  }

  /// Plain lines for the "What HUX shares" panel — same facts as [toJson].
  List<String> preview() {
    String hm(int m) => '${m ~/ 60}h ${(m % 60).toString().padLeft(2, '0')}m';
    return [
      if (goals.isNotEmpty) 'Goals: ${goals.join(', ')}',
      if (audience != null) 'For: $audience',
      if (dayType != null) 'Your day: $dayType',
      if (diet != null) 'Diet: $diet',
      if (fasting != null) 'Fasting: $fasting',
      if (charge != null) 'HUX Charge: $charge${chargeLabel != null ? ' ($chargeLabel)' : ''}',
      if (effort != null) "Today's effort: $effort",
      if (stepsToday != null) 'Steps today: $stepsToday${stepGoal != null ? ' of $stepGoal' : ''}',
      if (targetBedtime != null) 'Target bedtime: $targetBedtime',
      if (lastNightSleepMin != null) 'Last night: ${hm(lastNightSleepMin!)} sleep',
      if (usualSleepMin != null) 'Usual sleep: ${hm(usualSleepMin!)}',
      if (streakDays != null) 'Streak: $streakDays days',
      if (moveDaysThisWeek != null) 'Move days this week: $moveDaysThisWeek',
      if (proteinTodayG != null) 'Protein today: $proteinTodayG g${proteinGoalG != null ? ' of $proteinGoalG g' : ''}',
      if (cyclePhase != null) 'Cycle phase: $cyclePhase',
      if (mealsToday != null) 'Meals logged today: $mealsToday',
      if (sleepDataOdd) 'Sleep data: looked wrong, not shared',
      if (kcalTarget != null) 'Calories today: ${kcalToday ?? 0} of $kcalTarget kcal',
      if (waterGlasses != null) 'Water today: $waterGlasses glasses',
      if (sleepDebtMin != null) 'Sleep debt this week: ${hm(sleepDebtMin!)}',
      for (final n in notes) 'You told the coach: $n',
      for (final h in health) 'From your Health Records: $h',
      'Time: ${localTime ?? partOfDay}${weekday != null ? ', $weekday' : ''}',
    ];
  }

  static String partOfDayFor(int hour) => hour < 5
      ? 'night'
      : hour < 12
          ? 'morning'
          : hour < 17
              ? 'afternoon'
              : hour < 22
                  ? 'evening'
                  : 'night';
}

/// Gathers [CoachContext] from the app's own services. Each part is
/// optional: if one fails (no data yet), the rest still go.
class CoachContextLoader {
  final HealthStore store;
  final ReadoutService? readouts;
  final ProfileService? profiles;
  final CycleService? cycle;

  /// Health Vault lines (empty unless the user allowed the coach to see them).
  final Future<List<String>> Function()? health;
  final DateTime Function() now;

  CoachContextLoader({required this.store, this.readouts, this.profiles, this.cycle, this.health, DateTime Function()? now})
      : now = now ?? DateTime.now;

  Future<CoachContext> load() async {
    final at = now();
    UserProfile? p;
    try {
      p = await profiles?.loadProfile();
    } catch (_) {
      // No profile: coach still works with general advice.
    }

    int? charge, stepsToday, stepGoal;
    String? chargeLabel, effort, bedtime;
    try {
      final r = await readouts?.today(now: at);
      charge = r?.charge?.value;
      chargeLabel = r?.charge?.label;
      effort = r?.plan?.effort?.label;
      stepsToday = r?.plan?.steps?.today;
      stepGoal = r?.plan?.steps?.target;
      final b = r?.plan?.bedtime?.bedtime.toLocal();
      if (b != null) bedtime = _clock(b.hour, b.minute);
    } catch (_) {
      // No readout yet (new user): skip these fields.
    }

    int? lastNight, usual, debt;
    var odd = false;
    try {
      final utc = at.toUtc();
      final sessions = await SleepCheckInService.nightsBetween(store, utc.subtract(const Duration(days: 8)), utc);
      final byNight = <DateTime, int>{};
      for (final s in sessions) {
        final k = nightKeyFor(s.bedtime);
        final m = s.totalSleep.inMinutes;
        if (m > (byNight[k] ?? -1)) byNight[k] = m;
      }
      // A night under 1 h or over 14 h is almost always bad data
      // (duplicate sources); never let the coach praise or use it.
      bool plausible(int m) => m >= 60 && m <= 14 * 60;
      if (byNight.isNotEmpty) {
        final keys = byNight.keys.toList()..sort();
        final last = byNight[keys.last]!;
        if (plausible(last)) {
          lastNight = last;
        } else {
          odd = true;
        }
        final v = byNight.values.where(plausible).toList()..sort();
        if (v.length >= 3) usual = v[v.length ~/ 2];
        if (usual != null) {
          debt = SleepDebt.of([for (final k in keys) byNight[k]],
                  need: DayPlanner.needFor(Duration(minutes: usual), minimum: ProfileTuning.of(p).minSleep))
              ?.minutes;
        }
      }
    } catch (_) {
      // Sleep is optional context.
    }

    int? streak, moveDays;
    try {
      final s = await ProgressService(store, now: () => at).streaks();
      streak = s.current;
      moveDays = s.moveDaysThisWeek;
    } catch (_) {
      // Streak is optional context.
    }

    int? protein, proteinGoal, meals, lastMealAgo, kcal, kcalTarget;
    try {
      final food = FoodLogService(store);
      final today = await food.mealsFor(at);
      meals = today.length;
      final total = today.isEmpty ? null : await food.totalFor(at);
      protein = total?.proteinG.round() ?? 0;
      kcal = total?.kcal.round() ?? 0;
      if (today.isNotEmpty) {
        final last = today.map((m) => m.loggedAt).reduce((a, b) => a.isAfter(b) ? a : b);
        final ago = at.difference(last).inMinutes;
        if (ago >= 0) lastMealAgo = ago;
      }
      proteinGoal = (await food.proteinGoal()).round();
      kcalTarget = (await CalorieBudgetService(store).target())?.kcal;
    } catch (_) {
      // Food is optional context.
    }

    int? water;
    try {
      final g = await WaterLog(store, now: () => at).today();
      if (g > 0) water = g;
    } catch (_) {
      // Optional.
    }

    String? phase;
    try {
      phase = await cycle?.coachPhase();
    } catch (_) {
      // Optional, and off unless the user allowed it.
    }

    return CoachContext(
      goals: [for (final g in p?.goals ?? const <Goal>[]) g.label],
      audience: p?.audience?.label,
      dayType: p?.dayType?.label,
      diet: p?.diet?.label,
      fasting: p?.fasting == null || p!.fasting == FastingHabit.none ? null : p.fasting!.label,
      style: p?.coachStyle,
      language: p?.language,
      partOfDay: CoachContext.partOfDayFor(at.toLocal().hour),
      charge: charge,
      chargeLabel: chargeLabel,
      effort: effort,
      stepsToday: stepsToday,
      stepGoal: stepGoal,
      targetBedtime: bedtime,
      lastNightSleepMin: lastNight,
      usualSleepMin: usual,
      streakDays: streak,
      moveDaysThisWeek: moveDays,
      proteinTodayG: protein,
      proteinGoalG: proteinGoal,
      cyclePhase: phase,
      localTime: '${at.toLocal().hour.toString().padLeft(2, '0')}:${at.toLocal().minute.toString().padLeft(2, '0')}',
      weekday: const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][at.toLocal().weekday - 1],
      mealsToday: meals,
      lastMealMinAgo: lastMealAgo,
      sleepDataOdd: odd,
      sleepDebtMin: debt,
      kcalTarget: kcalTarget,
      waterGlasses: water,
      kcalToday: kcalTarget == null ? null : kcal,
      notes: await _notes(),
      health: await _health(),
    );
  }

  Future<List<String>> _health() async {
    try {
      return await health?.call() ?? const [];
    } catch (_) {
      return const [];
    }
  }

  Future<List<String>> _notes() async {
    try {
      return await CoachNotes(store).all();
    } catch (_) {
      return const [];
    }
  }

  static String _clock(int h, int m) {
    final hh = h % 12 == 0 ? 12 : h % 12;
    return '$hh:${m.toString().padLeft(2, '0')} ${h < 12 ? 'AM' : 'PM'}';
  }
}
