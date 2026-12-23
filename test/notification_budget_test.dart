/// The reminder budget: never more than iOS can hold, medicines first.
/// Run with: flutter test test/notification_budget_test.dart

import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/nudges/notification_budget.dart';
import 'package:hux_app/core/nudges/notifier.dart';
import 'package:hux_app/core/nudges/nudge_planner.dart';
import 'package:hux_app/core/nudges/sit_planner.dart';
import 'package:hux_app/core/storage/health_store.dart';

class _Settings implements HealthStore {
  final m = <String, String>{};
  @override
  Future<String?> readSetting(String key) async => m[key];
  @override
  Future<void> writeSetting(String key, String value) async => m[key] = value;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Os implements Notifier, PendingSource {
  final pending = <int>{};
  @override
  Future<void> init() async {}
  @override
  Future<bool> requestPermission() async => true;
  @override
  Future<void> scheduleDaily(DailyNudge n) async => pending.add(n.id);
  @override
  Future<void> scheduleWeekly(WeeklyNudge n) async => pending.add(n.id);
  @override
  Future<void> scheduleOnce({required int id, required DateTime at, required String title, required String body}) async =>
      pending.add(id);
  @override
  Future<void> cancel(int id) async => pending.remove(id);
  @override
  Future<void> cancelAll() async => pending.clear();
  @override
  Future<Set<int>> pendingIds() async => {...pending};
}

void main() {
  final now = DateTime(2026, 12, 2, 9);
  late _Os os;
  late _Settings store;
  late BudgetNotifier b;

  setUp(() {
    os = _Os();
    store = _Settings();
    b = BudgetNotifier(os, store, now: () => now);
  });

  Future<void> once(int id, int hoursAhead) =>
      b.scheduleOnce(id: id, at: now.add(Duration(hours: hoursAhead)), title: 't', body: 'b');

  test('tiers: medicines, user times, vault notes, nudges', () {
    expect(BudgetNotifier.tierOf(NudgeIds.medicineDailyBase), 0);
    expect(BudgetNotifier.tierOf(18500), 0);
    expect(BudgetNotifier.tierOf(NudgeIds.wakeNow), 1);
    expect(BudgetNotifier.tierOf(NudgeIds.followUpBase), 2);
    expect(BudgetNotifier.tierOf(NudgeIds.walkLunch), 3);
  });

  test('never more than the cap reach the OS', () async {
    for (var i = 0; i < 80; i++) {
      await once(5000 + i, 1 + i);
    }
    expect(os.pending.length, BudgetNotifier.maxPending);
    expect(await b.pendingCount(), BudgetNotifier.maxPending);
    // The furthest-away nudges were the ones left out.
    expect(os.pending.contains(5000), isTrue);
    expect(os.pending.contains(5079), isFalse);
    expect((await b.dropped()).length, 20);
  });

  test('medicines push out nudges, never the other way round', () async {
    await b.scheduleDaily(const DailyNudge(id: NudgeIds.walkLunch, at: TimeOfDayHm(13, 20), title: 't', body: 'b'));
    for (var i = 0; i < BudgetNotifier.maxPending - 1; i++) {
      await once(6000 + i, 2 + i);
    }
    expect(os.pending.length, BudgetNotifier.maxPending);
    // A medicine one-off arrives: a nudge one-off (furthest) makes room.
    await b.scheduleOnce(id: 18100, at: now.add(const Duration(hours: 100)), title: 'Medicine', body: 'b');
    expect(os.pending.contains(18100), isTrue);
    expect(os.pending.contains(6000 + BudgetNotifier.maxPending - 2), isFalse);
    expect(os.pending.length, BudgetNotifier.maxPending);
  });

  test('when only medicines are left, the furthest medicine waits for the next re-plan', () async {
    for (var i = 0; i < BudgetNotifier.maxPending; i++) {
      await once(18500 + i, 1 + i);
    }
    await once(18100, 500);
    expect(os.pending.contains(18100), isFalse);
    expect(await b.dropped(), [18100]);
  });

  test('delivered one-offs free their slot; cancel and reconcile keep the ledger true', () async {
    await once(7001, 1);
    await b.scheduleDaily(const DailyNudge(id: NudgeIds.walkDinner, at: TimeOfDayHm(20, 20), title: 't', body: 'b'));
    expect(await b.pendingCount(), 2);

    final later = BudgetNotifier(os, store, now: () => now.add(const Duration(hours: 2)));
    expect(await later.pendingCount(), 1); // 7001 has fired

    await b.cancel(NudgeIds.walkDinner);
    expect(await b.pendingCount(), 1);

    os.pending.remove(7001); // removed outside HUX
    await b.reconcile();
    expect(await b.pendingCount(), 0);
  });

  test('past one-offs are not scheduled', () async {
    await b.scheduleOnce(id: 7002, at: now.subtract(const Duration(minutes: 1)), title: 't', body: 'b');
    expect(os.pending, isEmpty);
  });

  test('reminder health for the check screen', () async {
    for (var i = 0; i < BudgetNotifier.maxPending; i++) {
      await once(18500 + i, 1 + i);
    }
    await once(18100, 500); // a far medicine waits
    await b.scheduleDaily(const DailyNudge(id: NudgeIds.walkLunch, at: TimeOfDayHm(13, 20), title: 't', body: 'b'));
    final h = await BudgetNotifier.healthIn(store, now: now);
    expect(h.pending, BudgetNotifier.maxPending);
    expect(h.droppedMedicines, 1);
    expect(h.droppedOther, 1);
    expect(h.ok, isFalse);
    await BudgetNotifier.clearDroppedIn(store);
    expect((await BudgetNotifier.healthIn(store, now: now)).ok, isTrue);
  });
}

