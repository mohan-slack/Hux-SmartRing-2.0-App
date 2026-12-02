/// Health Connect change tokens: a night that arrives late, or a
/// deletion, widens how far back sleep is re-read (never past 29 days).
import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/ring/health_adapter/health_kit_changes.dart';
import 'package:hux_app/core/ring/health_adapter/health_store_ring_adapter.dart';

void main() {
  final now = DateTime.utc(2026, 12, 2, 3);
  final since = DateTime.utc(2026, 12, 1, 18, 30); // local midnight IST

  test('no changes: the usual look-back', () {
    expect(HealthStoreRingAdapter.sleepWindowStart(since: since, now: now),
        since.subtract(HealthStoreRingAdapter.sleepLookBack));
  });

  test('a night that arrived late (3 days ago) is re-read', () {
    final late = DateTime.utc(2026, 11, 28, 17);
    expect(HealthStoreRingAdapter.sleepWindowStart(since: since, now: now, earliestChange: late),
        late.subtract(const Duration(hours: 1)));
  });

  test('a change inside the usual window changes nothing', () {
    expect(HealthStoreRingAdapter.sleepWindowStart(since: since, now: now, earliestChange: since),
        since.subtract(HealthStoreRingAdapter.sleepLookBack));
  });

  test('a deletion re-reads the last 7 days', () {
    expect(HealthStoreRingAdapter.sleepWindowStart(since: since, now: now, hadDeletions: true),
        now.subtract(HealthStoreRingAdapter.deletionCatchUp));
  });

  test('never further back than Health Connect allows', () {
    expect(
        HealthStoreRingAdapter.sleepWindowStart(since: since, now: now, earliestChange: DateTime.utc(2026, 9, 1)),
        now.subtract(HealthStoreRingAdapter.maxCatchUp));
  });

  test('iPhone reply: first call and errors mean "read as usual"', () {
    expect(HealthKitChanges.parse(null), isNull);
    expect(HealthKitChanges.parse({'first': true}), isNull);
    final r = HealthKitChanges.parse({'first': false, 'deleted': true, 'earliestMs': 1764633600000});
    expect(r!.deleted, isTrue);
    expect(r.earliest, DateTime.fromMillisecondsSinceEpoch(1764633600000, isUtc: true));
    final none = HealthKitChanges.parse({'first': false, 'deleted': false});
    expect(none!.earliest, isNull);
    expect(none.deleted, isFalse);
  });
}
