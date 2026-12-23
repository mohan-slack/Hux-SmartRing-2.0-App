/// A night deleted in the source app (Apple Health / Health Connect) is
/// removed from HUX too: nights keep the ids of the samples they came from.
import 'package:flutter_test/flutter_test.dart';
import 'package:health/health.dart' as hk;
import 'package:hux_app/core/ring/health_adapter/health_kit_changes.dart';
import 'package:hux_app/core/ring/health_adapter/health_mappers.dart';
import 'package:hux_app/core/ring/ring_models.dart';
import 'package:hux_app/core/storage/sqlite_health_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

hk.HealthDataPoint _sleep(String uuid, DateTime from, DateTime to) => hk.HealthDataPoint(
      uuid: uuid,
      value: hk.NumericHealthValue(numericValue: 0),
      type: hk.HealthDataType.SLEEP_LIGHT,
      unit: hk.HealthDataUnit.UNKNOWN_UNIT,
      dateFrom: from,
      dateTo: to,
      sourcePlatform: hk.HealthPlatformType.appleHealth,
      sourceDeviceId: 'd',
      sourceId: 'ring',
      sourceName: 'ring',
    );

SleepSession _night(DateTime bed, List<String> ids) => SleepSession(
      bedtime: bed,
      wakeTime: bed.add(const Duration(hours: 7)),
      segments: [SleepSegment(start: bed, end: bed.add(const Duration(hours: 7)), stage: SleepStage.light)],
      sourceIds: ids,
    );

void main() {
  test('a mapped night remembers its sample ids', () {
    final bed = DateTime.utc(2026, 12, 1, 17);
    final s = mapSleepSessions([
      _sleep('A', bed, bed.add(const Duration(hours: 3))),
      _sleep('B', bed.add(const Duration(hours: 3)), bed.add(const Duration(hours: 7))),
    ]).single.session;
    expect(s.sourceIds, ['A', 'B']);
  });

  test('deleting by sample id removes only that night', () async {
    sqfliteFfiInit();
    final store = await SqliteHealthStore.open(inMemoryDatabasePath, factory: databaseFactoryFfi);
    await store.deleteAllData();
    final n1 = DateTime.utc(2026, 11, 29, 17), n2 = DateTime.utc(2026, 11, 30, 17);
    await store.saveSleepSessions([_night(n1, ['A', 'B']), _night(n2, ['C'])]);
    expect(await store.deleteSleepBySourceIds({'B', 'zzz'}), 1);
    expect(await store.deleteSleepBySourceIds(const {}), 0);
    final left = await store.sleepSessionsBetween(DateTime.utc(2026, 11, 28), DateTime.utc(2026, 12, 2));
    expect(left.single.bedtime, n2);
    expect(left.single.sourceIds, ['C']);
    await store.close();
  });

  test('iPhone reply carries the deleted ids', () {
    final r = HealthKitChanges.parse({'first': false, 'deleted': true, 'deletedIds': ['X', 'Y', 3]});
    expect(r!.deletedIds, {'X', 'Y'});
  });
}
