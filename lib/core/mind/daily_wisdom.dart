/// Daily Wisdom and breathing: which verse today, which verse for a
/// feeling, the "lived it" tick, and the breathing rhythm. Pure Dart
/// apart from the small log kept in settings.
library;

import 'dart:convert';

import '../storage/health_store.dart';
import 'gita_verses.dart';

class DailyWisdom {
  const DailyWisdom._();

  static int _dayNumber(DateTime d) => DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/ 86400000;

  /// Today's verse: the same all day, a different one each day, going
  /// through every verse before repeating. On a low day (low Charge or a
  /// short night) it comes from the gentler "rest" verses.
  static GitaVerse forDay(DateTime day, {bool lowDay = false}) {
    final pool = lowDay ? [for (final v in gitaVerses) if (v.tags.contains('rest')) v] : gitaVerses;
    return pool[_dayNumber(day) % pool.length];
  }

  /// One verse for how the user feels.
  static GitaVerse forFeeling(Feeling f) =>
      gitaVerses.firstWhere((v) => v.tags.contains(f.tag), orElse: () => gitaVerses.first);
}

/// "I lived it" ticks, by day. Only verse ids and dates; nothing else.
class WisdomLog {
  static const _key = 'wisdom_lived_v1';
  static const keepDays = 120;

  final HealthStore _store;
  WisdomLog(this._store);

  static String _day(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<Map<String, String>> _load() async {
    try {
      final j = jsonDecode(await _store.readSetting(_key) ?? '{}');
      return {if (j is Map) for (final e in j.entries) if (e.value is String) '${e.key}': e.value as String};
    } catch (_) {
      return {};
    }
  }

  Future<bool> livedOn(DateTime day) async => (await _load()).containsKey(_day(day));

  Future<void> setLived(DateTime day, GitaVerse verse, bool lived) async {
    final all = await _load();
    if (lived) {
      all[_day(day)] = verse.id;
    } else {
      all.remove(_day(day));
    }
    final cutoff = _day(day.subtract(const Duration(days: keepDays)));
    all.removeWhere((k, _) => k.compareTo(cutoff) < 0);
    await _store.writeSetting(_key, jsonEncode(all));
  }

  /// Days ticked in the last [days] days, including [today].
  Future<int> livedCount(DateTime today, {int days = 7}) async {
    final all = await _load();
    var n = 0;
    for (var i = 0; i < days; i++) {
      if (all.containsKey(_day(today.subtract(Duration(days: i))))) n++;
    }
    return n;
  }
}

enum BreathPhase { inhale, exhale }

/// Slow breathing: in for 4 seconds, out for 6 (about 6 breaths a minute).
class BreathPattern {
  final int inSeconds;
  final int outSeconds;

  const BreathPattern({this.inSeconds = 4, this.outSeconds = 6});

  static const calm = BreathPattern();

  int get cycleMs => (inSeconds + outSeconds) * 1000;

  BreathPhase phaseAt(int elapsedMs) =>
      elapsedMs % cycleMs < inSeconds * 1000 ? BreathPhase.inhale : BreathPhase.exhale;

  /// 0 = smallest circle, 1 = biggest: grows while breathing in, shrinks out.
  double sizeAt(int elapsedMs) {
    final t = elapsedMs % cycleMs;
    final inMs = inSeconds * 1000;
    return t < inMs ? t / inMs : 1 - (t - inMs) / (outSeconds * 1000);
  }

  int breathsIn(Duration d) => d.inMilliseconds ~/ cycleMs;
}
