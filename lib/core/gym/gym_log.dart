/// Gym sessions, kept on the phone (settings table, JSON). Gives the
/// guided session last time's weights and the progression its history.
library;

import 'dart:convert';

import '../storage/health_store.dart';
import 'progression.dart';
import 'splits.dart';

class GymSession {
  final DateTime at;
  final String splitId;
  final String dayId;

  /// exercise id → sets, in the order done.
  final Map<String, List<SetLog>> sets;

  const GymSession({required this.at, required this.splitId, required this.dayId, required this.sets});

  int get setCount => sets.values.fold(0, (a, s) => a + s.length);

  Map<String, Object?> toJson() => {
        'at': at.toUtc().toIso8601String(),
        'split': splitId,
        'day': dayId,
        'sets': {for (final e in sets.entries) e.key: [for (final s in e.value) s.toJson()]},
      };

  static GymSession? fromJson(Object? j) {
    if (j is! Map) return null;
    final at = DateTime.tryParse('${j['at']}');
    final sets = j['sets'];
    if (at == null || sets is! Map) return null;
    return GymSession(
      at: at,
      splitId: '${j['split']}',
      dayId: '${j['day']}',
      sets: {
        for (final e in sets.entries)
          if (e.value is List)
            '${e.key}': [for (final s in e.value as List) if (s is Map) SetLog.fromJson(s.cast<String, Object?>())],
      },
    );
  }
}

class GymLog {
  static const _sessionsKey = 'gym_sessions_v1';
  static const _splitKey = 'gym_split_v1';
  static const keep = 300;

  final HealthStore _store;
  GymLog(this._store);

  /// The settings store (warm-up switches live beside the log).
  HealthStore get store => _store;

  Future<List<GymSession>> sessions() async {
    try {
      final raw = await _store.readSetting(_sessionsKey);
      if (raw == null || raw.isEmpty) return const [];
      return [for (final j in jsonDecode(raw) as List) ?GymSession.fromJson(j)];
    } catch (_) {
      return const [];
    }
  }

  Future<void> add(GymSession s) async {
    final all = [...await sessions(), s]..sort((a, b) => a.at.compareTo(b.at));
    final kept = all.length > keep ? all.sublist(all.length - keep) : all;
    await _store.writeSetting(_sessionsKey, jsonEncode([for (final x in kept) x.toJson()]));
    await _store.writeSetting(_splitKey, jsonEncode({'split': s.splitId, 'last': s.dayId}));
  }

  /// One exercise's past sessions, oldest first.
  static List<List<SetLog>> historyOf(List<GymSession> all, String exerciseId) => [
        for (final s in all)
          if (s.sets[exerciseId]?.isNotEmpty ?? false) s.sets[exerciseId]!,
      ];

  /// The split the user follows and the day to do next (rotates A, B, C…).
  Future<({GymSplit split, GymDay next})?> current() async {
    try {
      final raw = await _store.readSetting(_splitKey);
      if (raw == null) return null;
      final j = jsonDecode(raw) as Map;
      final split = splitById('${j['split']}');
      if (split == null) return null;
      return (split: split, next: nextDay(split, '${j['last']}'));
    } catch (_) {
      return null;
    }
  }

  static GymDay nextDay(GymSplit split, String? lastDayId) {
    final i = split.days.indexWhere((d) => d.id == lastDayId);
    return split.days[(i + 1) % split.days.length];
  }
}
