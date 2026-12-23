/// Settings "Tips you turned off": bring one type back, readable names,
/// and the calorie range shown on the Charge sheet.
import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/coach/card_ledger.dart';
import 'package:hux_app/core/storage/sqlite_health_store.dart';
import 'package:hux_app/screens/home/why_sheet.dart' show calorieRange;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);
  late SqliteHealthStore store;
  final now = DateTime(2026, 12, 15, 9);
  CardLedger ledger() => CardLedger(store, now: () => now);

  setUp(() async {
    store = await SqliteHealthStore.open(inMemoryDatabasePath, factory: databaseFactoryFfi);
  });

  test('turnOn brings back one stopped type and leaves the others off', () async {
    await ledger().dismissed('low_protein', DismissReason.stop);
    await ledger().dismissed('late_dinner', DismissReason.stop);
    expect(await ledger().off(), containsAll(['low_protein', 'late_dinner']));

    await ledger().turnOn('low_protein');
    expect(await ledger().off(), ['late_dinner']);
    expect(await ledger().canShow('low_protein'), isTrue);
  });

  test('every type has a readable name', () {
    for (final t in ['short_nights', 'bedtime_drift', 'steady_bedtime', 'skip', 'late_dinner', 'low_protein', 'steps_drop']) {
      expect(CardLedger.nameOf(t), isNot(contains('_')));
    }
    expect(CardLedger.typeOf('skip_lunch'), 'skip');
  });

  test('calories show as a rough range, never one exact number', () {
    expect(calorieRange(320), 'about 240–400 kcal');
    expect(calorieRange(0), '0 kcal');
  });
}
