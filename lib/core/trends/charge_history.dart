/// Morning Charge history for the Progress chart.
///
/// Each morning's Charge is what that night gave you, measured against
/// your OWN usual from the 14 nights before it — the same calculator as
/// Today, without the daytime drain and without the morning check-in.
/// A night with no data stays a gap, never a zero.
///
/// Pure Dart, no Flutter.
library;

import '../meaning/baseline.dart';
import '../meaning/hux_charge.dart';
import '../ring/ring_models.dart';
import 'night_row.dart';

class ChargeDay {
  /// The morning (local calendar date, as a `DateTime.utc` label).
  final DateTime day;

  /// 5–100, or null: no night synced, or still learning your usual.
  final int? value;

  const ChargeDay(this.day, this.value);
}

/// Baseline window, as for Today's Charge.
const chargeBaselineWindow = Duration(days: 14);

/// One [ChargeDay] per morning after each row's night, up to and
/// including [today] (a `DateTime.utc(y, m, d)` label). [history] must
/// reach [chargeBaselineWindow] before the first row.
List<ChargeDay> morningCharges({
  required List<NightRow> rows,
  required List<SleepSession> history,
  required DateTime today,
}) {
  const calc = HuxChargeCalculator();
  final out = <ChargeDay>[];
  for (final row in rows) {
    final day = row.night.add(const Duration(days: 1));
    if (day.isAfter(today)) continue;
    final night = row.session;
    if (night == null) {
      out.add(ChargeDay(day, null));
      continue;
    }
    final bed = night.bedtime.toUtc();
    final from = bed.subtract(chargeBaselineWindow);
    final before = [
      for (final h in history)
        if (h.bedtime.toUtc().isBefore(bed) && !h.bedtime.toUtc().isBefore(from)) h,
    ];
    final c = calc.calculate(
      baseline: PersonalBaseline.fromSleepSessions(before),
      lastNight: night,
      todaySnapshots: const [],
      now: night.wakeTime,
    );
    out.add(ChargeDay(day, c.morningCharge));
  }
  return out;
}

/// Mean of the days with a value; null if none.
double? averageCharge(List<ChargeDay> days) {
  final v = [for (final d in days) if (d.value != null) d.value!];
  return v.isEmpty ? null : v.reduce((a, b) => a + b) / v.length;
}

/// "6 above your average" style line for one morning vs the range.
String chargeVsAverage(int value, double? average) {
  if (average == null) return '';
  final diff = (value - average).round();
  if (diff.abs() < 3) return 'About your average';
  return diff > 0 ? '$diff above your average' : '${-diff} below your average';
}
