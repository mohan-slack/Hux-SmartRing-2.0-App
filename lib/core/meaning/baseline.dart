/// HUX Personal Baseline
/// ----------------------
/// The Meaning engine never compares a user to population norms — it
/// compares them to their OWN recent history. This file computes that
/// history into a single snapshot: [PersonalBaseline].
///
/// Medians (not means) are used throughout: a single rough night or a
/// missed reading must not drag the reference point around.

import '../ring/ring_models.dart';

/// The user's own recent-history reference point.
///
/// Built from the last [daysOfData] nights/days available (up to 14).
/// When [daysOfData] is below [PersonalBaseline.minDaysRequired], the
/// baseline is [insufficient] and the Meaning engine must not derive
/// insights from it.
class PersonalBaseline {
  /// Fewer nights than this and we don't know this body well enough yet.
  static const minDaysRequired = 3;

  final double? medianHrvMs;
  final double? medianRestingHeartRateBpm;
  final Duration? medianTotalSleep;
  final double? medianSkinTempCelsius;

  /// Median overnight breaths-per-minute, from sleep sessions'
  /// [SleepSession.avgRespiratoryRateBrpm]. An overnight-recovery input,
  /// same family as the other medians here — NOT the daytime-derived
  /// stress/calories figures, which intentionally have no baseline (see
  /// meaning_engine.dart).
  final double? medianRespiratoryRateBrpm;
  final int daysOfData;

  /// Typical night-to-night spread (median absolute deviation) of each
  /// input, so a dip is judged against how jumpy THIS person usually is.
  /// Null until there are [minNightsForSpread] nights of that input.
  final double? spreadHrvMs;
  final double? spreadRestingHeartRateBpm;
  final double? spreadSleepMinutes;
  final double? spreadRespiratoryRateBrpm;

  static const minNightsForSpread = 7;

  const PersonalBaseline({
    required this.medianHrvMs,
    required this.medianRestingHeartRateBpm,
    required this.medianTotalSleep,
    required this.medianSkinTempCelsius,
    required this.daysOfData,
    this.medianRespiratoryRateBrpm,
    this.spreadHrvMs,
    this.spreadRestingHeartRateBpm,
    this.spreadSleepMinutes,
    this.spreadRespiratoryRateBrpm,
  });

  bool get insufficient => daysOfData < minDaysRequired;

  /// Builds a baseline from up to the last 14 days of sleep sessions.
  /// Sessions with a null field simply don't contribute to that field's
  /// median — one missing HRV reading doesn't spoil the sleep-duration
  /// baseline, or vice versa.
  ///
  /// [hrvSource]: when given, HRV comes only from nights whose HRV came
  /// from the same app/device (or from older nights with no source
  /// recorded), so two apps' different HRV figures are never mixed.
  factory PersonalBaseline.fromSleepSessions(List<SleepSession> allSessions, {String? hrvSource}) {
    // One main sleep per day: naps and the short half of a split night
    // would otherwise drag "your usual sleep" down and count as extra
    // "nights" toward the learning period.
    final sessions = mainSleepPerDay(allSessions);
    final hrv = <double>[];
    final hr = <double>[];
    final sleepMinutes = <double>[];
    final temp = <double>[];
    final respRate = <double>[];

    for (final s in sessions) {
      if (s.avgHrvMs != null && (hrvSource == null || s.hrvSource == null || s.hrvSource == hrvSource)) {
        hrv.add(s.avgHrvMs!.toDouble());
      }
      if (s.avgHeartRateBpm != null) hr.add(s.avgHeartRateBpm!.toDouble());
      if (s.avgSkinTempCelsius != null) temp.add(s.avgSkinTempCelsius!);
      if (s.avgRespiratoryRateBrpm != null) respRate.add(s.avgRespiratoryRateBrpm!);
      sleepMinutes.add(s.totalSleep.inMinutes.toDouble());
    }

    final medianSleepMinutes = _median(sleepMinutes);
    return PersonalBaseline(
      medianHrvMs: _median(hrv),
      medianRestingHeartRateBpm: _median(hr),
      medianTotalSleep: medianSleepMinutes == null
          ? null
          : Duration(minutes: medianSleepMinutes.round()),
      medianSkinTempCelsius: _median(temp),
      medianRespiratoryRateBrpm: _median(respRate),
      daysOfData: sessions.length,
      spreadHrvMs: _mad(hrv),
      spreadRestingHeartRateBpm: _mad(hr),
      spreadSleepMinutes: _mad(sleepMinutes),
      spreadRespiratoryRateBrpm: _mad(respRate),
    );
  }

  /// Keeps the longest session per local wake-up date.
  static List<SleepSession> mainSleepPerDay(List<SleepSession> sessions) {
    final byDay = <DateTime, SleepSession>{};
    for (final s in sessions) {
      final w = s.wakeTime.toLocal();
      final key = DateTime(w.year, w.month, w.day);
      final current = byDay[key];
      if (current == null || s.totalSleep > current.totalSleep) byDay[key] = s;
    }
    return byDay.values.toList()..sort((a, b) => a.bedtime.compareTo(b.bedtime));
  }

  /// Median absolute deviation, or null with too few values.
  static double? _mad(List<double> values) {
    if (values.length < minNightsForSpread) return null;
    final m = _median(values)!;
    return _median([for (final v in values) (v - m).abs()]);
  }

  static double? _median(List<double> values) {
    if (values.isEmpty) return null;
    final sorted = [...values]..sort();
    final mid = sorted.length ~/ 2;
    if (sorted.length.isOdd) return sorted[mid];
    return (sorted[mid - 1] + sorted[mid]) / 2;
  }
}
