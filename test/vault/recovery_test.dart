/// Recovery check-ins: angles, robust capture, week-1 comparison.
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/storage/sqlite_health_store.dart';
import 'package:hux_app/core/vault/mirror_anchors.dart';
import 'package:hux_app/core/vault/recovery.dart';
import 'package:hux_app/core/vault/vault_crypto.dart';
import 'package:hux_app/core/vault/vault_models.dart';
import 'package:hux_app/core/vault/vault_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// A side-on leg with the knee bent [deg] degrees from straight.
Map<String, BodyPoint> leg(double deg) {
  const hip = Offset(0.5, 0.4), knee = Offset(0.5, 0.6);
  final r = deg * math.pi / 180;
  final ankle = knee + Offset(math.sin(r) * 0.2, math.cos(r) * 0.2);
  return {
    'leftHip': const BodyPoint(hip, 0.9),
    'leftKnee': const BodyPoint(knee, 0.9),
    'leftAnkle': BodyPoint(ankle, 0.9),
  };
}

void main() {
  test('angles', () {
    expect(RecoveryMath.angleAt(const Offset(0, 0), const Offset(1, 0), const Offset(1, 1)), closeTo(90, 1e-9));
    expect(RecoveryMath.bodyValue(RecoveryKind.kneeBend, BodySide.left, leg(0)), closeTo(0, 1e-6));
    expect(RecoveryMath.bodyValue(RecoveryKind.kneeBend, BodySide.left, leg(95)), closeTo(95, 1e-6));
    // Unsure points give no value.
    expect(RecoveryMath.bodyValue(RecoveryKind.kneeBend, BodySide.right, leg(95)), isNull);
  });

  test('a try keeps its furthest bend, but one wild frame cannot set it', () {
    final c = RecoveryCapture(RecoveryKind.kneeBend, side: BodySide.left);
    for (var t = 0; t < RecoveryCapture.tries; t++) {
      for (var i = 0; i < RecoveryCapture.defaultTryFrames; i++) {
        // Bend up to ~100°, plus one 170° glitch per try.
        c.feed(i == 10 ? 170 : (i % 30) * 100 / 29);
      }
    }
    final e = c.result(DateTime(2026, 11, 18))!;
    expect(e.value, closeTo(100, 4));
    expect(e.quality, 1);
  });

  test('unusable frames do not count', () {
    final c = RecoveryCapture(RecoveryKind.noseLine);
    for (var i = 0; i < 20; i++) {
      c.feed(null);
    }
    expect(c.progress, 0);
    expect(c.done, isFalse);
  });

  test('neck turn: each way separately', () {
    final n = NeckTurnCapture();
    for (var i = 0; i < RecoveryCapture.tries * RecoveryCapture.defaultTryFrames; i++) {
      n.feed(40);
      n.feed(-60);
    }
    expect(n.done, isTrue);
    final now = DateTime(2026, 11, 18);
    expect(n.left.result(now)!.value, 40);
    expect(n.right.result(now)!.value, 60);
  });

  test('nose line and face balance', () {
    final lm = List<Offset>.filled(478, const Offset(0.5, 0.5));
    lm[MirrorAnchors.forehead] = const Offset(0.5, 0.2);
    lm[MirrorAnchors.chin] = const Offset(0.5, 0.8);
    lm[MirrorAnchors.noseBridge] = const Offset(0.5, 0.4);
    lm[MirrorAnchors.noseTip] = const Offset(0.5, 0.5);
    expect(RecoveryMath.noseLine(lm), closeTo(0, 1e-9));
    lm[MirrorAnchors.noseTip] = Offset(0.5 + 0.1 * math.tan(10 * math.pi / 180), 0.5);
    expect(RecoveryMath.noseLine(lm)!.abs(), closeTo(10, 1e-6));

    for (final (r, l) in [(33, 263), (133, 362), (61, 291), (234, 454), (50, 280), (172, 397)]) {
      lm[r] = const Offset(0.4, 0.5);
      lm[l] = const Offset(0.6, 0.5);
    }
    expect(RecoveryMath.faceBalance(lm), closeTo(100, 1e-9));
    lm[61] = const Offset(0.3, 0.6); // one mouth corner further out
    expect(RecoveryMath.faceBalance(lm)!, lessThan(100));
  });

  test('week 1 comparison respects measuring noise', () {
    RecoveryEntry e(double v, int day) => RecoveryEntry(kind: RecoveryKind.kneeBend, side: BodySide.left, value: v, at: DateTime(2026, 11, day));
    expect(RecoverySeries(RecoveryKind.kneeBend, BodySide.left, [e(90, 1)]).trend, RecoveryTrend.first);
    expect(RecoverySeries(RecoveryKind.kneeBend, BodySide.left, [e(90, 1), e(94, 8)]).trend, RecoveryTrend.same);
    final better = RecoverySeries(RecoveryKind.kneeBend, BodySide.left, [e(90, 1), e(104, 8)]);
    expect(better.trend, RecoveryTrend.better);
    expect(better.changeLabel, '+14° since week 1');
    expect(better.nextDue, DateTime(2026, 11, 15));
    // Nose line: closer to 0 is better.
    RecoveryEntry n(double v, int day) => RecoveryEntry(kind: RecoveryKind.noseLine, value: v, at: DateTime(2026, 11, day));
    expect(RecoverySeries(RecoveryKind.noseLine, null, [n(8, 1), n(3, 8)]).trend, RecoveryTrend.better);
  });

  test('check-ins are stored encrypted with the vault and grouped', () async {
    sqfliteFfiInit();
    final store = await SqliteHealthStore.open(inMemoryDatabasePath, factory: databaseFactoryFfi);
    await store.deleteAllData();
    final v = VaultService(store, AesGcmVaultCipher.withKey(List<int>.filled(32, 9)), MemoryVaultFiles());
    await v.addRecovery([
      RecoveryEntry(kind: RecoveryKind.kneeBend, side: BodySide.left, value: 90, at: DateTime(2026, 11, 1)),
      RecoveryEntry(kind: RecoveryKind.kneeBend, side: BodySide.left, value: 104, at: DateTime(2026, 11, 8)),
      RecoveryEntry(kind: RecoveryKind.neckTurn, side: BodySide.right, value: 60, at: DateTime(2026, 11, 8)),
    ]);
    final series = (await v.load()).recoverySeries;
    expect(series.map((s) => s.label), ['Left knee bend', 'Right neck turn']);
    expect(series.first.entries.length, 2);
    await v.deleteRecovery(series.first.latest);
    expect((await v.load()).recoverySeries.first.entries.length, 1);
    await store.close();
  });
}
