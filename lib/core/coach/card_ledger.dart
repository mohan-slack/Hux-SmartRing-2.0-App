/// Rules for every card HUX puts in front of you without being asked
/// ("Coach noticed" now; more card types later):
///
///  * At most [dailyCap] different cards a day.
///  * Each card type at most once every [cooldown].
///  * Why you dismissed it changes what happens next:
///      not now     → that card hides for 3 days (CoachNudgeStore)
///      no time     → that type waits until tomorrow
///      not useful  → counted against the type
///      stop these  → that type is muted for [muteDays] days
///  * A type you almost never use (under [cullBelow] accepted after
///    [minShowsForCull] showings) switches itself off.
///
/// Everything stays on the phone (settings table). Pure logic + storage.
library;

import 'dart:convert';

import '../storage/health_store.dart';

enum DismissReason { notNow, noTime, notUseful, stop }

extension DismissReasonLabel on DismissReason {
  String get label => switch (this) {
        DismissReason.notNow => 'Not now',
        DismissReason.noTime => 'No time today',
        DismissReason.notUseful => 'Not useful',
        DismissReason.stop => 'Stop tips like this',
      };
}

class CardStats {
  int shown;
  int accepted;
  int notUseful;
  DateTime? lastShown;
  DateTime? mutedUntil;
  DateTime? snoozedUntil;

  CardStats({this.shown = 0, this.accepted = 0, this.notUseful = 0, this.lastShown, this.mutedUntil, this.snoozedUntil});

  Map<String, Object?> toJson() => {
        's': shown,
        'a': accepted,
        'n': notUseful,
        if (lastShown != null) 'ls': lastShown!.toUtc().toIso8601String(),
        if (mutedUntil != null) 'mu': mutedUntil!.toUtc().toIso8601String(),
        if (snoozedUntil != null) 'su': snoozedUntil!.toUtc().toIso8601String(),
      };

  static CardStats fromJson(Object? j) {
    if (j is! Map) return CardStats();
    int n(Object? x) => x is num ? x.toInt() : 0;
    return CardStats(
      shown: n(j['s']),
      accepted: n(j['a']),
      notUseful: n(j['n']),
      lastShown: DateTime.tryParse('${j['ls']}'),
      mutedUntil: DateTime.tryParse('${j['mu']}'),
      snoozedUntil: DateTime.tryParse('${j['su']}'),
    );
  }
}

class CardLedger {
  static const _key = 'card_ledger_v1';
  static const dailyCap = 3;
  static const cooldown = Duration(hours: 20);
  static const muteDays = 30;
  static const minShowsForCull = 10;
  static const cullBelow = 0.2;

  final HealthStore _store;
  final DateTime Function() _now;

  CardLedger(this._store, {DateTime Function()? now}) : _now = now ?? DateTime.now;

  /// Card type from a card id: "skip_breakfast" → "skip" (one type,
  /// several meals); others are their own type.
  static String typeOf(String id) => id.startsWith('skip_') ? 'skip' : id;

  Future<Map<String, CardStats>> _load() async {
    try {
      final raw = await _store.readSetting(_key);
      if (raw == null || raw.isEmpty) return {};
      final j = jsonDecode(raw) as Map<String, Object?>;
      return {for (final e in j.entries) e.key: CardStats.fromJson(e.value)};
    } catch (_) {
      return {};
    }
  }

  Future<void> _save(Map<String, CardStats> all) =>
      _store.writeSetting(_key, jsonEncode({for (final e in all.entries) e.key: e.value.toJson()}));

  static bool _sameDay(DateTime a, DateTime b) {
    final x = a.toLocal(), y = b.toLocal();
    return x.year == y.year && x.month == y.month && x.day == y.day;
  }

  static bool _culled(CardStats s) => s.shown >= minShowsForCull && s.accepted / s.shown < cullBelow;

  /// Whether a card of [id]'s type may be shown now.
  Future<bool> canShow(String id) async {
    final now = _now();
    final all = await _load();
    final s = all[typeOf(id)] ?? CardStats();
    if (s.mutedUntil != null && now.isBefore(s.mutedUntil!)) return false;
    if (s.snoozedUntil != null && now.isBefore(s.snoozedUntil!)) return false;
    if (_culled(s)) return false;
    final shownToday = s.lastShown != null && _sameDay(s.lastShown!, now);
    // Already on screen today: keep showing it (Home reloads often).
    if (shownToday) return true;
    if (s.lastShown != null && now.difference(s.lastShown!) < cooldown) return false;
    final others = all.values.where((x) => x.lastShown != null && _sameDay(x.lastShown!, now)).length;
    return others < dailyCap;
  }

  /// Counts a showing once per type per day.
  Future<void> shown(String id) async {
    final now = _now();
    final all = await _load();
    final s = all.putIfAbsent(typeOf(id), CardStats.new);
    if (s.lastShown != null && _sameDay(s.lastShown!, now)) return;
    s
      ..shown += 1
      ..lastShown = now;
    await _save(all);
  }

  Future<void> accepted(String id) async {
    final all = await _load();
    all.putIfAbsent(typeOf(id), CardStats.new).accepted += 1;
    await _save(all);
  }

  Future<void> dismissed(String id, DismissReason reason) async {
    final now = _now();
    final all = await _load();
    final s = all.putIfAbsent(typeOf(id), CardStats.new);
    switch (reason) {
      case DismissReason.notNow:
        break; // the card itself hides for a few days (CoachNudgeStore)
      case DismissReason.noTime:
        final local = now.toLocal();
        s.snoozedUntil = DateTime(local.year, local.month, local.day + 1);
      case DismissReason.notUseful:
        s.notUseful += 1;
      case DismissReason.stop:
        s.mutedUntil = now.add(const Duration(days: muteDays));
    }
    await _save(all);
  }

  /// Types muted or switched off, for Settings ("Tips you turned off").
  Future<List<String>> off() async {
    final now = _now();
    return [
      for (final e in (await _load()).entries)
        if ((e.value.mutedUntil != null && now.isBefore(e.value.mutedUntil!)) || _culled(e.value)) e.key,
    ];
  }

  /// Turns every type back on and clears its history.
  Future<void> reset() => _store.writeSetting(_key, '{}');

  /// Turns one type back on (clears its mute and its history).
  Future<void> turnOn(String type) async {
    final all = await _load()..remove(type);
    await _save(all);
  }

  /// A readable name for a card type, for Settings.
  static String nameOf(String type) => switch (type) {
        'short_nights' => 'Short nights',
        'bedtime_drift' => 'Bedtime drifting later',
        'steady_bedtime' => 'Steady bedtime (nice pattern)',
        'skip' => 'Skipped meals',
        'late_dinner' => 'Late dinners',
        'low_protein' => 'Low protein',
        'steps_drop' => 'Steps dropping',
        _ => type.replaceAll('_', ' '),
      };
}
