/// Charge v2: changes judged against each person's own spread, and a
/// faster-than-usual breathing rate as a gentle strain sign.
import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/meaning/baseline.dart';
import 'package:hux_app/core/meaning/hux_charge.dart';
import 'package:hux_app/core/ring/ring_models.dart';

final _wake = DateTime.utc(2026, 12, 2, 1, 30);

SleepSession _night({int hrv = 50, int hr = 60, int minutes = 420, double? resp}) {
  final bed = _wake.subtract(Duration(minutes: minutes));
  return SleepSession(
    bedtime: bed,
    wakeTime: _wake,
    segments: [SleepSegment(start: bed, end: _wake, stage: SleepStage.light)],
    avgHrvMs: hrv,
    avgHeartRateBpm: hr,
    avgRespiratoryRateBrpm: resp,
  );
}

PersonalBaseline _base({double? hrvSpread, double? respSpread, double? resp}) => PersonalBaseline(
      medianHrvMs: 50,
      medianRestingHeartRateBpm: 60,
      medianTotalSleep: const Duration(minutes: 420),
      medianSkinTempCelsius: null,
      daysOfData: 14,
      spreadHrvMs: hrvSpread,
      spreadRestingHeartRateBpm: hrvSpread == null ? null : 2,
      spreadSleepMinutes: hrvSpread == null ? null : 30,
      medianRespiratoryRateBrpm: resp,
      spreadRespiratoryRateBrpm: respSpread,
    );

int _morning(PersonalBaseline b, SleepSession n) =>
    const HuxChargeCalculator().calculate(baseline: b, lastNight: n, todaySnapshots: const [], now: _wake).morningCharge!;

void main() {
  test('a usual night is still 70 with spreads known', () {
    expect(_morning(_base(hrvSpread: 4), _night()), 70);
  });

  test('the same HRV dip matters more for a steady person than a jumpy one', () {
    final dip = _night(hrv: 44);
    final steady = _morning(_base(hrvSpread: 2), dip);
    final jumpy = _morning(_base(hrvSpread: 10), dip);
    expect(steady, lessThan(jumpy));
    expect(jumpy, greaterThanOrEqualTo(65)); // within a jumpy person's normal wobble
  });

  test('without spreads (under 7 nights) the old percentage rule applies', () {
    // HRV -10%: 70 - 0.10/0.25*30 = 58 for HRV; sleep and HR usual.
    expect(_morning(_base(), _night(hrv: 45)), ((58 * 0.4 + 70 * 0.4 + 70 * 0.2) / 1.0).round());
  });

  test('breathing 2/min faster than usual lowers the Charge; slower does not', () {
    final b = _base(hrvSpread: 4, resp: 14, respSpread: 0.3);
    expect(_morning(b, _night(resp: 16)), lessThan(70));
    expect(_morning(b, _night(resp: 13)), 70);
    expect(_morning(b, _night(resp: 14.5)), 70); // under +1 is noise
  });

  test('baseline spread needs 7 nights', () {
    SleepSession n(int day, int hrv) {
      final w = _wake.subtract(Duration(days: day));
      final bed = w.subtract(const Duration(hours: 7));
      return SleepSession(
          bedtime: bed, wakeTime: w, segments: [SleepSegment(start: bed, end: w, stage: SleepStage.light)], avgHrvMs: hrv);
    }

    expect(PersonalBaseline.fromSleepSessions([for (var d = 1; d <= 6; d++) n(d, 50)]).spreadHrvMs, isNull);
    final b = PersonalBaseline.fromSleepSessions([for (var d = 1; d <= 7; d++) n(d, 50 + (d % 3 - 1) * 4)]);
    expect(b.spreadHrvMs, 4);
  });
}
