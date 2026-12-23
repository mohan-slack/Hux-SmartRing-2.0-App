import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/face/face_check.dart';
import 'package:hux_app/core/storage/sqlite_health_store.dart';
import 'package:hux_app/core/vault/face3d.dart';
import 'package:hux_app/core/vault/vault_crypto.dart';
import 'package:hux_app/core/vault/vault_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// A synthetic face-frame mesh (metres): a forehead patch, two cheek
/// patches, and rows spanning the given widths at cheek and jaw height.
FaceScan3D face({double cheekW = 0.140, double jawW = 0.110, double cheekZ = -0.020}) {
  final v = <double>[];
  void p(double x, double y, double z) => v.addAll([x, y, z]);
  for (var i = 0; i < 20; i++) {
    final t = i / 19;
    p(-0.025 + 0.05 * t, 0.06, 0.0); // forehead
    p(0.035 + 0.02 * t, -0.025, cheekZ); // left cheek
    p(-0.055 + 0.02 * t, -0.025, cheekZ); // right cheek
    p(-cheekW / 2 + cheekW * t, -0.02, cheekZ); // cheek-level row (same depth as the cheeks)
    p(-jawW / 2 + jawW * t, -0.07, -0.04); // jaw-level row
  }
  for (var i = 0; i < 30; i++) {
    p(0, 0.1 + i * 0.001, -0.01); // filler so length >= 100
  }
  return FaceScan3D(v);
}

void main() {
  sqfliteFfiInit();
  final t0 = DateTime(2026, 12, 1, 7);

  test('metrics read widths and fullness in mm', () {
    final m = FaceMetrics.of(face())!;
    expect(m.cheekWidthMm, closeTo(140, 0.01));
    expect(m.jawWidthMm, closeTo(110, 0.01));
    expect(m.fullnessMm, closeTo(-20, 0.01));
  });

  test('not a face: null', () => expect(FaceMetrics.of(const FaceScan3D([0, 0, 0])), isNull));

  test('repeat check grades the two halves', () {
    final good = FaceCheck.fromHalves(face(), face(cheekW: 0.1405), at: t0)!;
    expect(good.repeatMm, closeTo(0.5, 0.01));
    expect(good.quality, FaceQuality.reliable);
    expect(FaceCheck.fromHalves(face(), face(cheekW: 0.1415), at: t0)!.quality, FaceQuality.fair);
    expect(FaceCheck.fromHalves(face(), face(cheekW: 0.144), at: t0)!.quality, FaceQuality.retake);
  });

  FaceCheck scan(DateTime at, {double cheekW = 0.140, double jawW = 0.110, double cheekZ = -0.020}) =>
      FaceCheck.fromHalves(face(cheekW: cheekW, jawW: jawW, cheekZ: cheekZ), face(cheekW: cheekW, jawW: jawW, cheekZ: cheekZ),
          at: at)!;

  test('first scan is week 1, never a verdict', () {
    const s = FaceCheckSeries([]);
    expect(s.headline(scan(t0)), startsWith('Week 1 saved'));
    expect(s.sinceStart(scan(t0)), isNull);
  });

  test('slimmer, fuller and steady use a 1 mm noise floor', () {
    final s = FaceCheckSeries([scan(t0)]);
    final week2 = t0.add(const Duration(days: 7));
    // cheek -3, jaw -3, fullness -1.5 (cheeks sink back) => about 2.5 mm slimmer
    final slim = scan(week2, cheekW: 0.137, jawW: 0.107, cheekZ: -0.0215);
    expect(FaceCheckSeries.trendOf(s.latest!, slim), FaceTrend.slimmer);
    expect(s.headline(slim), 'About 2.5 mm slimmer than your last scan.');
    expect(FaceCheckSeries.trendOf(s.latest!, scan(week2, cheekW: 0.1405)), FaceTrend.steady);
    expect(FaceCheckSeries.trendOf(s.latest!, scan(week2, cheekW: 0.144, jawW: 0.114)), FaceTrend.fuller);
  });

  test('since week 1 appears from the third scan', () {
    final s = FaceCheckSeries([scan(t0), scan(t0.add(const Duration(days: 7)), cheekW: 0.138)]);
    final third = scan(t0.add(const Duration(days: 14)), cheekW: 0.135, jawW: 0.106);
    expect(s.sinceStart(third), contains('Since week 1'));
  });

  test('short sleep adds a puffiness note', () {
    final c = FaceCheck.fromHalves(face(), face(), at: t0, shortSleep: true)!;
    expect(FaceCheckSeries.puffinessNote(c), contains('slept less than 6 hours'));
    expect(FaceCheckSeries.puffinessNote(scan(t0)), isNull);
  });

  test('json round trip', () {
    final c = FaceCheck.fromHalves(face(), face(cheekW: 0.1403), at: t0, shortSleep: true)!;
    final back = FaceCheck.fromJson(c.toJson())!;
    expect(back.metrics.cheekWidthMm, closeTo(c.metrics.cheekWidthMm, 0.01));
    expect(back.repeatMm, closeTo(c.repeatMm, 0.01));
    expect(back.shortSleep, isTrue);
    expect(back.at, t0);
  });

  test('colour map: per-area depth, change since week 1, kept in json', () {
    final week1 = scan(t0);
    final later = scan(t0.add(const Duration(days: 14)), cheekZ: -0.0225);
    expect(week1.metrics.zones.keys, containsAll([FaceZone.leftUpperCheek, FaceZone.rightLowerCheek]));
    expect(week1.metrics.zones.containsKey(FaceZone.leftTemple), isFalse, reason: 'no points there in this mesh');
    final ch = FaceCheckSeries.zoneChanges(week1, later);
    expect(ch[FaceZone.leftLowerCheek], closeTo(-2.5, 0.01));
    final back = FaceCheck.fromJson(later.toJson())!;
    expect(back.metrics.zones[FaceZone.leftLowerCheek], closeTo(later.metrics.zones[FaceZone.leftLowerCheek]!, 0.01));
  });

  test('scans saved before the map have no areas and still load', () {
    final old = FaceCheck.fromJson({'at': t0.toUtc().toIso8601String(), 'm': {'cw': 140, 'jw': 110, 'fu': -20}, 'rp': 0.4})!;
    expect(old.metrics.zones, isEmpty);
    expect(FaceCheckSeries.zoneChanges(old, scan(t0)), isEmpty);
  });

  test('saved encrypted in Health Records, included in backups, removable', () async {
    final store = await SqliteHealthStore.open(inMemoryDatabasePath, factory: databaseFactoryFfi);
    await store.deleteAllData();
    final v = VaultService(store, AesGcmVaultCipher.withKey(List<int>.filled(32, 9)), MemoryVaultFiles(), now: () => t0);
    await v.addFaceCheck(scan(t0));
    expect((await v.load()).faceChecks, hasLength(1));
    // The JSON key with its quotes: base64 ciphertext never contains '"',
    // while a bare 'cw' can appear in it by chance (that made this flaky).
    expect((await store.readSetting(VaultService.blobKey))!.contains('"cw"'), isFalse, reason: 'encrypted');

    final bytes = await v.makeBackup('backup pass', iterations: 2000);
    final other = VaultService(store, AesGcmVaultCipher.withKey(List<int>.filled(32, 10)), MemoryVaultFiles(), now: () => t0);
    await other.restoreBackup(await other.readBackup(Uint8List.fromList(bytes), 'backup pass'));
    expect((await other.load()).faceChecks.single.at, t0);

    await other.deleteFaceCheck(t0);
    expect((await other.load()).faceChecks, isEmpty);
  });
}
