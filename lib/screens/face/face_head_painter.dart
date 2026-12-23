/// Draws the GNM average head with each Face check zone tinted by its
/// change since week 1. Plain Canvas: per-vertex colours blend across
/// triangles, back faces are skipped, far triangles drawn first.
library;

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show mapEquals;
import 'package:material_ui/material_ui.dart';

import '../../core/face/face_check.dart';
import '../../core/face/face_mesh_asset.dart';

class FaceHeadPainter extends CustomPainter {
  final FaceMeshAsset mesh;

  /// Colour per zone (missing zones stay skin-grey).
  final Map<FaceZone, Color> zoneColors;
  final Color skin;

  /// Turn of the head, radians (+ = shows the person's left side).
  final double yaw;

  FaceHeadPainter({required this.mesh, required this.zoneColors, required this.skin, this.yaw = 0});

  /// Light from the viewer, a little up and to the right.
  static const _light = (0.35, 0.45, 0.82);

  @override
  void paint(Canvas canvas, Size size) {
    final p = mesh.positions;
    final n = mesh.vertexCount;
    final cy = math.cos(yaw), sy = math.sin(yaw);

    // Rotate about the vertical axis; find bounds for fitting.
    final x = Float32List(n), y = Float32List(n), z = Float32List(n);
    var minX = double.infinity, maxX = -double.infinity, minY = double.infinity, maxY = -double.infinity;
    for (var i = 0; i < n; i++) {
      final px = p[i * 3], py = p[i * 3 + 1], pz = p[i * 3 + 2];
      // We look at the person, so their left (+x) appears on our right.
      final rx = px * cy + pz * sy;
      final rz = -px * sy + pz * cy;
      x[i] = rx;
      y[i] = py;
      z[i] = rz;
      if (rx < minX) minX = rx;
      if (rx > maxX) maxX = rx;
      if (py < minY) minY = py;
      if (py > maxY) maxY = py;
    }
    final scale = math.min(size.width / (maxX - minX), size.height / (maxY - minY)) * 0.96;
    final ox = size.width / 2 - (minX + maxX) / 2 * scale;
    final oy = size.height / 2 + (minY + maxY) / 2 * scale;

    // Vertex colour: zone tint over skin.
    final base = List<Color>.generate(n, (i) {
      final zone = mesh.zoneOf(i);
      final c = zone == null ? null : zoneColors[zone];
      return c == null ? skin : Color.alphaBlend(c, skin);
    });

    // Front-facing triangles, far first.
    final tri = mesh.triangles;
    final nt = mesh.triangleCount;
    final keep = <int>[];
    final depth = Float32List(nt);
    final shade = Float32List(nt);
    for (var t = 0; t < nt; t++) {
      final a = tri[t * 3], b = tri[t * 3 + 1], c = tri[t * 3 + 2];
      final ux = x[b] - x[a], uy = y[b] - y[a], uz = z[b] - z[a];
      final vx = x[c] - x[a], vy = y[c] - y[a], vz = z[c] - z[a];
      var nx = uy * vz - uz * vy, ny = uz * vx - ux * vz, nz = ux * vy - uy * vx;
      final len = math.sqrt(nx * nx + ny * ny + nz * nz);
      if (len == 0) continue;
      nx /= len;
      ny /= len;
      nz /= len;
      if (nz <= 0) continue; // facing away
      keep.add(t);
      depth[t] = (z[a] + z[b] + z[c]) / 3;
      shade[t] = (0.38 + 0.62 * (nx * _light.$1 + ny * _light.$2 + nz * _light.$3).clamp(0.0, 1.0)).toDouble();
    }
    keep.sort((i, j) => depth[i].compareTo(depth[j]));

    final positions = <Offset>[];
    final colors = <Color>[];
    for (final t in keep) {
      final k = shade[t];
      for (var j = 0; j < 3; j++) {
        final v = tri[t * 3 + j];
        positions.add(Offset(ox + x[v] * scale, oy - y[v] * scale));
        final c = base[v];
        colors.add(Color.from(alpha: 1, red: c.r * k, green: c.g * k, blue: c.b * k));
      }
    }
    canvas.drawVertices(
      ui.Vertices(VertexMode.triangles, positions, colors: colors),
      BlendMode.dst,
      Paint(),
    );
  }

  @override
  bool shouldRepaint(FaceHeadPainter old) =>
      old.mesh != mesh || old.yaw != yaw || old.skin != skin || !mapEquals(old.zoneColors, zoneColors);
}
