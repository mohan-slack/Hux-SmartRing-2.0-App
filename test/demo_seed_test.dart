/// Demo seed: runs once, labels everything as demo, gives Gym and
/// Health Records something to show.
import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/demo/demo_seed.dart';
import 'package:hux_app/core/gym/gym_log.dart';
import 'package:hux_app/core/storage/sqlite_health_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  test('off unless asked for', () => expect(demoSeedEnabled, isFalse));

  test('gym sessions once; next day follows the rotation', () async {
    final store = await SqliteHealthStore.open(inMemoryDatabasePath, factory: databaseFactoryFfi);
    final now = DateTime(2026, 12, 10, 9);
    expect(await DemoSeed.run(store: store, now: now), isTrue);
    expect(await DemoSeed.run(store: store, now: now), isFalse);

    final log = GymLog(store);
    expect(await log.sessions(), hasLength(3));
    final cur = await log.current();
    expect(cur!.split.id, 'full_body');
    expect(cur.next.id, 'fb_b');
  });
}
