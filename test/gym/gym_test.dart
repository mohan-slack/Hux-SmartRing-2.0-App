/// Gym: library, splits, progression rules, the session log.
import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/gym/exercises.dart';
import 'package:hux_app/core/gym/gym_log.dart';
import 'package:hux_app/core/gym/progression.dart';
import 'package:hux_app/core/gym/splits.dart';
import 'package:hux_app/core/storage/sqlite_health_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  group('library and splits', () {
    test('unique ids; every swap and every split slot points at a real exercise', () {
      final ids = exerciseLibrary.map((e) => e.id).toList();
      expect(ids.toSet().length, ids.length);
      for (final e in exerciseLibrary) {
        for (final s in e.swaps) {
          expect(ids, contains(s), reason: '${e.id} → $s');
          expect(s, isNot(e.id));
        }
        expect(e.primary, isNotEmpty, reason: e.id);
      }
      for (final split in gymSplits) {
        for (final day in split.days) {
          for (final slot in day.slots) {
            expect(ids, contains(slot.exerciseId), reason: '${split.id}/${day.id}');
            expect(slot.repsLow, lessThanOrEqualTo(slot.repsHigh));
          }
        }
      }
    });

    test('four splits; each split covers legs, a push and a pull across its days', () {
      expect(gymSplits.map((s) => s.id), ['full_body', 'upper_lower', 'ppl', 'five_by_five']);
      for (final split in gymSplits) {
        final m = musclesOf(split.days.expand((d) => d.exercises)).primary;
        expect(m, containsAll([Muscle.quads, Muscle.chest]), reason: split.id);
        expect(m.contains(Muscle.lats) || m.contains(Muscle.upperBack), isTrue, reason: split.id);
      }
    });

    test('load steps: 5 kg barbell legs, 2.5 kg upper and dumbbells, none for bodyweight', () {
      expect(exerciseById('back_squat').step, 5);
      expect(exerciseById('bench_press').step, 2.5);
      expect(exerciseById('db_curl').step, 2.5);
      expect(exerciseById('push_up').step, 0);
    });
  });

  group('progression', () {
    const bench = Slot('bench_press', 3, 6, 10);
    List<SetLog> sets(double w, List<int> reps) => [for (final r in reps) SetLog(w, r)];

    test('first time: no weight, pick one', () {
      final t = Progression.next(bench, const []);
      expect(t.weight, isNull);
      expect(t.reason, contains('First time'));
    });

    test('every set at the top of the range: add one step, back to the bottom', () {
      final t = Progression.next(bench, [sets(40, [10, 10, 10])]);
      expect(t.weight, 42.5);
      expect(t.reason, contains('add 2.5 kg'));
    });

    test('missed reps never add load', () {
      final t = Progression.next(bench, [sets(40, [7, 5, 4])]);
      expect(t.weight, 40);
      expect(t.reason, contains('Fewer than 6'));
    });

    test('in the range: same weight, add a rep', () {
      expect(Progression.next(bench, [sets(40, [9, 8, 8])]).weight, 40);
    });

    test('three sessions without progress: 10% lighter week, rounded to the step', () {
      final t = Progression.next(bench, [sets(40, [8, 7, 7]), sets(40, [8, 7, 6]), sets(40, [7, 7, 7])]);
      expect(t.deload, isTrue);
      expect(t.weight, 35);
      expect(t.reason, contains('No progress for 3 sessions'));
    });

    test('5×5: all fives add a step; squat adds 5 kg', () {
      const squat = Slot('back_squat', 5, 5, 5);
      expect(Progression.next(squat, [sets(60, [5, 5, 5, 5, 5])]).weight, 65);
      expect(Progression.next(squat, [sets(60, [5, 5, 5, 4, 3])]).weight, 60);
    });

    test('bodyweight: more reps, never weight', () {
      const pushUp = Slot('push_up', 3, 8, 12);
      final t = Progression.next(pushUp, [[const SetLog(null, 12), const SetLog(null, 12), const SetLog(null, 12)]]);
      expect(t.weight, isNull);
      expect(t.repsHigh, 14);
    });

    test('personal best by estimated one-rep max', () {
      final past = [sets(40, [10, 10])];
      expect(Progression.isBest(const SetLog(45, 8), past), isTrue); // 57.0 > 53.3
      expect(Progression.isBest(const SetLog(40, 9), past), isFalse);
      expect(Progression.isBest(const SetLog(40, 10), const []), isFalse);
    });
  });

  group('GymLog', () {
    test('saves sessions, gives history per exercise, rotates the next day', () async {
      final store = await SqliteHealthStore.open(inMemoryDatabasePath, factory: databaseFactoryFfi);
      final log = GymLog(store);
      expect(await log.current(), isNull);

      final ppl = splitById('ppl')!;
      await log.add(GymSession(
        at: DateTime.utc(2026, 12, 1),
        splitId: 'ppl',
        dayId: 'ppl_push',
        sets: {'bench_press': const [SetLog(40, 10), SetLog(40, 9)]},
      ));
      final cur = await log.current();
      expect(cur!.split.id, 'ppl');
      expect(cur.next.id, 'ppl_pull');
      expect(GymLog.historyOf(await log.sessions(), 'bench_press').single.map((s) => s.reps), [10, 9]);
      expect(GymLog.nextDay(ppl, 'ppl_legs').id, 'ppl_push');
    });
  });
}
