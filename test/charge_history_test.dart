/// Morning Charge history: each morning vs the 14 nights before it.
import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/ring/ring_models.dart';
import 'package:hux_app/core/trends/charge_history.dart';
import 'package:hux_app/core/trends/night_row.dart';
import 'package:hux_app/screens/progress/charge_trend_card.dart';
import 'package:material_ui/material_ui.dart';

/// A night going to bed at 23:00 UTC on [day], [minutes] long.
SleepSession _night(DateTime day, {int minutes = 420, int hrv = 50, int hr = 60}) {
  final bed = DateTime.utc(day.year, day.month, day.day, 23);
  final wake = bed.add(Duration(minutes: minutes));
  return SleepSession(
    bedtime: bed,
    wakeTime: wake,
    segments: [SleepSegment(start: bed, end: wake, stage: SleepStage.light)],
    avgHrvMs: hrv,
    avgHeartRateBpm: hr,
  );
}

void main() {
  final start = DateTime.utc(2026, 11, 1);
  // 20 usual nights, then one short hard night and one great night.
  final history = [
    for (var i = 0; i < 20; i++) _night(start.add(Duration(days: i))),
    _night(start.add(const Duration(days: 20)), minutes: 300, hrv: 40, hr: 66),
    _night(start.add(const Duration(days: 21)), minutes: 480, hrv: 62, hr: 55),
  ];

  List<NightRow> rows(DateTime from, DateTime to) =>
      buildNightRows(from: from, to: to, sessions: history, utcOffset: Duration.zero);

  test('NightRow carries its session', () {
    final r = rows(DateTime.utc(2026, 11, 5), DateTime.utc(2026, 11, 6));
    expect(r.single.session, isNotNull);
  });

  test('each morning is scored against the nights before it', () {
    final from = DateTime.utc(2026, 11, 15);
    final days = morningCharges(
      rows: rows(from, DateTime.utc(2026, 11, 23, 12)),
      history: history,
      today: DateTime.utc(2026, 11, 23),
    );
    // Mornings 16..23 Nov; nothing after today.
    expect(days.first.day, DateTime.utc(2026, 11, 16));
    expect(days.last.day, DateTime.utc(2026, 11, 23));
    expect(days[0].value, 70); // a usual night
    final short = days.firstWhere((d) => d.day == DateTime.utc(2026, 11, 22));
    final great = days.firstWhere((d) => d.day == DateTime.utc(2026, 11, 23));
    expect(short.value!, lessThan(60));
    expect(great.value!, greaterThan(80));
  });

  test('a night with no data is a gap, and early nights are still learning', () {
    final gappy = [for (final h in history) if (h.bedtime.day != 18) h];
    final r = buildNightRows(
        from: DateTime.utc(2026, 11, 1), to: DateTime.utc(2026, 11, 20), sessions: gappy, utcOffset: Duration.zero);
    final days = morningCharges(rows: r, history: gappy, today: DateTime.utc(2026, 11, 20));
    expect(days.first.value, isNull); // no nights before the first: learning
    expect(days.firstWhere((d) => d.day == DateTime.utc(2026, 11, 19)).value, isNull);
  });

  test('vs average wording', () {
    expect(chargeVsAverage(76, 70), '6 above your average');
    expect(chargeVsAverage(60, 70), '10 below your average');
    expect(chargeVsAverage(71, 70), 'About your average');
    expect(averageCharge(const []), isNull);
  });

  test('painter breaks the line at gaps', () {
    final p = ChargeLinePainter(values: const [60, 62, null, 70, null, null, 75], picked: 6);
    expect(p.runs, [
      [0, 1],
      [3],
      [6],
    ]);
  });

  testWidgets('week card shows the latest morning and picks another day', (tester) async {
    final days = [
      for (var i = 0; i < 7; i++) ChargeDay(DateTime.utc(2026, 11, 10 + i), i == 2 ? null : 60 + i * 2),
    ];
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: ChargeTrendCard(days: days)))));
    await tester.pumpAndSettle();
    expect(find.text('72'), findsOneWidget); // 16 Nov, a Monday
    expect(find.text('Mon 16'), findsOneWidget);

    await tester.tap(find.text('Tue'));
    await tester.pumpAndSettle();
    expect(find.text('60'), findsOneWidget);
    expect(find.text('6 below your average'), findsOneWidget);
  });
}
