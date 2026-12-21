/// WHOOP sleeps and recoveries (API v2) merged into HUX's stored nights.
/// Pure Dart.
///
/// A WHOOP night ENRICHES the stored night it overlaps (from Apple Health
/// or Health Connect) with WHOOP's HRV (RMSSD), breathing rate and skin
/// temperature. With no such night, a plain night is made from WHOOP's
/// times and total sleep. WHOOP's own Recovery score is not copied:
/// HUX's Charge is its own, and the two must not be mixed up.
library;

import '../ring/ring_models.dart';

class WhoopNight {
  final String id;
  final DateTime start;
  final DateTime end;
  final bool nap;

  /// Asleep time (light + slow wave + REM), when WHOOP has scored it.
  final Duration? asleep;
  final double? respiratoryRate;

  /// From the matching recovery (joined by sleep id).
  final double? hrvRmssdMs;
  final double? skinTempC;

  const WhoopNight({
    required this.id,
    required this.start,
    required this.end,
    this.nap = false,
    this.asleep,
    this.respiratoryRate,
    this.hrvRmssdMs,
    this.skinTempC,
  });

  Duration get inBed => end.difference(start);

  static double? _num(Object? v) => v is num ? v.toDouble() : null;

  /// One record of `GET /v2/activity/sleep`.
  static WhoopNight? fromSleepJson(Object? j) {
    if (j is! Map) return null;
    final id = j['id'];
    final s = DateTime.tryParse('${j['start']}'), e = DateTime.tryParse('${j['end']}');
    if (id is! String || s == null || e == null || !e.isAfter(s)) return null;
    final score = j['score_state'] == 'SCORED' && j['score'] is Map ? j['score'] as Map : null;
    final st = score?['stage_summary'];
    Duration? asleep;
    if (st is Map) {
      final ms = [st['total_light_sleep_time_milli'], st['total_slow_wave_sleep_time_milli'], st['total_rem_sleep_time_milli']];
      if (ms.every((m) => m is num)) asleep = Duration(milliseconds: ms.fold<num>(0, (a, m) => a + (m as num)).round());
    }
    return WhoopNight(
      id: id,
      start: s.toUtc(),
      end: e.toUtc(),
      nap: j['nap'] == true,
      asleep: asleep,
      respiratoryRate: _num(score?['respiratory_rate']),
    );
  }

  /// HRV and skin temperature from one record of `GET /v2/recovery`,
  /// keyed by its `sleep_id`. Unscored or calibrating recoveries are skipped.
  static MapEntry<String, ({double? hrv, double? skinTemp})>? recoveryFromJson(Object? j) {
    if (j is! Map || j['sleep_id'] is! String || j['score_state'] != 'SCORED' || j['score'] is! Map) return null;
    final sc = j['score'] as Map;
    if (sc['user_calibrating'] == true) return null;
    return MapEntry(j['sleep_id'] as String, (hrv: _num(sc['hrv_rmssd_milli']), skinTemp: _num(sc['skin_temp_celsius'])));
  }

  WhoopNight withRecovery(({double? hrv, double? skinTemp})? r) => r == null
      ? this
      : WhoopNight(
          id: id,
          start: start,
          end: end,
          nap: nap,
          asleep: asleep,
          respiratoryRate: respiratoryRate,
          hrvRmssdMs: r.hrv,
          skinTempC: r.skinTemp,
        );
}

class WhoopSleepMerge {
  const WhoopSleepMerge._();

  /// Stored as [SleepSession.hrvSource]: WHOOP's RMSSD gets its own baseline.
  static const hrvSource = 'whoop-api';

  /// Short sleeps and naps are ignored.
  static const minInBed = Duration(hours: 3);

  static Duration _overlap(DateTime a0, DateTime a1, DateTime b0, DateTime b1) {
    final s = a0.isAfter(b0) ? a0 : b0, e = a1.isBefore(b1) ? a1 : b1;
    return e.isAfter(s) ? e.difference(s) : Duration.zero;
  }

  /// Nights to save; only nights that changed.
  static List<SleepSession> merge(List<WhoopNight> whoop, List<SleepSession> stored) {
    final out = <SleepSession>[];
    final used = <SleepSession>{};
    final nights = [for (final w in whoop) if (!w.nap && w.inBed >= minInBed) w]
      ..sort((a, b) => b.inBed.compareTo(a.inBed));
    for (final w in nights) {
      SleepSession? match;
      var best = Duration.zero;
      for (final s in stored) {
        if (used.contains(s)) continue;
        final ov = _overlap(w.start, w.end, s.bedtime.toUtc(), s.wakeTime.toUtc());
        final shorter = w.inBed < s.totalTimeInBed ? w.inBed : s.totalTimeInBed;
        if (ov > best && ov * 2 >= shorter) {
          best = ov;
          match = s;
        }
      }
      final hrv = w.hrvRmssdMs?.round();
      if (match != null) {
        used.add(match);
        if (hrv == null && w.respiratoryRate == null && w.skinTempC == null) continue;
        out.add(SleepSession(
          bedtime: match.bedtime,
          wakeTime: match.wakeTime,
          segments: match.segments,
          avgHeartRateBpm: match.avgHeartRateBpm,
          avgHrvMs: hrv ?? match.avgHrvMs,
          hrvSource: hrv != null ? hrvSource : match.hrvSource,
          minSpo2Percent: match.minSpo2Percent,
          avgSkinTempCelsius: w.skinTempC ?? match.avgSkinTempCelsius,
          avgRespiratoryRateBrpm: w.respiratoryRate ?? match.avgRespiratoryRateBrpm,
          sourceIds: match.sourceIds,
        ));
      } else {
        final slept = w.asleep ?? w.inBed;
        final end = slept < w.inBed ? w.start.add(slept) : w.end;
        out.add(SleepSession(
          bedtime: w.start,
          wakeTime: w.end,
          // Stage timeline stays in WHOOP; one block of WHOOP's total
          // asleep time keeps the duration honest.
          segments: [SleepSegment(start: w.start, end: end, stage: SleepStage.light)],
          avgHrvMs: hrv,
          hrvSource: hrv != null ? hrvSource : null,
          avgSkinTempCelsius: w.skinTempC,
          avgRespiratoryRateBrpm: w.respiratoryRate,
        ));
      }
    }
    return out;
  }
}
