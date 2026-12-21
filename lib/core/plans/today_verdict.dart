/// Today's verdict: one line on how hard to go today and the one session
/// to do, from Charge, last night's sleep and what the user follows (a
/// gym split, a guided walk plan). The plan adapts instead of breaking:
///
///  * Low Charge or a short night → the lighter version (gym: one set
///    fewer per exercise and the last exercise dropped; walks at an easy,
///    talking pace). Very low Charge → an easy walk instead of the gym.
///  * Trained yesterday → today is a walk, not another gym day.
///  * A missed day carries over: the next session in the rotation is
///    still next, never doubled up. Back after a week off → start light.
///
/// Pure Dart. Home shows it (today_screen.dart); the gym runs the light
/// version (gym_session_screen.dart).
library;

import '../calendar/free_busy.dart';
import '../environment/outlook.dart';
import '../modes/mode.dart';
import '../gym/gym_log.dart';
import '../gym/splits.dart';
import '../meaning/charge_confidence.dart';
import '../meaning/hux_charge.dart';
import '../storage/health_store.dart';
import 'plan_library.dart';
import 'plan_models.dart';
import 'plan_progress.dart';

enum TodayKind { gym, walkPlan, easyWalk, startSomething, done }

class TodaySession {
  final TodayKind kind;
  final String title;
  final String detail;

  /// Lighter version of the session.
  final bool light;

  final String? planId;
  final String? splitId;
  final String? dayId;

  /// About how long it takes, for finding a free time in the calendar.
  final int? minutes;

  /// The plan session to run (index into the plan), when it isn't simply
  /// the next one: a running week repeated after a short night.
  final int? sessionIndex;

  /// A running plan (heat, air and pace notes speak of running).
  bool get isRun => planId != null && runPlanIds.contains(planId);

  /// A yoga plan: indoors, so heat and air don't move it.
  bool get isYoga => planId != null && yogaPlanIds.contains(planId);

  /// A home workout (strength, core, cardio): indoors too.
  bool get isHome => planId != null && homePlanIds.contains(planId);

  const TodaySession(this.kind, this.title, this.detail,
      {this.light = false, this.planId, this.splitId, this.dayId, this.minutes, this.sessionIndex});
}

/// One line of "Why this?": what HUX used, its value and where it came from.
class WhyLine {
  final String label;
  final String value;
  final String source;

  const WhyLine(this.label, this.value, this.source);
}

class TodayVerdict {
  final String headline;

  /// Why, in one line ("Charge 38 after a short night").
  final String reason;
  final TodaySession session;

  /// Everything the verdict used, for the Why-this sheet.
  final List<WhyLine> why;

  /// The rule that picked the session, in plain words.
  final String rule;

  /// When the session fits today's calendar (null: calendar off, or no gap).
  final FreeWindow? slot;

  /// One line about the calendar ("Free 6:30–7:15 pm"), or null when off.
  final String? slotNote;

  /// One line about heat, air or a fast ("Hot today: go before 9 AM…").
  final String? conditionNote;

  /// An indoor option when rain, heat or air keep the walk or run from
  /// going outside (Indoor Cardio 15). Offered, never swapped in.
  final TodaySession? indoor;

  const TodayVerdict(this.headline, this.reason, this.session,
      {this.why = const [], this.rule = '', this.slot, this.slotNote, this.conditionNote, this.indoor});
}

/// Weather and fasting for today, when HUX knows them.
class TodayConditions {
  final HeatLevel heat;

  /// Air quality "poor" or worse in the user's city.
  final bool airPoor;

  /// The coolest, cleanest hour to walk, from the forecast.
  final WalkWindow? bestWalk;

  /// A fast that is on today (null when not fasting).
  final FastingConfig? fast;

  /// Rain today, and the hours (6 to 20) likely to be wet.
  final RainLevel rain;
  final Set<int> wetHours;

  const TodayConditions({
    this.heat = HeatLevel.none,
    this.airPoor = false,
    this.bestWalk,
    this.fast,
    this.rain = RainLevel.none,
    this.wetHours = const {},
  });

  static const none = TodayConditions();

  bool get hot => heat != HeatLevel.none;
  bool get veryHot => heat == HeatLevel.heatwave || heat == HeatLevel.severe;

  /// Fasts usually kept without water in the day (Roza, Karwa Chauth).
  bool get noWaterFast => fast?.type == FastType.roza || fast?.type == FastType.karwaChauth;

  String get heatLabel => switch (heat) {
        HeatLevel.none => 'normal',
        HeatLevel.caution => 'hot',
        HeatLevel.heatwave => 'heatwave',
        HeatLevel.severe => 'severe heat',
      };
}

/// The user's switch: "Adjust plans to my Charge" (on by default).
class VerdictPrefs {
  static const key = 'verdict_use_charge';

  const VerdictPrefs._();

  static Future<bool> useCharge(HealthStore store) async {
    try {
      return await store.readSetting(key) != 'no';
    } catch (_) {
      return true;
    }
  }

  static Future<void> setUseCharge(HealthStore store, bool on) => store.writeSetting(key, on ? 'yes' : 'no');
}

/// What the user follows, loaded from the phone.
class TrainingContext {
  final GymSplit? split;
  final GymDay? nextGymDay;
  final DateTime? lastGym;

  final Plan? walkPlan;
  final int? nextWalkIndex;

  const TrainingContext({this.split, this.nextGymDay, this.lastGym, this.walkPlan, this.nextWalkIndex});

  static const none = TrainingContext();

  static Future<TrainingContext> load({required GymLog gym, PlanProgressService? plans}) async {
    final cur = await gym.current();
    final sessions = await gym.sessions();
    Plan? walk;
    int? next;
    if (plans != null) {
      // The plan furthest along that isn't finished.
      final all = await plans.allProgress();
      var best = 0;
      for (final p in all.values) {
        final plan = planById(p.planId);
        if (plan == null || p.completed.isEmpty || p.completed.length >= plan.sessions.length) continue;
        // A wind-down or a desk break is not a training session.
        if (notTodayPlanIds.contains(plan.id)) continue;
        if (p.completed.length > best) {
          best = p.completed.length;
          walk = plan;
          next = List.generate(plan.sessions.length, (i) => i).firstWhere((i) => !p.completed.contains(i));
        }
      }
    }
    return TrainingContext(
      split: cur?.split,
      nextGymDay: cur?.next,
      lastGym: sessions.isEmpty ? null : sessions.last.at,
      walkPlan: walk,
      nextWalkIndex: next,
    );
  }
}

class TodayPlanner {
  const TodayPlanner._();

  /// Days off before the gym day starts light again.
  static const breakDays = 7;

  static int _daysBetween(DateTime a, DateTime b) {
    final x = DateTime(a.year, a.month, a.day), y = DateTime(b.year, b.month, b.day);
    return y.difference(x).inDays;
  }

  static String _level(ChargeLevel? l) => switch (l) {
        ChargeLevel.full => 'full',
        ChargeLevel.good => 'good',
        ChargeLevel.low => 'low',
        ChargeLevel.veryLow => 'very low',
        null => 'learning',
      };

  static String _ago(int d) => d == 0 ? 'today' : d == 1 ? 'yesterday' : '$d days ago';

  /// Gym session length used for the calendar (full and light).
  static const gymMinutes = 45, lightGymMinutes = 35;

  /// [useCharge] false = the user turned off "Adjust plans to my Charge":
  /// the plan runs as written, never lighter or swapped.
  ///
  /// [busy] = today's busy times when the user turned on the calendar
  /// (null = off). It only adds when the session fits; it never changes
  /// which session is picked.
  static TodayVerdict build({
    HuxCharge? charge,
    required TrainingContext training,
    required DateTime now,
    bool useCharge = true,
    List<BusyBlock>? busy,
    TodayConditions conditions = TodayConditions.none,
  }) {
    final level = useCharge ? charge?.level : null;
    final shortSleep = useCharge && (charge?.shortSleep ?? false);
    final fast = conditions.fast;
    // A fast day is always a lighter day, whatever Charge says.
    final easy = level == ChargeLevel.low || level == ChargeLevel.veryLow || shortSleep || fast != null;
    // Karwa Chauth (no food or water all day), or a no-water fast in a
    // heatwave: no gym at all.
    final skipGym = fast?.type == FastType.karwaChauth || (conditions.noWaterFast && conditions.veryHot);
    final rest = level == ChargeLevel.veryLow;

    final headline = switch (level) {
      ChargeLevel.full => shortSleep ? 'Steady day' : 'Good day to push',
      ChargeLevel.good => shortSleep ? 'Go easy today' : 'Steady day',
      ChargeLevel.low => 'Go easy today',
      ChargeLevel.veryLow => 'Rest and recover',
      null => 'Today',
    };
    final value = charge?.value;
    final reason = !useCharge
        ? "Your plan as written: Charge isn't used to change it."
        : value == null
            ? 'Charge fills in once your watch or ring sends a night.'
            : 'Charge $value${shortSleep ? ' after a short night' : ''}.';

    final split = training.split;
    final day = training.nextGymDay;
    final last = training.lastGym;
    final sinceGym = last == null ? null : _daysBetween(last.toLocal(), now);

    final conf = charge?.confidence;
    final inputs = <WhyLine>[
      WhyLine(
        'Charge',
        useCharge ? (value == null ? 'learning' : '$value \u00b7 ${_level(charge?.level)}') : 'not used (your setting)',
        'Last night\'s sleep and heart data from your watch or ring${conf == null ? '' : ' \u00b7 ${conf.label.toLowerCase()}'}',
      ),
      if (conf != null && conf.level != ConfidenceLevel.high && conf.reasons.isNotEmpty)
        WhyLine('Why less sure', conf.reasons.first, 'Charge confidence check'),
      if (shortSleep) const WhyLine('Short night', 'yes', 'Sleep from your watch or ring'),
      if (split != null && day != null) WhyLine('Gym', '${split.name} \u00b7 ${day.name} next', 'Your gym log in HUX'),
      if (sinceGym != null) WhyLine('Last workout', _ago(sinceGym), 'Your gym log in HUX'),
      if (training.walkPlan != null) WhyLine('Walk plan', training.walkPlan!.name, 'Your plan progress in HUX'),
      if (conditions.hot) WhyLine('Heat', conditions.heatLabel, 'Weather forecast for your city'),
      if (conditions.airPoor) const WhyLine('Air', 'poor or worse', 'Air quality forecast for your city'),
      if (conditions.rain.any)
        WhyLine('Rain', conditions.rain == RainLevel.rainyDay ? 'most of the day' : 'showers', 'Weather forecast for your city'),
      if (fast != null)
        WhyLine('Fast', '${fast.type.displayName}, day ${fast.dayNumberOn(now)}', 'Your fasting mode in HUX'),
    ];
    TodayVerdict v(TodaySession s, String rule) {
      final fit = _fit(s, busy, now, conditions);
      return TodayVerdict(headline, reason, s,
          why: [...inputs, if (fit.line != null) fit.line!],
          rule: rule,
          slot: fit.slot,
          slotNote: fit.note,
          conditionNote: _conditionNote(s, conditions, busy != null),
          indoor: indoorOption(s, conditions, now));
    }

    // Running plans: a very low day, or a day with no gym because of a
    // fast, is an easy walk, never a run.
    final runPlan = training.walkPlan != null && runPlanIds.contains(training.walkPlan!.id);
    // Before stepping up to a new running week on a short night or a low
    // day, repeat last week's session instead of pushing on.
    final next = training.nextWalkIndex;
    final repeatWeek = runPlan &&
        easy &&
        next != null &&
        next > 0 &&
        training.walkPlan!.sessions[next].day == 1 &&
        training.walkPlan!.sessions[next].week > 1;

    TodaySession walkSession({required String why, bool allowRun = true}) {
      final plan = training.walkPlan;
      final i = training.nextWalkIndex;
      if (plan != null && i != null && (allowRun || !runPlan)) {
        final idx = repeatWeek ? i - 1 : i;
        final s = plan.sessions[idx];
        final pace = !easy
            ? ''
            : runPlan
                ? ' · run slower, walk when you need to'
                : yogaPlanIds.contains(plan.id)
                    ? ' · gentler, shorter holds'
                    : homePlanIds.contains(plan.id)
                        ? ' · gentler, stop 2 reps before hard'
                        : ' · easy, talking pace';
        return TodaySession(
          TodayKind.walkPlan,
          plan.name,
          repeatWeek
              ? 'Repeat week ${s.week}, day ${s.day} · ${s.minutes} min$pace. '
                  'Week ${plan.sessions[i].week} waits for a better night.'
              : 'Week ${s.week}, day ${s.day} · ${s.minutes} min$pace. $why',
          light: easy,
          planId: plan.id,
          minutes: s.minutes,
          sessionIndex: repeatWeek ? idx : null,
        );
      }
      return TodaySession(TodayKind.easyWalk, 'Easy walk', '20 minutes at a talking pace. $why', light: true, minutes: 20);
    }

    // Gym day logic first: it's the one with a rotation to keep.
    if (split != null && day != null) {
      if (sinceGym == 0) {
        return v(TodaySession(TodayKind.done, '${split.name} done today', 'Recover well. ${day.name} is next.'),
            'You already trained today, so nothing more is planned.');
      }
      if (skipGym) {
        return v(walkSession(why: '${day.name} waits until after your fast.', allowRun: false),
            fast?.type == FastType.karwaChauth
                ? 'Karwa Chauth, no food or water: no gym today. A short easy walk only if you feel up to it.'
                : 'A no-water fast in a heatwave: no gym today. A short easy walk only if you feel up to it.');
      }
      if (rest) {
        return v(walkSession(why: '${day.name} waits for a better day.', allowRun: false),
            'Very low Charge: an easy walk instead of the gym.');
      }
      if (sinceGym == 1 && level != ChargeLevel.full) {
        return v(walkSession(why: 'You lifted yesterday; ${day.name} is next.'),
            'Lifted yesterday and Charge isn\'t full: a walk today, the gym tomorrow.');
      }
      final back = sinceGym != null && sinceGym >= breakDays;
      final light = easy || back;
      final why = back
          ? 'Last workout $sinceGym days ago: start light, then build back.'
          : easy
              ? 'Lighter today: one set fewer, last exercise skipped.'
              : sinceGym != null && sinceGym >= 4
                  ? 'Last workout $sinceGym days ago; it is still next.'
                  : 'Next in ${split.name}.';
      return v(
        TodaySession(TodayKind.gym, day.name, why,
            light: light, splitId: split.id, dayId: day.id, minutes: light ? lightGymMinutes : gymMinutes),
        back
            ? 'A week or more off: the light version first.'
            : fast != null
                ? 'Fast day: the light version, no added weight.'
                : easy
                    ? 'Low Charge or a short night: the light version, no added weight.'
                    : 'Charge is fine: the next day in your rotation, full version.',
      );
    }

    if (training.walkPlan != null && runPlan) {
      if (rest || skipGym) {
        return v(walkSession(why: 'Your run waits for a better day.', allowRun: false),
            rest ? 'Very low Charge: an easy walk instead of the run.' : 'No-water fast: an easy walk instead of the run.');
      }
      return v(
          walkSession(why: easy ? 'Keep it gentle today.' : 'Next in your plan.'),
          repeatWeek
              ? "Short night or low Charge before a new week: repeat last week's session instead of stepping up."
              : fast != null
                  ? 'Fast day: the same run, slower, with walk breaks.'
                  : easy
                      ? 'Low Charge or a short night: the same run, slower, with walk breaks.'
                      : 'The next session in your running plan.');
    }

    if (training.walkPlan != null && yogaPlanIds.contains(training.walkPlan!.id)) {
      return v(
          walkSession(why: easy ? 'Keep it gentle today.' : 'Next in your plan.'),
          easy ? 'Low Charge, a short night or a fast day: the same session, gentler.' : 'The next session in your yoga plan.');
    }

    if (training.walkPlan != null && homePlanIds.contains(training.walkPlan!.id)) {
      return v(
          walkSession(why: easy ? 'Keep it gentle today.' : 'Next in your plan.'),
          easy ? 'Low Charge, a short night or a fast day: the same workout, gentler.' : 'The next session in your home workout.');
    }

    if (training.walkPlan != null) {
      return v(
          walkSession(why: easy ? 'Keep it gentle today.' : 'Next in your plan.'),
          fast != null
              ? 'Fast day: the same walk at an easy pace.'
              : easy
                  ? 'Low Charge or a short night: the same walk at an easy pace.'
                  : 'The next session in your walk plan.');
    }

    return v(
      TodaySession(TodayKind.startSomething, 'Pick a plan',
          rest ? 'Rest today; choose a walk or gym plan for tomorrow.' : 'A guided walk or a gym split: HUX adapts it to your Charge.'),
      'You don\'t follow a plan yet.',
    );
  }

  static const _calendarSource = 'Your calendar: busy times only, never event names';

  /// Where the session fits today's calendar. Never picks a different
  /// session: a busy day only gets a note and a shorter option.
  static bool _isWalk(TodaySession s) =>
      (s.kind == TodayKind.walkPlan && !s.isYoga && !s.isHome) || s.kind == TodayKind.easyWalk;

  /// No dry hour left between now (or 6 AM) and 8 PM.
  static bool _noDryHourLeft(DateTime now, Set<int> wet) {
    final from = now.hour < 6 ? 6 : now.hour;
    if (from > 20) return false;
    for (var h = from; h <= 20; h++) {
      if (!wet.contains(h)) return false;
    }
    return true;
  }

  /// Indoor Cardio 15 as an option when a walk or run can't go outside:
  /// poor air, a heatwave, a rainy day, or showers with no dry hour left.
  /// Not on a no-water fast (hard cardio without water is unsafe).
  static TodaySession? indoorOption(TodaySession s, TodayConditions c, DateTime now) {
    if (!_isWalk(s) && !s.isRun) return null;
    if (c.noWaterFast) return null;
    final blocked = c.airPoor ||
        c.veryHot ||
        c.rain == RainLevel.rainyDay ||
        (c.rain == RainLevel.showers && _noDryHourLeft(now, c.wetHours));
    if (!blocked) return null;
    const id = 'indoor_cardio_15';
    return TodaySession(
      TodayKind.walkPlan,
      'Indoor Cardio 15',
      s.light ? 'Low-impact rounds indoors · 15 min' : 'Same effort, indoors · 15 min',
      planId: id,
      minutes: 15,
      light: s.light,
    );
  }

  /// Hours kept clear for walks on hot days (11 AM to 5 PM).
  static const hotFrom = 11, hotTo = 17;

  static ({FreeWindow? slot, String? note, WhyLine? line}) _fit(
      TodaySession s, List<BusyBlock>? busy, DateTime now, TodayConditions c) {
    final minutes = s.minutes;
    if (busy == null || minutes == null) return (slot: null, note: null, line: null);
    var free = FreeBusy.windows(busy, now);
    DateTime h(int hour) => DateTime(now.year, now.month, now.day, hour);
    // Hot day: walks only outside the hottest hours.
    if (_isWalk(s) && c.hot) free = FreeBusy.without(free, h(hotFrom), h(hotTo));
    // Showers: walks and runs in the dry hours.
    if (_isWalk(s) && c.rain == RainLevel.showers) {
      for (final wet in c.wetHours) {
        free = FreeBusy.without(free, h(wet), h(wet + 1));
      }
    }
    // Fast with a known eating window: train after eating starts.
    final eatFrom = c.fast?.eatingWindowStartHour;
    if (s.kind == TodayKind.gym && eatFrom != null) free = FreeBusy.without(free, h(0), h(eatFrom));
    final fit = FreeBusy.firstFit(free, minutes);
    if (fit != null) {
      final note = 'Free ${fit.label}';
      return (slot: fit, note: note, line: WhyLine('Calendar', note, _calendarSource));
    }
    final short = minutes > 20 ? FreeBusy.firstFit(free, 20) : null;
    final note = free.isEmpty
        ? 'Your calendar is full until 9 pm. Tomorrow is fine too.'
        : short != null
            ? 'No $minutes-minute gap today. A 20-minute walk fits at ${clockLabel(short.start)}.'
            : 'No $minutes-minute gap left today. Tomorrow is fine too.';
    return (slot: null, note: note, line: WhyLine('Calendar', note, _calendarSource));
  }

  /// One line on heat, air or a fast for the tile. Plain advice, no numbers.
  static String? _conditionNote(TodaySession s, TodayConditions c, bool calendarOn) {
    final fast = c.fast;
    if (s.kind == TodayKind.done || s.kind == TodayKind.startSomething) return null;
    if (s.isYoga) return fast != null ? 'Gentle today; skip any pose that makes you dizzy.' : null;
    if (s.isHome) {
      if (fast != null) return 'Keep it light, and stop if you feel dizzy.';
      if (c.hot) return 'Hot day: a fan on, water nearby, longer rests.';
      return null;
    }
    if (s.isRun) {
      if (c.airPoor) return 'Air is poor today: run on a treadmill or do the same blocks on stairs indoors.';
      if (c.veryHot) return 'Too hot to run outside: treadmill or indoor stairs, or before 7 AM.';
      if (c.rain == RainLevel.rainyDay) {
        return 'Rain most of the day: run the same blocks indoors (treadmill, a long corridor or stairs). It counts the same.';
      }
      if (c.hot) {
        final best = c.bestWalk;
        return best == null || calendarOn
            ? 'Hot today: run before 8 AM or after 6 PM, slower than usual, with water.'
            : 'Hot today: best time to run is ${best.label}. Go slower than usual, with water.';
      }
      if (c.rain == RainLevel.showers) return 'Showers today: go in a dry hour${calendarOn ? '' : ', or run indoors'}.';
      if (fast != null) return 'Run slower today, with walk breaks; sip water if your fast allows it.';
      final best = c.bestWalk;
      return best == null || calendarOn ? null : 'Best time to run: ${best.label}.';
    }
    if (_isWalk(s)) {
      if (fast != null && c.noWaterFast) return 'Walk after you break your fast, at an easy pace.';
      if (c.airPoor) return 'Air is poor today: walk indoors (a corridor, mall or treadmill).';
      if (c.veryHot) return 'Too hot outside: walk indoors, or before 8 AM.';
      if (c.rain == RainLevel.rainyDay) {
        return 'Rain most of the day: walk indoors (a corridor, mall or treadmill). It counts the same.';
      }
      if (c.hot) {
        final best = c.bestWalk;
        return best == null || calendarOn
            ? 'Hot today: go before 11 AM or after 5 PM, and carry water.'
            : 'Hot today: best time to walk is ${best.label}. Carry water.';
      }
      if (c.rain == RainLevel.showers) return 'Showers today: go in a dry hour, or walk indoors.';
      if (fast != null) return 'Easy pace today; sip water if your fast allows it.';
      final best = c.bestWalk;
      return best == null || calendarOn ? null : 'Best time to walk: ${best.label}.';
    }
    if (s.kind == TodayKind.gym) {
      final eatFrom = fast?.eatingWindowStartHour;
      if (eatFrom != null) {
        return 'Train after you eat, from ${clockLabel(DateTime(2000, 1, 1, eatFrom))}.';
      }
      if (fast != null) return 'Keep it light, and stop if you feel dizzy.';
      if (c.hot) return 'Hot day: drink water before and during, and rest between sets.';
    }
    return null;
  }

  /// Light gym version: one set fewer per exercise (at least 1), and the
  /// last exercise dropped when there are 4 or more.
  static GymDay lighter(GymDay day) {
    final slots = day.slots.length >= 4 ? day.slots.sublist(0, day.slots.length - 1) : day.slots;
    return GymDay(day.id, '${day.name} (light)', [
      for (final s in slots) Slot(s.exerciseId, s.sets > 1 ? s.sets - 1 : 1, s.repsLow, s.repsHigh),
    ]);
  }

  /// After a finished session: a short note for tomorrow morning — the
  /// coach speaking first. Plain words, no health numbers.
  static ({String title, String body}) afterSession({
    required String done,
    int? sets,
    int bests = 0,
    String? next,
  }) {
    final parts = [
      if (sets != null) '$sets sets',
      if (bests > 0) '$bests new best${bests == 1 ? '' : 's'}',
    ];
    return (
      title: 'Yesterday: $done',
      body: '${parts.isEmpty ? 'Well done' : parts.join(', ')}.${next == null ? '' : ' Next up: $next.'} '
          "Open HUX for today's verdict.",
    );
  }
}
