/// Calendar free/busy: free windows, fitting the session, and the
/// verdict note. Busy times only; the verdict never swaps the session.
import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/calendar/free_busy.dart';
import 'package:hux_app/core/gym/splits.dart';
import 'package:hux_app/core/plans/today_verdict.dart';

void main() {
  final day = DateTime(2026, 12, 15);
  DateTime at(int h, [int m = 0]) => DateTime(day.year, day.month, day.day, h, m);

  test('windows skip busy times plus a 10-minute buffer, from now to 9 pm', () {
    final w = FreeBusy.windows([BusyBlock(at(9), at(10)), BusyBlock(at(12), at(13))], at(8, 2));
    expect(w, [
      FreeWindow(at(8, 5), at(8, 50)),
      FreeWindow(at(10, 10), at(11, 50)),
      FreeWindow(at(13, 10), at(21)),
    ]);
  });

  test('before 6 am starts at 6; after 9 pm there is nothing', () {
    expect(FreeBusy.windows(const [], at(5)).first.start, at(6));
    expect(FreeBusy.windows(const [], at(21, 30)), isEmpty);
  });

  test('overlapping meetings merge', () {
    final w = FreeBusy.windows([BusyBlock(at(9), at(11)), BusyBlock(at(10), at(10, 30))], at(8));
    expect(w[1].start, at(11, 10));
  });

  test('firstFit trims to the session length; labels read like a clock', () {
    final fit = FreeBusy.firstFit([FreeWindow(at(8), at(8, 20)), FreeWindow(at(18, 30), at(21))], 45)!;
    expect(fit.label, '6:30–7:15 pm');
    expect(FreeWindow(at(11, 40), at(12, 30)).label, '11:40 am–12:30 pm');
    expect(clockLabel(at(7)), '7 am');
  });

  final split = splitById('full_body')!;
  final training = TrainingContext(split: split, nextGymDay: split.days.first, lastGym: at(9).subtract(const Duration(days: 2)));

  test('calendar off: no note, no calendar line', () {
    final v = TodayPlanner.build(training: training, now: at(7));
    expect(v.slotNote, isNull);
    expect(v.why.where((w) => w.label == 'Calendar'), isEmpty);
  });

  test('gym fits: "Free …" note and a Why line that says event names are never read', () {
    final v = TodayPlanner.build(training: training, now: at(7), busy: [BusyBlock(at(7, 30), at(18))]);
    expect(v.session.kind, TodayKind.gym);
    expect(v.slotNote, 'Free 6:10–6:55 pm');
    expect(v.why.last.source, contains('never event names'));
  });

  test('busy day keeps the session and offers a 20-minute walk', () {
    final v = TodayPlanner.build(
      training: training,
      now: at(7, 15),
      busy: [BusyBlock(at(7, 30), at(12)), BusyBlock(at(12, 40), at(21))],
    );
    expect(v.session.kind, TodayKind.gym, reason: 'calendar never swaps the session');
    expect(v.slot, isNull);
    expect(v.slotNote, contains('A 20-minute walk fits at 12:10 pm'));
  });

  test('PhoneCalendar.parse keeps only [start, end] pairs', () {
    final b = PhoneCalendar.parse([
      [at(9).millisecondsSinceEpoch, at(10).millisecondsSinceEpoch],
      'title',
      [1],
    ]);
    expect(b, [BusyBlock(at(9), at(10))]);
  });
}
