/// Face check colour map: a 3D model head (GNM's average head, not the
/// user's face) with each measured area shaded by how it changed since
/// week 1. Blue = slimmer, orange = fuller, grey = within measuring noise.
/// Drag sideways to turn it. Falls back to a drawn outline if the model
/// head can't load.
library;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/face/face_check.dart';
import '../../core/face/face_mesh_asset.dart';
import '../../theme/hux_tokens.dart';
import 'face_head_painter.dart';

class FaceZoneMap extends StatefulWidget {
  /// Change per area, mm (negative = slimmer).
  final Map<FaceZone, double> changes;
  final double size;

  /// Tests: skip loading the model head and draw the outline.
  final bool outlineOnly;

  const FaceZoneMap({super.key, required this.changes, this.size = 220, this.outlineOnly = false});

  static const slimmer = Color(0xFF2F7FE0);
  static const fuller = Color(0xFFE0782F);

  /// Full colour at this many mm of change.
  static const fullAtMm = 3.0;

  static Color colorFor(double mm) {
    if (mm.abs() < FaceCheckSeries.noiseMm) return HuxColors.hairline;
    final t = (mm.abs() / fullAtMm).clamp(0.35, 1.0);
    return (mm < 0 ? slimmer : fuller).withValues(alpha: t);
  }

  @override
  State<FaceZoneMap> createState() => _FaceZoneMapState();
}

class _FaceZoneMapState extends State<FaceZoneMap> {
  FaceMeshAsset? _mesh;

  /// Starting turn: a little to the side so cheeks and jaw show depth.
  static const _startYaw = 0.35;
  static const _maxYaw = 0.9;
  double _yaw = _startYaw;

  Map<FaceZone, double> get changes => widget.changes;
  double get size => widget.size;

  @override
  void initState() {
    super.initState();
    if (!widget.outlineOnly) {
      FaceMeshAsset.load().then((m) {
        if (mounted && m != null) setState(() => _mesh = m);
      });
    }
  }

  String get _description {
    final slim = [for (final e in changes.entries) if (e.value <= -FaceCheckSeries.noiseMm) e.key.label.toLowerCase()];
    final full = [for (final e in changes.entries) if (e.value >= FaceCheckSeries.noiseMm) e.key.label.toLowerCase()];
    if (slim.isEmpty && full.isEmpty) return 'Face map: no area changed by more than 1 millimetre since week 1.';
    return [
      if (slim.isNotEmpty) 'Slimmer since week 1: ${slim.join(', ')}.',
      if (full.isNotEmpty) 'Fuller since week 1: ${full.join(', ')}.',
    ].join(' ');
  }

  @override
  Widget build(BuildContext context) {
    final muted = TextStyle(fontSize: 12, color: HuxColors.mutedText);
    Widget key(Color c, String label) => Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 10, height: 10, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
          const SizedBox(width: 4),
          Text(label, style: muted),
        ]);
    return Column(
      children: [
        Semantics(
          label: _description,
          excludeSemantics: true,
          child: SizedBox(
            width: size,
            height: size * 1.2,
            child: switch (_mesh) {
              final mesh? => GestureDetector(
                  onHorizontalDragUpdate: (d) =>
                      setState(() => _yaw = (_yaw + d.delta.dx / size * 1.6).clamp(-_maxYaw, _maxYaw)),
                  onDoubleTap: () => setState(() => _yaw = _startYaw),
                  child: CustomPaint(
                    painter: FaceHeadPainter(
                      mesh: mesh,
                      yaw: _yaw,
                      skin: const Color(0xFFD9D6D2),
                      zoneColors: {
                        for (final e in changes.entries)
                          if (FaceZoneMap.colorFor(e.value) != HuxColors.hairline) e.key: FaceZoneMap.colorFor(e.value),
                      },
                    ),
                  ),
                ),
              null => CustomPaint(painter: _FacePainter(changes, outline: HuxColors.mutedText)),
            },
          ),
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 12, runSpacing: 4, alignment: WrapAlignment.center, children: [
          key(FaceZoneMap.slimmer, 'Slimmer'),
          key(FaceZoneMap.fuller, 'Fuller'),
          key(HuxColors.hairline, 'Within 1 mm'),
        ]),
        const SizedBox(height: 4),
        Text(_mesh == null ? 'Since week 1 · drawn face, not a photo' : 'Since week 1 · model head, not your face · drag to turn',
            style: muted),
      ],
    );
  }
}

class _FacePainter extends CustomPainter {
  final Map<FaceZone, double> changes;
  final Color outline;
  _FacePainter(this.changes, {required this.outline});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    // Face frame (metres) to the drawing: we look at the person, so their
    // left (+x) is on our right. ~0.075 m half-width, forehead to chin.
    Offset at(double x, double y) => Offset(w / 2 + x / 0.075 * (w * 0.40), h * 0.48 - y / 0.10 * (h * 0.42));

    final face = Rect.fromCenter(center: Offset(w / 2, h * 0.5), width: w * 0.80, height: h * 0.92);
    canvas.drawOval(face, Paint()..color = outline.withValues(alpha: 0.06));

    for (final z in FaceZone.values) {
      final mm = changes[z];
      if (mm == null) continue;
      final a = at(z.x0, z.y1), b = at(z.x1, z.y0);
      final r = Rect.fromPoints(a, b).inflate(w * 0.025);
      canvas.drawOval(r, Paint()..color = FaceZoneMap.colorFor(mm));
    }

    final line = Paint()
      ..color = outline.withValues(alpha: 0.7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawOval(face, line);
    // Simple features for orientation: eyes, nose, mouth.
    for (final x in [-0.032, 0.032]) {
      canvas.drawOval(Rect.fromCenter(center: at(x, 0.022), width: w * 0.12, height: h * 0.035), line);
    }
    final nose = Path()
      ..moveTo(at(0, 0.02).dx, at(0, 0.02).dy)
      ..lineTo(at(-0.008, -0.018).dx, at(-0.008, -0.018).dy)
      ..lineTo(at(0.006, -0.02).dx, at(0.006, -0.02).dy);
    canvas.drawPath(nose, line);
    canvas.drawArc(Rect.fromCenter(center: at(0, -0.052), width: w * 0.22, height: h * 0.05), 0.15, math.pi - 0.3, false, line);
  }

  @override
  bool shouldRepaint(_FacePainter old) => old.changes != changes || old.outline != outline;
}
