/// Running distance, pace and splits from phone GPS. Pure Dart.
///
/// Privacy: points are used live and dropped. Only the totals are kept
/// (distance, time, a split per kilometre) — never the route or where
/// the user ran.
///
/// Accuracy: phone GPS drifts, most at the start and near buildings. Points
/// worse than [maxAccuracyM] and jumps faster than [maxSpeedMs] are
/// ignored, so distance tends to read a little short, not long. HUX shows
/// it as GPS distance and never claims more until the measured-route test
/// in the plan passes.
library;

import 'dart:convert';
import 'dart:math';

import '../storage/health_store.dart';

class GpsPoint {
  final double lat;
  final double lon;

  /// Horizontal accuracy in metres (smaller is better).
  final double accuracyM;
  final DateTime at;

  const GpsPoint(this.lat, this.lon, this.accuracyM, this.at);
}

/// Distance in metres between two points (haversine).
double metresBetween(double lat1, double lon1, double lat2, double lon2) {
  const r = 6371000.0;
  double rad(double d) => d * pi / 180;
  final dLat = rad(lat2 - lat1), dLon = rad(lon2 - lon1);
  final a = sin(dLat / 2) * sin(dLat / 2) + cos(rad(lat1)) * cos(rad(lat2)) * sin(dLon / 2) * sin(dLon / 2);
  return 2 * r * asin(min(1.0, sqrt(a)));
}

class RunTracker {
  /// Points less accurate than this are ignored.
  static const maxAccuracyM = 25.0;

  /// Faster than ~29 km/h is a GPS jump, not a runner.
  static const maxSpeedMs = 8.0;

  /// Moves shorter than this are treated as standing still (jitter).
  static const minStepM = 2.0;

  /// Pace is measured over this much recent time.
  static const paceWindow = Duration(seconds: 60);

  double _metres = 0;
  GpsPoint? _last;
  bool _paused = false;
  int _goodPoints = 0;

  /// Session seconds at each whole kilometre crossed.
  final List<int> _kmAt = [];

  /// (session seconds, metres so far) for the pace window.
  final List<(int, double)> _recent = [];

  double get metres => _metres;
  bool get hasFix => _goodPoints > 0;

  /// Seconds per kilometre for each finished kilometre.
  List<int> get splits => [for (var i = 0; i < _kmAt.length; i++) _kmAt[i] - (i == 0 ? 0 : _kmAt[i - 1])];

  /// Pause: the next point starts a new line (no distance across the gap).
  void pause() {
    _paused = true;
    _last = null;
  }

  void resume() => _paused = false;

  /// Adds one point; [sessionSeconds] is the session clock (pauses excluded).
  void add(GpsPoint p, int sessionSeconds) {
    if (_paused || p.accuracyM > maxAccuracyM || p.accuracyM <= 0) return;
    _goodPoints++;
    final last = _last;
    if (last == null) {
      _last = p;
      return;
    }
    final d = metresBetween(last.lat, last.lon, p.lat, p.lon);
    final dt = p.at.difference(last.at).inMilliseconds / 1000;
    if (dt <= 0) return;
    if (d / dt > maxSpeedMs) return; // a jump: keep the old anchor
    if (d < minStepM) return; // jitter: wait for real movement
    final before = _metres;
    _metres += d;
    _last = p;
    if (_metres ~/ 1000 > before ~/ 1000) _kmAt.add(sessionSeconds);
    _recent.add((sessionSeconds, _metres));
    _recent.removeWhere((e) => sessionSeconds - e.$1 > paceWindow.inSeconds);
  }

  /// Current pace in seconds per km over the last minute, or null.
  int? currentPace() {
    if (_recent.length < 2) return null;
    final (t0, m0) = _recent.first;
    final (t1, m1) = _recent.last;
    final dm = m1 - m0;
    if (t1 - t0 < 20 || dm < 30) return null;
    return ((t1 - t0) / dm * 1000).round();
  }

  /// Average pace over the session, seconds per km, or null below 200 m.
  int? averagePace(int sessionSeconds) => _metres < 200 ? null : (sessionSeconds / _metres * 1000).round();
}

/// "6:05 /km".
String paceLabel(int secondsPerKm) =>
    '${secondsPerKm ~/ 60}:${(secondsPerKm % 60).toString().padLeft(2, '0')} /km';

/// "2.34 km" (or "640 m" under 1 km).
String distanceLabel(double metres) =>
    metres < 1000 ? '${(metres / 10).round() * 10} m' : '${(metres / 1000).toStringAsFixed(2)} km';

/// One finished run: totals only, no route.
class RunRecord {
  final DateTime at;
  final String planId;
  final int seconds;
  final double metres;
  final List<int> splits;

  const RunRecord({required this.at, required this.planId, required this.seconds, required this.metres, this.splits = const []});

  Map<String, Object?> toJson() =>
      {'at': at.toUtc().toIso8601String(), 'p': planId, 's': seconds, 'm': metres.round(), 'k': splits};

  static RunRecord? fromJson(Object? j) {
    if (j is! Map) return null;
    final at = DateTime.tryParse('${j['at']}');
    final s = j['s'], m = j['m'];
    if (at == null || s is! int || m is! num) return null;
    return RunRecord(
      at: at,
      planId: '${j['p'] ?? ''}',
      seconds: s,
      metres: m.toDouble(),
      splits: [if (j['k'] is List) for (final x in j['k'] as List) if (x is int) x],
    );
  }
}

class RunLog {
  static const _key = 'run_log_v1';
  static const keepDays = 400;

  /// Below this a run isn't saved (GPS never really started).
  static const minMetres = 100.0;

  final HealthStore _store;
  final DateTime Function() _now;

  RunLog(this._store, {DateTime Function()? now}) : _now = now ?? DateTime.now;

  Future<List<RunRecord>> all() async {
    try {
      final raw = jsonDecode(await _store.readSetting(_key) ?? '[]');
      return [if (raw is List) for (final r in raw) if (RunRecord.fromJson(r) case final x?) x];
    } catch (_) {
      return [];
    }
  }

  Future<void> add(RunRecord r) async {
    if (r.metres < minMetres) return;
    final cutoff = _now().subtract(const Duration(days: keepDays));
    final runs = [...await all(), r]..removeWhere((x) => x.at.isBefore(cutoff));
    await _store.writeSetting(_key, jsonEncode([for (final x in runs) x.toJson()]));
  }
}
