import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/vault/recovery.dart';

void main() {
  final at = DateTime(2026, 12, 22, 9);

  test('method is saved and read back; old entries count as MediaPipe', () {
    final e = RecoveryEntry(kind: RecoveryKind.faceBalance, value: 98.8, at: at, method: RecoveryEntry.methodGnm);
    final back = RecoveryEntry.fromJson(e.toJson())!;
    expect(back.method, RecoveryEntry.methodGnm);
    expect(back.label, 'Face balance (v2)');
    final old = RecoveryEntry.fromJson({'kind': 'faceBalance', 'value': 97.0, 'at': at.toUtc().toIso8601String()})!;
    expect(old.method, RecoveryEntry.methodMediaPipe);
    expect(old.label, 'Face balance');
    expect(RecoveryEntry(kind: RecoveryKind.noseLine, value: 1, at: at).toJson().containsKey('m'), isFalse);
  });

  test('different methods never share a week 1', () {
    final series = RecoverySeries.group([
      RecoveryEntry(kind: RecoveryKind.faceBalance, value: 97, at: at),
      RecoveryEntry(kind: RecoveryKind.faceBalance, value: 98.9, at: at.add(const Duration(days: 7)), method: RecoveryEntry.methodGnm),
      RecoveryEntry(kind: RecoveryKind.faceBalance, value: 98.7, at: at.add(const Duration(days: 14)), method: RecoveryEntry.methodGnm),
    ]);
    expect(series.length, 2);
    final gnm = series.firstWhere((s) => s.latest.method == RecoveryEntry.methodGnm);
    expect(gnm.entries.length, 2);
    expect(gnm.baseline.value, 98.9);
  });

  test('a GNM capture finishes with fewer frames and is marked GNM', () {
    final c = RecoveryCapture(RecoveryKind.noseLine,
        tryFrames: RecoveryCapture.gnmTryFrames, method: RecoveryEntry.methodGnm);
    for (var i = 0; i < RecoveryCapture.tries * RecoveryCapture.gnmTryFrames; i++) {
      c.feed(0.5 + (i % 3) * 0.1);
    }
    expect(c.done, isTrue);
    final r = c.result(at)!;
    expect(r.method, RecoveryEntry.methodGnm);
    expect(r.value, closeTo(0.6, 1e-9));
  });
}
