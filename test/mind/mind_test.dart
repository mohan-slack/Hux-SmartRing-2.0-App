/// Mind: Gita verses, today's pick, feelings, the "lived it" tick, the
/// breathing rhythm, and the wind-down plan staying out of Today.
import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/gym/gym_log.dart';
import 'package:hux_app/core/mind/daily_wisdom.dart';
import 'package:hux_app/core/mind/gita_verses.dart';
import 'package:hux_app/core/plans/plan_library.dart';
import 'package:hux_app/core/plans/plan_progress.dart';
import 'package:hux_app/core/plans/today_verdict.dart';
import 'package:hux_app/core/storage/sqlite_health_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  test('every verse has its reference, both scripts, a meaning and a separate action', () {
    final ids = <String>{};
    for (final v in gitaVerses) {
      expect(ids.add(v.id), isTrue, reason: 'duplicate ${v.id}');
      expect(v.devanagari, contains('॥'), reason: v.id);
      expect(v.iast, isNotEmpty);
      expect(v.meaning, isNotEmpty);
      expect(v.action, isNot(contains('Krishna')), reason: 'HUX never puts words in Krishna\'s mouth');
    }
    expect(gitaVerses.length, greaterThanOrEqualTo(15));
  });

  test("today's verse is the same all day, changes daily, and is gentler on a low day", () {
    final a = DailyWisdom.forDay(DateTime(2026, 12, 18, 7));
    expect(DailyWisdom.forDay(DateTime(2026, 12, 18, 22)).id, a.id);
    expect(DailyWisdom.forDay(DateTime(2026, 12, 19, 7)).id, isNot(a.id));
    for (var d = 0; d < 10; d++) {
      expect(DailyWisdom.forDay(DateTime(2026, 12, 1 + d), lowDay: true).tags, contains('rest'));
    }
  });

  test('every feeling has its own verse', () {
    for (final f in Feeling.values) {
      expect(DailyWisdom.forFeeling(f).tags, contains(f.tag), reason: f.name);
    }
    expect(DailyWisdom.forFeeling(Feeling.angry).id, '2.63');
  });

  test('breathing: in for 4, out for 6; the circle grows in and shrinks out', () {
    const p = BreathPattern.calm;
    expect(p.phaseAt(1000), BreathPhase.inhale);
    expect(p.phaseAt(5000), BreathPhase.exhale);
    expect(p.sizeAt(0), 0);
    expect(p.sizeAt(4000), closeTo(1, 0.001));
    expect(p.sizeAt(7000), closeTo(0.5, 0.001));
    expect(p.breathsIn(const Duration(minutes: 2)), 12);
  });

  group('with a store', () {
    late SqliteHealthStore store;
    setUp(() async {
      sqfliteFfiInit();
      store = await SqliteHealthStore.open(inMemoryDatabasePath, factory: databaseFactoryFfi);
      await store.deleteAllData();
    });
    tearDown(() => store.close());

    test('"I lived it" ticks by day and counts the week', () async {
      final log = WisdomLog(store);
      final today = DateTime(2026, 12, 18);
      final v = DailyWisdom.forDay(today);
      await log.setLived(today, v, true);
      await log.setLived(today.subtract(const Duration(days: 2)), v, true);
      expect(await log.livedOn(today), isTrue);
      expect(await log.livedCount(today), 2);
      await log.setLived(today, v, false);
      expect(await log.livedOn(today), isFalse);
    });

    test('a wind-down in progress never becomes Today\'s training session', () async {
      final plans = PlanProgressService(store);
      await plans.markDone('wind_down_10', 0);
      final ctx = await TrainingContext.load(gym: GymLog(store), plans: plans);
      expect(ctx.walkPlan, isNull);
      expect(planById('wind_down_10')!.sessions.first.minutes, 10);
    });
  });
}
