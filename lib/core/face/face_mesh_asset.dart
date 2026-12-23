/// The 3D head drawn behind the Face check colour map: GNM Head v4's
/// AVERAGE template (Google, Apache 2.0), skin only, about 6,000
/// triangles, each vertex labelled with a HUX face zone. Not the user's
/// face: no camera data goes into it.
///
/// File layout (assets/face/gnm_head_v4.bin, little-endian):
///   'HUXF', u32 version, u32 vertexCount, u32 triangleCount,
///   float32 x,y,z per vertex (metres; +x = the person's left, +y up,
///   +z forward), uint16 triangle indices, uint8 zone per vertex
///   (0 = none, 1..9 = FaceZone order).
/// Made by tool/face/export_gnm_assets.py; see assets/face/NOTICE.txt.
library;

import 'dart:typed_data';

import 'package:flutter/services.dart';

import 'face_check.dart';

class FaceMeshAsset {
  static const path = 'assets/face/gnm_head_v4.bin';

  final Float32List positions;
  final Uint16List triangles;
  final Uint8List zones;

  const FaceMeshAsset._(this.positions, this.triangles, this.zones);

  int get vertexCount => zones.length;
  int get triangleCount => triangles.length ~/ 3;

  /// The face zone of vertex [i], or null outside the measured areas.
  FaceZone? zoneOf(int i) {
    final z = zones[i];
    return z == 0 || z > FaceZone.values.length ? null : FaceZone.values[z - 1];
  }

  /// Parses the file; throws [FormatException] when it is not one.
  factory FaceMeshAsset.parse(ByteData data) {
    if (data.lengthInBytes < 16 ||
        data.getUint8(0) != 0x48 || data.getUint8(1) != 0x55 || data.getUint8(2) != 0x58 || data.getUint8(3) != 0x46) {
      throw const FormatException('Not a HUX face mesh');
    }
    final version = data.getUint32(4, Endian.little);
    final nv = data.getUint32(8, Endian.little);
    final nt = data.getUint32(12, Endian.little);
    final need = 16 + nv * 12 + nt * 6 + nv;
    if (version != 1 || data.lengthInBytes < need) throw const FormatException('Face mesh size mismatch');
    final pos = Float32List(nv * 3);
    var o = 16;
    for (var i = 0; i < nv * 3; i++, o += 4) {
      pos[i] = data.getFloat32(o, Endian.little);
    }
    final tri = Uint16List(nt * 3);
    for (var i = 0; i < nt * 3; i++, o += 2) {
      final v = data.getUint16(o, Endian.little);
      if (v >= nv) throw const FormatException('Face mesh index out of range');
      tri[i] = v;
    }
    final zones = Uint8List(nv);
    for (var i = 0; i < nv; i++, o++) {
      zones[i] = data.getUint8(o);
    }
    return FaceMeshAsset._(pos, tri, zones);
  }

  static Future<FaceMeshAsset>? _cached;

  /// Loads once; null when the asset is missing or broken (the map then
  /// falls back to the drawn outline).
  static Future<FaceMeshAsset?> load([AssetBundle? bundle]) async {
    try {
      return await (_cached ??= (bundle ?? rootBundle).load(path).then(FaceMeshAsset.parse));
    } catch (_) {
      _cached = null;
      return null;
    }
  }

  /// Tests only.
  static void clearCache() => _cached = null;
}
