/// Ultrahuman Partner API daily metrics → HUX nights. Pure Dart.
///
/// `GET /user_data/metrics?date=` returns `data.metric_data`: a list of
/// `{type, object}`. HUX reads only:
///  * `Sleep`: bedtime_start/end (Unix seconds), quick_metrics
///    (total_sleep, seconds), sleep_graph (stage blocks) and
///    respiratory_graph.gist_object.avg (breaths a minute);
///  * `avg_sleep_hrv`: the night's average HRV (RMSSD, ms).
/// Ultrahuman's own scores (Recovery Index, sleep score) are not copied, so
/// they are never mixed up with Charge. `sleep_rhr` is a resting heart rate
/// (lowest), not an average, so it isn't stored as one.
library;

import '../ring/ring_models.dart';

class UltrahumanNight {
  final DateTime start;
  final DateTime end;
  final Duration? asleep;
  final List<SleepSegment> stages;
  final double? hrvMs;
  final double? breathing;

  const UltrahumanNight({
    required this.start,
    required this.end,
    this.asleep,
    this.stages = const [],
    this.hrvMs,
    this.breathing,
  });

  Duration get inBed => end.difference(start);

  static double? _num(Object? v) => v is num ? v.toDouble() : null;
  static DateTime? _ts(Object? v) => v is num ? DateTime.fromMillisecondsSinceEpoch((v * 1000).round(), isUtc: true) : null;

  static SleepStage? _stage(Object? t) => switch (t) {
        'awake' => SleepStage.awake,
        'light_sleep' => SleepStage.light,
        'deep_sleep' => SleepStage.deep,
        'rem_sleep' => SleepStage.rem,
        _ => null,
      };

  /// One day's metrics response, or null when it holds no night.
  static UltrahumanNight? fromMetrics(Object? json) {
    if (json is! Map) return null;
    final data = json['data'];
    final list = data is Map ? data['metric_data'] : null;
    if (list is! List) return null;
    Map? obj(String type) {
      for (final m in list) {
        if (m is Map && m['type'] == type && m['object'] is Map) return m['object'] as Map;
      }
      return null;
    }

    final sleep = obj('Sleep');
    if (sleep == null) return null;
    final s = _ts(sleep['bedtime_start']), e = _ts(sleep['bedtime_end']);
    if (s == null || e == null || !e.isAfter(s)) return null;

    Duration? asleep;
    final quick = sleep['quick_metrics'];
    if (quick is List) {
      for (final q in quick) {
        if (q is Map && q['type'] == 'total_sleep' && q['value'] is num) {
          asleep = Duration(seconds: (q['value'] as num).round());
        }
      }
    }

    final stages = <SleepSegment>[];
    final graph = sleep['sleep_graph'];
    final blocks = graph is Map ? graph['data'] : null;
    if (blocks is List) {
      for (final b in blocks) {
        if (b is! Map) continue;
        final st = _stage(b['type']), a = _ts(b['start']), z = _ts(b['end']);
        if (st != null && a != null && z != null && z.isAfter(a)) stages.add(SleepSegment(start: a, end: z, stage: st));
      }
    }

    final resp = sleep['respiratory_graph'];
    final gist = resp is Map ? resp['gist_object'] : null;
    return UltrahumanNight(
      start: s,
      end: e,
      asleep: asleep,
      stages: stages,
      hrvMs: _num(obj('avg_sleep_hrv')?['value']),
      breathing: gist is Map ? _num(gist['avg']) : null,
    );
  }
}

class UltrahumanSleepMerge {
  const UltrahumanSleepMerge._();

  /// Stored as [SleepSession.hrvSource]: Ultrahuman's RMSSD gets its own baseline.
  static const hrvSource = 'ultrahuman-api';
  static const minInBed = Duration(hours: 3);

  static Duration _overlap(DateTime a0, DateTime a1, DateTime b0, DateTime b1) {
    final s = a0.isAfter(b0) ? a0 : b0, e = a1.isBefore(b1) ? a1 : b1;
    return e.isAfter(s) ? e.difference(s) : Duration.zero;
  }

  /// Nights to save; only nights that changed.
  static List<SleepSession> merge(List<UltrahumanNight> nights, List<SleepSession> stored) {
    final out = <SleepSession>[];
    final used = <SleepSession>{};
    for (final n in [for (final n in nights) if (n.inBed >= minInBed) n]) {
      SleepSession? match;
      var best = Duration.zero;
      for (final s in stored) {
        if (used.contains(s)) continue;
        final ov = _overlap(n.start, n.end, s.bedtime.toUtc(), s.wakeTime.toUtc());
        final shorter = n.inBed < s.totalTimeInBed ? n.inBed : s.totalTimeInBed;
        if (ov > best && ov * 2 >= shorter) {
          best = ov;
          match = s;
        }
      }
      final hrv = n.hrvMs?.round();
      if (match != null) {
        used.add(match);
        if (hrv == null && n.breathing == null) continue;
        out.add(SleepSession(
          bedtime: match.bedtime,
          wakeTime: match.wakeTime,
          segments: match.segments,
          avgHeartRateBpm: match.avgHeartRateBpm,
          avgHrvMs: hrv ?? match.avgHrvMs,
          hrvSource: hrv != null ? hrvSource : match.hrvSource,
          minSpo2Percent: match.minSpo2Percent,
          avgSkinTempCelsius: match.avgSkinTempCelsius,
          avgRespiratoryRateBrpm: n.breathing ?? match.avgRespiratoryRateBrpm,
          sourceIds: match.sourceIds,
        ));
      } else {
        // No night from the phone's health app: Ultrahuman's own stages
        // when it sent them, else one block of its total sleep.
        final slept = n.asleep ?? n.inBed;
        out.add(SleepSession(
          bedtime: n.start,
          wakeTime: n.end,
          segments: n.stages.isNotEmpty
              ? n.stages
              : [SleepSegment(start: n.start, end: slept < n.inBed ? n.start.add(slept) : n.end, stage: SleepStage.light)],
          avgHrvMs: hrv,
          hrvSource: hrv != null ? hrvSource : null,
          avgRespiratoryRateBrpm: n.breathing,
        ));
      }
    }
    return out;
  }
}
