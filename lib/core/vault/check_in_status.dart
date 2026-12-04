/// Progress tab's "check-ins" strip: shown only while a recovery or Face
/// check is active (a check-in in the last [activeDays] days).
///
/// Lines say how things are going in plain words, never which body part
/// or what was measured: the details stay behind the Health Records lock.
/// Pure Dart.
library;

import '../face/face_check.dart';
import 'recovery.dart';
import 'vault_service.dart';

class CheckInStatus {
  /// Recovery: measures tracked, and how many are better than week 1.
  final int measures;
  final int better;
  final DateTime? recoveryDue;

  /// Face check: overall trend since week 1 (null before 2 scans).
  final FaceTrend? faceTrend;
  final DateTime? faceDue;

  const CheckInStatus({this.measures = 0, this.better = 0, this.recoveryDue, this.faceTrend, this.faceDue});

  static const activeDays = 28;
  static const everyDays = 7;

  bool get recoveryActive => recoveryDue != null;
  bool get faceActive => faceDue != null;
  bool get isEmpty => !recoveryActive && !faceActive;

  static CheckInStatus of(VaultData data, DateTime now) {
    bool active(DateTime at) => now.difference(at).inDays < activeDays;

    final series = [for (final s in data.recoverySeries) if (active(s.latest.at)) s];
    DateTime? recoveryDue;
    if (series.isNotEmpty) {
      final last = series.map((s) => s.latest.at).reduce((a, b) => a.isAfter(b) ? a : b);
      recoveryDue = last.add(const Duration(days: everyDays));
    }

    final faces = data.faceChecks;
    FaceTrend? faceTrend;
    DateTime? faceDue;
    if (faces.isNotEmpty && active(faces.last.at)) {
      faceDue = faces.last.at.add(const Duration(days: FaceCheckSeries.everyDays));
      if (faces.length >= 2) faceTrend = FaceCheckSeries.trendOf(faces.first, faces.last);
    }

    return CheckInStatus(
      measures: series.length,
      better: series.where((s) => s.trend == RecoveryTrend.better).length,
      recoveryDue: recoveryDue,
      faceTrend: faceTrend,
      faceDue: faceDue,
    );
  }

  /// "Today", "Tomorrow", "Thu", or "Overdue".
  static String when(DateTime due, DateTime now) {
    final d = DateTime(due.year, due.month, due.day).difference(DateTime(now.year, now.month, now.day)).inDays;
    if (d < 0) return 'overdue';
    if (d == 0) return 'today';
    if (d == 1) return 'tomorrow';
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return days[due.weekday - 1];
  }

  String? recoveryLine(DateTime now) {
    final due = recoveryDue;
    if (due == null) return null;
    final how = measures == 1
        ? (better == 1 ? 'better than week 1' : 'tracking')
        : 'better on $better of $measures';
    return 'Recovery: $how · next check-in ${when(due, now)}';
  }

  String? faceLine(DateTime now) {
    final due = faceDue;
    if (due == null) return null;
    final how = switch (faceTrend) {
      FaceTrend.slimmer => 'slimmer since week 1',
      FaceTrend.fuller => 'fuller since week 1',
      FaceTrend.steady => 'steady since week 1',
      null => 'week 1 saved',
    };
    return 'Face check: $how · next scan ${when(due, now)}';
  }
}
