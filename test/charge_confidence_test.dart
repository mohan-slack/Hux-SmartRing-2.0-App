/// How sure HUX is about the Charge: inputs present, baseline length,
/// and how often each input really arrives.
import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/meaning/baseline.dart';
import 'package:hux_app/core/meaning/charge_confidence.dart';
import 'package:hux_app/core/meaning/hux_charge.dart';
import 'package:hux_app/core/ring/ring_models.dart';

SleepSession _night(int daysAgo, {int? hrv = 50, int? hr = 60}) {
  final wake = DateTime.utc(2026, 12, 2, 1, 30).subtract(Duration(days: daysAgo));
  final bed = wake.subtract(const Duration(hours: 7));
  return SleepSession(
    bedtime: bed,
    wakeTime: wake,
    segments: [SleepSegment(start: bed, end: wake, stage: SleepStage.light)],
    avgHrvMs: hrv,
    avgHeartRateBpm: hr,
  );
}

const _full = PersonalBaseline(
  medianHrvMs: 50,
  medianRestingHeartRateBpm: 60,
  medianTotalSleep: Duration(minutes: 420),
  medianSkinTempCelsius: null,
  daysOfData: 14,
);

void main() {
  final history = [for (var d = 1; d <= 14; d++) _night(d)];

  test('sleep, HRV and heart rate over two steady weeks = high', () {
    final c = ChargeConfidence.of(lastNight: _night(0), baseline: _full, recentNights: history);
    expect(c.level, ConfidenceLevel.high);
    expect(c.reasons, isEmpty);
  });

  test('a source that never sends HRV says so, and is medium', () {
    final noHrv = [for (var d = 1; d <= 14; d++) _night(d, hrv: null)];
    const b = PersonalBaseline(
      medianHrvMs: null,
      medianRestingHeartRateBpm: 60,
      medianTotalSleep: Duration(minutes: 420),
      medianSkinTempCelsius: null,
      daysOfData: 14,
    );
    final c = ChargeConfidence.of(lastNight: _night(0, hrv: null), baseline: b, recentNights: noHrv);
    expect(c.level, ConfidenceLevel.medium);
    expect(c.reasons, ["Your health source doesn't send HRV."]);
  });

  test('sleep only (steps-and-sleep rings) = low', () {
    final c = ChargeConfidence.of(lastNight: _night(0, hrv: null, hr: null), baseline: _full, recentNights: history);
    expect(c.level, ConfidenceLevel.low);
    expect(c.reasons, ['No HRV from last night.', 'No heart rate from last night.']);
  });

  test('a short baseline caps it at medium', () {
    const b = PersonalBaseline(
      medianHrvMs: 50,
      medianRestingHeartRateBpm: 60,
      medianTotalSleep: Duration(minutes: 420),
      medianSkinTempCelsius: null,
      daysOfData: 4,
    );
    final c = ChargeConfidence.of(lastNight: _night(0), baseline: b, recentNights: history.take(4).toList());
    expect(c.level, ConfidenceLevel.medium);
    expect(c.reasons.single, 'Still learning your usual (4 of 10 nights).');
  });

  test('HRV that rarely arrives lowers confidence', () {
    final patchy = [for (var d = 1; d <= 10; d++) _night(d, hrv: d <= 3 ? 50 : null)];
    final c = ChargeConfidence.of(lastNight: _night(0), baseline: _full, recentNights: patchy);
    expect(c.level, ConfidenceLevel.medium);
    expect(c.reasons.single, 'HRV arrived on only 3 of the last 10 nights.');
  });

  test('the calculator attaches confidence to every number', () {
    final charge = const HuxChargeCalculator().calculate(
      baseline: _full,
      lastNight: _night(0),
      todaySnapshots: const [],
      now: _night(0).wakeTime,
      recentNights: history,
    );
    expect(charge.confidence?.level, ConfidenceLevel.high);
  });
}
