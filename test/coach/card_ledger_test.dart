/// Proactive card rules: daily cap, cooldown, dismiss reasons, auto-off.
import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/coach/card_ledger.dart';
import 'package:hux_app/core/storage/sqlite_health_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);
  late SqliteHealthStore store;
  var now = DateTime(2026, 12, 15, 9);
  CardLedger ledger() => CardLedger(store, now: () => now);

  setUp(() async {
    store = await SqliteHealthStore.open(inMemoryDatabasePath, factory: databaseFactoryFfi);
    now = DateTime(2026, 12, 15, 9);
  });

  test('at most 3 different cards a day; one already shown keeps showing', () async {
    for (final id in ['late_dinner', 'low_protein', 'steps_drop']) {
      expect(await ledger().canShow(id), isTrue);
      await ledger().shown(id);
    }
    expect(await ledger().canShow('short_nights'), isFalse);
    expect(await ledger().canShow('late_dinner'), isTrue, reason: 'same card, same day');
  });

  test('a type waits 20 hours before showing again', () async {
    await ledger().shown('late_dinner');
    now = now.add(const Duration(days: 1, hours: -6)); // 18 h later, next day
    expect(await ledger().canShow('late_dinner'), isFalse);
    now = now.add(const Duration(hours: 3)); // 21 h
    expect(await ledger().canShow('late_dinner'), isTrue);
  });

  test('skipped-meal cards are one type', () {
    expect(CardLedger.typeOf('skip_breakfast'), CardLedger.typeOf('skip_lunch'));
  });

  test('"No time today" waits until tomorrow; "Stop" mutes for 30 days', () async {
    await ledger().dismissed('low_protein', DismissReason.noTime);
    expect(await ledger().canShow('low_protein'), isFalse);
    now = DateTime(2026, 12, 16, 8);
    expect(await ledger().canShow('low_protein'), isTrue);

    await ledger().dismissed('steps_drop', DismissReason.stop);
    now = now.add(const Duration(days: 29));
    expect(await ledger().canShow('steps_drop'), isFalse);
    expect(await ledger().off(), contains('steps_drop'));
    now = now.add(const Duration(days: 2));
    expect(await ledger().canShow('steps_drop'), isTrue);
  });

  test('a type almost never used switches itself off; reset turns it back on', () async {
    for (var d = 0; d < 10; d++) {
      now = DateTime(2026, 12, 1 + d, 9);
      await ledger().shown('bedtime_drift');
      if (d == 0) await ledger().accepted('bedtime_drift');
    }
    now = DateTime(2026, 12, 20, 9);
    expect(await ledger().canShow('bedtime_drift'), isFalse, reason: '1 of 10 accepted');
    await ledger().reset();
    expect(await ledger().canShow('bedtime_drift'), isTrue);
  });
}
