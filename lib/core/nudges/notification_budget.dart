/// A hard cap on scheduled reminders, with medicines first.
///
/// iOS keeps at most 64 pending notification requests per app and drops
/// the rest without telling the app. With the user plus family members
/// on several medicines, HUX can ask for more than that. This wrapper
/// keeps a ledger of what is pending and, when a new reminder would go
/// over [maxPending], drops the least important one instead:
///
///   tier 0  medicines
///   tier 1  times the user set (wake alarm, morning briefing, journey wake)
///   tier 2  Health Vault follow-ups and medicine-expiry notes
///   tier 3  everything else (walk, caffeine, weekly check-in, ...)
///
/// Within a tier, the one-off furthest in the future goes first (it is
/// re-planned on the next app open anyway); repeating reminders go last.
/// What was dropped is remembered for the "reminder health" check.
library;

import 'dart:async';
import 'dart:convert';

import '../storage/health_store.dart';
import 'notifier.dart';
import 'nudge_planner.dart';
import 'sit_planner.dart';

/// Optional: a notifier that can list what the OS really holds.
abstract class PendingSource {
  Future<Set<int>> pendingIds();
}

class _Entry {
  final int tier;

  /// Fire time for a one-off; null for a repeating reminder.
  final DateTime? at;
  const _Entry(this.tier, this.at);

  Map<String, Object?> toJson() => {'t': tier, if (at != null) 'a': at!.toUtc().toIso8601String()};
  static _Entry? fromJson(Object? j) {
    if (j is! Map || j['t'] is! int) return null;
    final a = j['a'];
    return _Entry(j['t'] as int, a is String ? DateTime.tryParse(a) : null);
  }
}

class BudgetNotifier implements Notifier, WakeNotifier {
  /// Apple's limit is 64; four spare for anything outside HUX's ledger.
  static const maxPending = 60;
  static const _ledgerKey = 'notif_ledger_v1';
  static const _droppedKey = 'notif_dropped_v1';

  final Notifier _inner;
  final HealthStore _store;
  final DateTime Function() _now;

  BudgetNotifier(this._inner, this._store, {DateTime Function()? now}) : _now = now ?? DateTime.now;

  static const _userTimed = {NudgeIds.morningBriefing, NudgeIds.journeyWake, ...NudgeIds.allWake};

  static int tierOf(int id) {
    if (NudgeIds.isMedicine(id)) return 0;
    if (_userTimed.contains(id)) return 1;
    if ((id >= NudgeIds.followUpBase && id < NudgeIds.followUpBase + 5) ||
        (id >= NudgeIds.cabinetBase && id < NudgeIds.cabinetBase + 5)) {
      return 2;
    }
    return 3;
  }

  // One change at a time: ledger read-modify-write must not interleave.
  Future<void> _queue = Future.value();
  Future<T> _serial<T>(Future<T> Function() job) {
    final c = Completer<T>();
    _queue = _queue.then((_) async {
      try {
        c.complete(await job());
      } catch (e, s) {
        c.completeError(e, s);
      }
    });
    return c.future;
  }

  Future<Map<int, _Entry>> _ledger() async {
    try {
      final raw = await _store.readSetting(_ledgerKey);
      if (raw == null || raw.isEmpty) return {};
      final m = jsonDecode(raw) as Map<String, Object?>;
      return {
        for (final e in m.entries)
          if (int.tryParse(e.key) case final int id)
            if (_Entry.fromJson(e.value) case final _Entry v) id: v,
      };
    } catch (_) {
      return {};
    }
  }

  Future<void> _save(Map<int, _Entry> l) =>
      _store.writeSetting(_ledgerKey, jsonEncode({for (final e in l.entries) '${e.key}': e.value.toJson()}));

  /// Ids dropped because the budget was full, oldest first (last 50).
  Future<List<int>> dropped() async {
    final raw = await _store.readSetting(_droppedKey);
    if (raw == null || raw.isEmpty) return const [];
    return [for (final s in raw.split(',')) if (int.tryParse(s) case final int id) id];
  }

  Future<void> _noteDropped(int id) async {
    final list = [...await dropped(), id];
    final kept = list.length > 50 ? list.sublist(list.length - 50) : list;
    await _store.writeSetting(_droppedKey, kept.join(','));
  }

  /// Clears the "dropped" list (after the user has seen it).
  Future<void> clearDropped() => _store.writeSetting(_droppedKey, '');

  /// For screens that only have the store: what the budget recorded.
  static Future<ReminderHealth> healthIn(HealthStore store, {DateTime? now}) async {
    final b = BudgetNotifier(_NoOs(), store, now: now == null ? null : () => now);
    return ReminderHealth(pending: await b.pendingCount(), dropped: await b.dropped());
  }

  static Future<void> clearDroppedIn(HealthStore store) => store.writeSetting(_droppedKey, '');

  /// How many reminders HUX believes are pending.
  Future<int> pendingCount() => _serial(() async => (await _pruned()).length);

  Future<Map<int, _Entry>> _pruned() async {
    final l = await _ledger();
    final now = _now();
    l.removeWhere((_, e) => e.at != null && !e.at!.isAfter(now));
    return l;
  }

  /// Picks what to drop: highest tier, then the furthest one-off, then a
  /// repeating one. Null only when the ledger is empty.
  static int? _victim(Map<int, _Entry> l) {
    int? best;
    _Entry? bestE;
    for (final e in l.entries) {
      final b = bestE;
      if (b == null) {
        best = e.key;
        bestE = e.value;
        continue;
      }
      final v = e.value;
      if (v.tier != b.tier) {
        if (v.tier > b.tier) {
          best = e.key;
          bestE = v;
        }
        continue;
      }
      // Same tier: one-offs before repeating; later one-off before earlier.
      final va = v.at, ba = b.at;
      if (va == null && ba != null) continue; // keep the one-off as victim
      if (ba == null && va != null) {
        best = e.key;
        bestE = v;
        continue;
      }
      if (va != null && ba != null && va.isAfter(ba)) {
        best = e.key;
        bestE = v;
      }
    }
    return best;
  }

  /// Adds [id] if it fits; returns false when [id] itself was dropped.
  Future<bool> _admit(int id, DateTime? at) async {
    final l = await _pruned();
    l[id] = _Entry(tierOf(id), at);
    while (l.length > maxPending) {
      final v = _victim(l);
      if (v == null) break;
      l.remove(v);
      await _noteDropped(v);
      if (v == id) {
        await _save(l);
        return false;
      }
      await _inner.cancel(v);
    }
    await _save(l);
    return true;
  }

  /// Drops ledger entries the OS no longer holds (delivered, or removed
  /// outside HUX). Call on app start when the notifier can list them.
  Future<void> reconcile() => _serial(() async {
        final inner = _inner;
        if (inner is! PendingSource) return;
        final real = await (inner as PendingSource).pendingIds();
        final l = await _pruned();
        l.removeWhere((id, _) => !real.contains(id));
        await _save(l);
      });

  @override
  Future<void> init() => _inner.init();

  @override
  Future<bool> requestPermission() => _inner.requestPermission();

  @override
  Future<void> scheduleDaily(DailyNudge nudge) => _serial(() async {
        if (await _admit(nudge.id, null)) await _inner.scheduleDaily(nudge);
      });

  @override
  Future<void> scheduleWeekly(WeeklyNudge nudge) => _serial(() async {
        if (await _admit(nudge.id, null)) await _inner.scheduleWeekly(nudge);
      });

  @override
  Future<void> scheduleOnce({required int id, required DateTime at, required String title, required String body}) =>
      _serial(() async {
        if (!at.isAfter(_now())) return;
        if (await _admit(id, at)) await _inner.scheduleOnce(id: id, at: at, title: title, body: body);
      });

  @override
  Future<bool> scheduleWake(DailyNudge nudge, {required bool chime}) => _serial(() async {
        if (!await _admit(nudge.id, null)) return false;
        final inner = _inner;
        if (inner is WakeNotifier) return (inner as WakeNotifier).scheduleWake(nudge, chime: chime);
        await inner.scheduleDaily(nudge);
        return false;
      });

  @override
  Future<void> cancel(int id) => _serial(() async {
        final l = await _ledger();
        if (l.remove(id) != null) await _save(l);
        await _inner.cancel(id);
      });

  @override
  Future<void> cancelAll() => _serial(() async {
        await _save({});
        await _inner.cancelAll();
      });
}

/// What the reminder budget knows, for the "Reminder check" screen.
class ReminderHealth {
  final int pending;

  /// Reminder ids dropped because the budget was full, oldest first.
  final List<int> dropped;
  const ReminderHealth({required this.pending, required this.dropped});

  int get droppedMedicines => dropped.where(NudgeIds.isMedicine).length;
  int get droppedOther => dropped.length - droppedMedicines;
  bool get ok => dropped.isEmpty;
}

/// A notifier that does nothing (read-only use of the ledger).
class _NoOs implements Notifier {
  @override
  Future<void> init() async {}
  @override
  Future<bool> requestPermission() async => false;
  @override
  Future<void> scheduleDaily(DailyNudge nudge) async {}
  @override
  Future<void> scheduleWeekly(WeeklyNudge nudge) async {}
  @override
  Future<void> scheduleOnce({required int id, required DateTime at, required String title, required String body}) async {}
  @override
  Future<void> cancel(int id) async {}
  @override
  Future<void> cancelAll() async {}
}

