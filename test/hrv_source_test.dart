/// HRV from different apps is never mixed: one source per night, and a
/// baseline built only from that source's nights.
import 'package:flutter_test/flutter_test.dart';
import 'package:health/health.dart' as hk;
import 'package:hux_app/core/meaning/baseline.dart';
import 'package:hux_app/core/ring/health_adapter/health_mappers.dart';
import 'package:hux_app/core/ring/ring_models.dart';
import 'package:hux_app/core/storage/sqlite_health_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

hk.HealthDataPoint _p(hk.HealthDataType type, DateTime from, {DateTime? to, num value = 0, String source = 'watch'}) =>
    hk.HealthDataPoint(
      uuid: 'p-${type.name}-$source-${from.microsecondsSinceEpoch}',
      value: hk.NumericHealthValue(numericValue: value),
      type: type,
      unit: hk.HealthDataUnit.UNKNOWN_UNIT,
      dateFrom: from,
      dateTo: to ?? from,
      sourcePlatform: hk.HealthPlatformType.appleHealth,
      sourceDeviceId: 'd',
      sourceId: source,
      sourceName: source,
    );

SleepSession _night(int daysAgo, int hrv, String? source) {
  final wake = DateTime.utc(2026, 12, 2, 1, 30).subtract(Duration(days: daysAgo));
  final bed = wake.subtract(const Duration(hours: 7));
  return SleepSession(
    bedtime: bed,
    wakeTime: wake,
    segments: [SleepSegment(start: bed, end: wake, stage: SleepStage.light)],
    avgHrvMs: hrv,
    hrvSource: source,
  );
}

void main() {
  test('a night takes HRV from the source with most readings only', () {
    final bed = DateTime.utc(2026, 12, 1, 17);
    final points = [
      _p(hk.HealthDataType.SLEEP_LIGHT, bed, to: bed.add(const Duration(hours: 7))),
    ];
    final hrv = [
      for (var i = 0; i < 3; i++) _p(hk.HealthDataType.HEART_RATE_VARIABILITY_SDNN, bed.add(Duration(hours: i + 1)), value: 40, source: 'Ring'),
      _p(hk.HealthDataType.HEART_RATE_VARIABILITY_SDNN, bed.add(const Duration(hours: 2)), value: 90, source: 'Watch'),
    ];
    final s = mapSleepSessions(points, hrvPoints: hrv).single.session;
    expect(s.avgHrvMs, 40); // the Watch's 90 is not averaged in
    expect(s.hrvSource, 'Ring');
  });

  test('the baseline uses only nights from the same HRV source (plus old unlabelled ones)', () {
    final nights = [
      for (var d = 1; d <= 4; d++) _night(d, 40, 'Ring'),
      for (var d = 5; d <= 8; d++) _night(d, 90, 'Watch'),
      _night(9, 42, null),
    ];
    expect(PersonalBaseline.fromSleepSessions(nights, hrvSource: 'Ring').medianHrvMs, 40);
    expect(PersonalBaseline.fromSleepSessions(nights, hrvSource: 'Watch').medianHrvMs, 90);
    // Sleep still counts every night.
    expect(PersonalBaseline.fromSleepSessions(nights, hrvSource: 'Ring').daysOfData, 9);
  });

  test('the HRV source is saved and read back', () async {
    sqfliteFfiInit();
    final store = await SqliteHealthStore.open(inMemoryDatabasePath, factory: databaseFactoryFfi);
    await store.deleteAllData();
    await store.saveSleepSessions([_night(1, 40, 'Ring')]);
    final back = await store.sleepSessionsBetween(DateTime.utc(2026, 11, 20), DateTime.utc(2026, 12, 3));
    expect(back.single.hrvSource, 'Ring');
    await store.close();
  });
}
