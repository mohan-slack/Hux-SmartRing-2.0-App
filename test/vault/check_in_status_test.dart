/// Progress strip: shown only while a recovery or Face check is active.
import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/face/face_check.dart';
import 'package:hux_app/core/vault/check_in_status.dart';
import 'package:hux_app/core/vault/recovery.dart';
import 'package:hux_app/core/vault/vault_models.dart';
import 'package:hux_app/core/vault/vault_service.dart';

void main() {
  final now = DateTime(2026, 12, 4, 10); // a Friday

  RecoveryEntry tape(double cm, DateTime at) =>
      RecoveryEntry(kind: RecoveryKind.ankleGirth, side: BodySide.left, value: cm, at: at);
  FaceCheck face(double cheek, DateTime at) => FaceCheck(
        at: at,
        metrics: FaceMetrics(cheekWidthMm: cheek, jawWidthMm: 110, fullnessMm: -20),
        repeatMm: 0.4,
      );

  test('nothing active: no strip', () {
    expect(CheckInStatus.of(VaultData.empty, now).isEmpty, isTrue);
  });

  test('an old recovery (over 4 weeks) is not active', () {
    final s = CheckInStatus.of(VaultData(recovery: [tape(26, DateTime(2026, 10, 1))]), now);
    expect(s.isEmpty, isTrue);
  });

  test('recovery line: how many measures improved and when next', () {
    final s = CheckInStatus.of(
      VaultData(recovery: [tape(26, DateTime(2026, 11, 20)), tape(24.5, DateTime(2026, 11, 30))]),
      now,
    );
    expect(s.measures, 1);
    expect(s.better, 1);
    expect(s.recoveryLine(now), 'Recovery: better than week 1 · next check-in Mon');
  });

  test('face line: trend since week 1, overdue when late', () {
    final s = CheckInStatus.of(
      VaultData(faceChecks: [face(140, DateTime(2026, 11, 13, 8)), face(137, DateTime(2026, 11, 20, 8))]),
      now,
    );
    expect(s.faceTrend, FaceTrend.slimmer);
    expect(s.faceLine(now), 'Face check: slimmer since week 1 · next scan overdue');
  });

  test('lines never name a body part or a number', () {
    final s = CheckInStatus.of(VaultData(recovery: [tape(26, DateTime(2026, 12, 1))]), now);
    expect(s.recoveryLine(now), isNot(contains('nkle')));
    expect(s.recoveryLine(now), isNot(contains('cm')));
  });
}
