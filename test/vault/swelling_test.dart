/// Swelling: tape-measure girth and the 3D face scan.
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/storage/health_store.dart';
import 'package:hux_app/core/vault/face3d.dart';
import 'package:hux_app/core/vault/recovery.dart';
import 'package:hux_app/core/vault/vault_crypto.dart';
import 'package:hux_app/core/vault/vault_models.dart';
import 'package:hux_app/core/vault/vault_service.dart';
import 'package:hux_app/screens/vault/swelling_screens.dart';
import 'package:material_ui/material_ui.dart';

class _SettingsStore implements HealthStore {
  final settings = <String, String>{};

  @override
  Future<String?> readSetting(String key) async => settings[key];

  @override
  Future<void> writeSetting(String key, String value) async {
    settings[key] = value;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A flat synthetic face: forehead 10 mm forward, left cheek 15 mm and
/// right cheek 18 mm behind the forehead, nose tip 3 mm to their left.
FaceScan3D _face({double leftCheekZ = -0.005}) {
  final xyz = <double>[];
  for (var i = 0; i <= 28; i++) {
    for (var j = 0; j <= 32; j++) {
      final x = -0.07 + i * 0.005, y = -0.08 + j * 0.005;
      final z = y > 0.04
          ? 0.010
          : (x > 0.025 && y < 0)
              ? leftCheekZ
              : (x < -0.025 && y < 0)
                  ? -0.008
                  : 0.0;
      xyz.addAll([x, y, z]);
    }
  }
  xyz.addAll([0.002, -0.01, 0.030, 0.004, -0.01, 0.029]);
  return FaceScan3D(xyz);
}

RecoverySeries _series(RecoveryKind k, List<double> values, {BodySide? side}) => RecoverySeries(k, side, [
      for (var i = 0; i < values.length; i++) RecoveryEntry(kind: k, side: side, value: values[i], at: DateTime(2026, 11, 1 + 7 * i)),
    ]);

void main() {
  group('FaceScan3D', () {
    test('cheek fullness is measured against the forehead, in mm', () {
      final f = _face();
      expect(f.cheek(left: true), closeTo(-15, 0.01));
      expect(f.cheek(left: false), closeTo(-18, 0.01));
    });

    test('a swollen cheek stands further forward', () {
      expect(_face(leftCheekZ: -0.002).cheek(left: true)!, greaterThan(_face().cheek(left: true)!));
    });

    test('nose tip offset from the midline', () {
      expect(_face().noseOffset, closeTo(3, 0.01));
    });

    test('too few points gives no number', () {
      const f = FaceScan3D([0, 0, 0]);
      expect(f.cheek(left: true), isNull);
      expect(f.noseOffset, isNull);
    });
  });

  group('swelling kinds', () {
    test('tape and depth kinds are routed away from the camera', () {
      expect(RecoveryKind.kneeGirth.byTape, isTrue);
      expect(RecoveryKind.cheekSwelling.byDepth, isTrue);
      expect(RecoveryKind.noseOffset.byDepth, isTrue);
      expect(RecoveryKind.kneeGirth.byDepth, isFalse);
    });

    test('format and signed change', () {
      expect(RecoveryKind.kneeGirth.format(40.04), '40.0 cm');
      expect(RecoveryKind.kneeGirth.formatChange(-1.5), '−1.5 cm');
      expect(RecoveryKind.cheekSwelling.formatChange(2), '+2.0 mm');
    });

    test('girth going down is better; within tape noise is the same', () {
      expect(_series(RecoveryKind.kneeGirth, [42, 40.5]).trend, RecoveryTrend.better);
      expect(_series(RecoveryKind.kneeGirth, [40, 41.5]).trend, RecoveryTrend.worse);
      expect(_series(RecoveryKind.kneeGirth, [40, 40.3]).trend, RecoveryTrend.same);
    });

    test('a cheek moving forward (less negative) is more swelling', () {
      expect(_series(RecoveryKind.cheekSwelling, [-15, -11], side: BodySide.left).trend, RecoveryTrend.worse);
      expect(_series(RecoveryKind.cheekSwelling, [-11, -15], side: BodySide.left).trend, RecoveryTrend.better);
    });

    test('nose offset improves towards the midline from either side', () {
      expect(_series(RecoveryKind.noseOffset, [3, -1]).trend, RecoveryTrend.better);
      expect(_series(RecoveryKind.noseOffset, [1, -3]).trend, RecoveryTrend.worse);
    });
  });

  group('swelling photos', () {
    test('photo id survives JSON and pairs week 1 with the latest', () {
      final a = RecoveryEntry(kind: RecoveryKind.kneeGirth, side: BodySide.left, value: 42, at: DateTime(2026, 11, 1), photoId: 'p1');
      final b = RecoveryEntry(kind: RecoveryKind.kneeGirth, side: BodySide.left, value: 41, at: DateTime(2026, 11, 8));
      final c = RecoveryEntry(kind: RecoveryKind.kneeGirth, side: BodySide.left, value: 40, at: DateTime(2026, 11, 15), photoId: 'p3');
      expect(RecoveryEntry.fromJson(a.toJson())!.photoId, 'p1');
      expect(RecoveryEntry.fromJson(b.toJson())!.photoId, isNull);
      final s = RecoverySeries(RecoveryKind.kneeGirth, BodySide.left, [a, b, c]);
      expect(s.photoPair!.$1.photoId, 'p1');
      expect(s.photoPair!.$2.photoId, 'p3');
      expect(s.lastPhotoId, 'p3');
      expect(RecoverySeries(RecoveryKind.kneeGirth, BodySide.left, [a, b]).photoPair, isNull);
    });

    test('photos are stored encrypted and removed with their check-in', () async {
      final files = MemoryVaultFiles();
      final vault = VaultService(_SettingsStore(), AesGcmVaultCipher.withKey(List<int>.filled(32, 5)), files);
      final jpeg = Uint8List.fromList(List<int>.generate(64, (i) => i));
      final id = await vault.savePhoto(jpeg);
      expect(files.files[id], isNot(equals(jpeg)));
      expect(await vault.page(id), jpeg);

      final e = RecoveryEntry(kind: RecoveryKind.calfGirth, side: BodySide.right, value: 36, at: DateTime(2026, 12, 1), photoId: id);
      await vault.addRecovery([e]);
      expect((await vault.load()).recovery.single.photoId, id);
      await vault.deleteRecovery(e);
      expect(files.files.containsKey(id), isFalse);
      expect((await vault.load()).recovery, isEmpty);
    });
  });

  testWidgets('tape screen compares the two sides', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final vault = VaultService(_SettingsStore(), AesGcmVaultCipher.withKey(List<int>.filled(32, 4)), MemoryVaultFiles());
    await tester.pumpWidget(MaterialApp(home: TapeMeasureScreen(vault: vault, kind: RecoveryKind.kneeGirth)));
    await tester.pump();

    FilledButton save() => tester.widget<FilledButton>(
        find.ancestor(of: find.text('Save check-in'), matching: find.byWidgetPredicate((w) => w is FilledButton)));
    expect(save().onPressed, isNull);

    await tester.enterText(find.widgetWithText(TextField, 'Left (cm)'), '41');
    await tester.enterText(find.widgetWithText(TextField, 'Right (cm)'), '39.5');
    await tester.pump();
    expect(find.text('Left is +1.5 cm compared with right.'), findsOneWidget);
    expect(save().onPressed, isNotNull);

    await tester.enterText(find.widgetWithText(TextField, 'Left (cm)'), '400');
    await tester.enterText(find.widgetWithText(TextField, 'Right (cm)'), '');
    await tester.pump();
    expect(save().onPressed, isNull);
  });
}
