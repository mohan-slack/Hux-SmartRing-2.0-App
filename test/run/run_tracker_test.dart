/// GPS runs: distance, splits and pace from points; bad points ignored;
/// only totals saved.
import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/run/run_tracker.dart';
import 'package:hux_app/core/storage/sqlite_health_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  final t0 = DateTime.utc(2026, 12, 17, 1);
  // ~1 m of latitude in degrees.
  const m = 1 / 111195.0;

  /// A straight run north at [speed] m/s, one point every 5 s.
  List<GpsPoint> run(int seconds, double speed, {double acc = 5}) => [
        for (var s = 0; s <= seconds; s += 5) GpsPoint(12.97 + s * speed * m, 77.59, acc, t0.add(Duration(seconds: s))),
      ];

  test('haversine: 1 km north is about 1000 m', () {
    expect(metresBetween(12.97, 77.59, 12.97 + 1000 * m, 77.59), closeTo(1000, 1));
  });

  test('a 6:00 /km run: distance, one split and pace', () {
    final tr = RunTracker();
    for (final p in run(420, 1000 / 360)) {
      tr.add(p, p.at.difference(t0).inSeconds);
    }
    expect(tr.metres, closeTo(1166.7, 2));
    expect(tr.splits.single, closeTo(360, 5));
    expect(tr.currentPace(), closeTo(360, 5));
    expect(paceLabel(tr.averagePace(420)!), startsWith('6:0'));
  });

  test('inaccurate points and GPS jumps are ignored', () {
    final tr = RunTracker();
    final pts = run(60, 3);
    tr.add(pts[0], 0);
    tr.add(GpsPoint(pts[1].lat, pts[1].lon, 80, pts[1].at), 5); // poor accuracy
    tr.add(GpsPoint(pts[1].lat + 500 * m, pts[1].lon, 5, pts[1].at), 5); // 500 m in 5 s
    for (final p in pts.skip(2)) {
      tr.add(p, p.at.difference(t0).inSeconds);
    }
    expect(tr.metres, closeTo(180, 2));
  });

  test('no distance counted across a pause', () {
    final tr = RunTracker();
    final first = run(60, 3);
    for (final p in first) {
      tr.add(p, p.at.difference(t0).inSeconds);
    }
    tr.pause();
    // Walked 300 m during the pause.
    final later = GpsPoint(first.last.lat + 300 * m, 77.59, 5, first.last.at.add(const Duration(minutes: 2)));
    tr.add(later, 60);
    tr.resume();
    tr.add(later, 60);
    tr.add(GpsPoint(later.lat + 15 * m, 77.59, 5, later.at.add(const Duration(seconds: 5))), 65);
    expect(tr.metres, closeTo(195, 2));
  });

  test('labels', () {
    expect(distanceLabel(640), '640 m');
    expect(distanceLabel(3214), '3.21 km');
    expect(paceLabel(375), '6:15 /km');
  });

  test('RunLog keeps totals only; tiny runs are not saved', () async {
    sqfliteFfiInit();
    final store = await SqliteHealthStore.open(inMemoryDatabasePath, factory: databaseFactoryFfi);
    await store.deleteAllData();
    final log = RunLog(store, now: () => t0);
    await log.add(RunRecord(at: t0, planId: 'zero_to_5k', seconds: 600, metres: 50));
    await log.add(RunRecord(at: t0, planId: 'zero_to_5k', seconds: 1800, metres: 4210, splits: const [400, 410, 395, 402]));
    final all = await log.all();
    expect(all.single.metres, 4210);
    expect(all.single.splits, [400, 410, 395, 402]);
    expect((await store.readSetting('run_log_v1'))!.contains('lat'), isFalse);
    await store.close();
  });
}
