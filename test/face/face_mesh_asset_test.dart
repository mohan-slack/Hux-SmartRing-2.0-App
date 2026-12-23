import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/face/face_check.dart';
import 'package:hux_app/core/face/face_mesh_asset.dart';
import 'package:hux_app/screens/face/face_zone_map.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final bytes = File(FaceMeshAsset.path).readAsBytesSync();
  final mesh = FaceMeshAsset.parse(ByteData.sublistView(bytes));

  test('the bundled head parses and is small', () {
    expect(bytes.length, lessThan(150 * 1024));
    expect(mesh.vertexCount, greaterThan(1000));
    expect(mesh.triangleCount, greaterThan(2000));
    for (final i in mesh.triangles) {
      expect(i, lessThan(mesh.vertexCount));
    }
  });

  test('every face zone is on the head, on the right side', () {
    final sumX = <FaceZone, double>{};
    final count = <FaceZone, int>{};
    for (var i = 0; i < mesh.vertexCount; i++) {
      final z = mesh.zoneOf(i);
      if (z == null) continue;
      sumX[z] = (sumX[z] ?? 0) + mesh.positions[i * 3];
      count[z] = (count[z] ?? 0) + 1;
    }
    expect(count.keys.toSet(), FaceZone.values.toSet());
    double meanX(FaceZone z) => sumX[z]! / count[z]!;
    // +x is the person's left, as in Face check's ARKit frame.
    for (final z in [FaceZone.leftTemple, FaceZone.leftUpperCheek, FaceZone.leftLowerCheek, FaceZone.leftJaw]) {
      expect(meanX(z), greaterThan(0.01), reason: z.name);
    }
    for (final z in [FaceZone.rightTemple, FaceZone.rightUpperCheek, FaceZone.rightLowerCheek, FaceZone.rightJaw]) {
      expect(meanX(z), lessThan(-0.01), reason: z.name);
    }
    expect(meanX(FaceZone.chin).abs(), lessThan(0.01));
  });

  test('a file that is not a face mesh is refused', () {
    expect(() => FaceMeshAsset.parse(ByteData(32)), throwsFormatException);
    final cut = ByteData.sublistView(bytes, 0, 100);
    expect(() => FaceMeshAsset.parse(cut), throwsFormatException);
  });

  testWidgets('map shows the model head and turns when dragged', (tester) async {
    FaceMeshAsset.clearCache();
    await tester.runAsync(() => FaceMeshAsset.load());
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: Center(child: FaceZoneMap(changes: {FaceZone.leftUpperCheek: -2.5, FaceZone.chin: 0.4}))),
    ));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
    expect(find.textContaining('model head, not your face'), findsOneWidget);
    await tester.drag(find.byType(GestureDetector).first, const Offset(-80, 0));
    // Let the double-tap recogniser's short wait run out.
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.takeException(), isNull);
  });

  testWidgets('outline fallback still works', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: FaceZoneMap(changes: {FaceZone.chin: 2}, outlineOnly: true)),
    ));
    expect(find.textContaining('drawn face, not a photo'), findsOneWidget);
  });
}
