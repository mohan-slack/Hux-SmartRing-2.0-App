/// Oura sleep periods (API v2 `/v2/usercollection/sleep`) merged into
/// HUX's stored nights. Pure Dart.
///
/// Oura already writes the night itself (times, stages) to Apple Health;
/// what it holds back is HRV, lowest heart rate and breathing rate. So an
/// Oura period ENRICHES the stored night it overlaps rather than
/// replacing it. When HUX has no such night (no Apple Health sync), a
/// plain night is created from Oura's times and total sleep.
library;

import '../ring/ring_models.dart';

class OuraSleep {
  final DateTime start;
  final DateTime end;
  final double? averageHrv;
  final double? averageHeartRate;
  final double? lowestHeartRate;
  final double? averageBreath;
  final int? totalSleepSeconds;
  final String? type;

  const OuraSleep({
    required this.start,
    required this.end,
    this.averageHrv,
    this.averageHeartRate,
    this.lowestHeartRate,
    this.averageBreath,
    this.totalSleepSeconds,
    this.type,
  });

  static double? _num(Object? v) => v is num ? v.toDouble() : null;

  static OuraSleep? fromJson(Object? j) {
    if (j is! Map) return null;
    final s = DateTime.tryParse('${j['bedtime_start']}'), e = DateTime.tryParse('${j['bedtime_end']}');
    if (s == null || e == null || !e.isAfter(s)) return null;
    return OuraSleep(
      start: s.toUtc(),
      end: e.toUtc(),
      averageHrv: _num(j['average_hrv']),
      averageHeartRate: _num(j['average_heart_rate']),
      lowestHeartRate: _num(j['lowest_heart_rate']),
      averageBreath: _num(j['average_breath']),
      totalSleepSeconds: (j['total_sleep_duration'] as num?)?.toInt(),
      type: j['type'] as String?,
    );
  }

  Duration get inBed => end.difference(start);
}

class OuraSleepMerge {
  const OuraSleepMerge._();

  /// Name stored as [SleepSession.hrvSource] for HRV from the Oura API.
  static const hrvSource = 'oura-api';

  /// Short naps and deleted periods are ignored.
  static const minInBed = Duration(hours: 3);

  static Duration _overlap(DateTime a0, DateTime a1, DateTime b0, DateTime b1) {
    final s = a0.isAfter(b0) ? a0 : b0, e = a1.isBefore(b1) ? a1 : b1;
    return e.isAfter(s) ? e.difference(s) : Duration.zero;
  }

  /// Nights to save: each usable Oura period enriches the stored night it
  /// overlaps most (at least half of the shorter one), or becomes a new
  /// plain night. Returns only nights that changed.
  static List<SleepSession> merge(List<OuraSleep> oura, List<SleepSession> stored) {
    final out = <SleepSession>[];
    final used = <SleepSession>{};
    final periods = [for (final o in oura) if (o.type != 'deleted' && o.inBed >= minInBed) o]
      ..sort((a, b) => b.inBed.compareTo(a.inBed)); // longest first
    for (final o in periods) {
      SleepSession? match;
      var best = Duration.zero;
      for (final s in stored) {
        if (used.contains(s)) continue;
        final ov = _overlap(o.start, o.end, s.bedtime.toUtc(), s.wakeTime.toUtc());
        final shorter = o.inBed < s.totalTimeInBed ? o.inBed : s.totalTimeInBed;
        if (ov > best && ov * 2 >= shorter) {
          best = ov;
          match = s;
        }
      }
      if (match != null) {
        used.add(match);
        out.add(SleepSession(
          bedtime: match.bedtime,
          wakeTime: match.wakeTime,
          segments: match.segments,
          avgHeartRateBpm: match.avgHeartRateBpm ?? o.averageHeartRate?.round(),
          avgHrvMs: o.averageHrv?.round() ?? match.avgHrvMs,
          hrvSource: o.averageHrv != null ? hrvSource : match.hrvSource,
          minSpo2Percent: match.minSpo2Percent,
          avgSkinTempCelsius: match.avgSkinTempCelsius,
          avgRespiratoryRateBrpm: o.averageBreath ?? match.avgRespiratoryRateBrpm,
        ));
      } else {
        final slept = o.totalSleepSeconds == null ? o.inBed : Duration(seconds: o.totalSleepSeconds!);
        final end = slept < o.inBed ? o.start.add(slept) : o.end;
        out.add(SleepSession(
          bedtime: o.start,
          wakeTime: o.end,
          // Stages stay with Oura/Apple Health; one "asleep" block of
          // Oura's total sleep keeps the duration honest.
          segments: [SleepSegment(start: o.start, end: end, stage: SleepStage.light)],
          avgHeartRateBpm: o.averageHeartRate?.round(),
          avgHrvMs: o.averageHrv?.round(),
          hrvSource: o.averageHrv != null ? hrvSource : null,
          avgRespiratoryRateBrpm: o.averageBreath,
        ));
      }
    }
    return out;
  }
}
