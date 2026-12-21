/// A small front-and-back body map with the worked muscles lit:
/// main muscles in full colour, helpers soft. "Leg day is legs before
/// you open it."
library;

import 'package:material_ui/material_ui.dart';

import '../../core/gym/exercises.dart';
import '../../widgets/hux/hux_kit.dart';

class MuscleMap extends StatelessWidget {
  final Set<Muscle> primary;
  final Set<Muscle> secondary;
  final Color color;
  final double height;

  const MuscleMap({super.key, required this.primary, this.secondary = const {}, required this.color, this.height = 140});

  @override
  Widget build(BuildContext context) {
    final names = [for (final m in Muscle.values) if (primary.contains(m)) m.label];
    return Semantics(
      label: 'Muscles worked: ${names.join(', ')}',
      excludeSemantics: true,
      child: SizedBox(
        height: height,
        child: CustomPaint(
          size: Size.infinite,
          painter: _MapPainter(primary, secondary, color, huxMuted.withValues(alpha: 0.18)),
        ),
      ),
    );
  }
}

class _MapPainter extends CustomPainter {
  final Set<Muscle> primary;
  final Set<Muscle> secondary;
  final Color color;
  final Color base;

  _MapPainter(this.primary, this.secondary, this.color, this.base);

  // Regions on a 100 × 200 figure: (muscle, rect, front?).
  static const _front = <(Muscle?, Rect)>[
    (null, Rect.fromLTWH(38, 2, 24, 24)), // head
    (Muscle.shoulders, Rect.fromLTWH(18, 32, 16, 16)),
    (Muscle.shoulders, Rect.fromLTWH(66, 32, 16, 16)),
    (Muscle.chest, Rect.fromLTWH(34, 34, 15, 20)),
    (Muscle.chest, Rect.fromLTWH(51, 34, 15, 20)),
    (Muscle.core, Rect.fromLTWH(37, 56, 26, 34)),
    (Muscle.biceps, Rect.fromLTWH(14, 50, 12, 28)),
    (Muscle.biceps, Rect.fromLTWH(74, 50, 12, 28)),
    (null, Rect.fromLTWH(10, 80, 12, 30)), // forearms
    (null, Rect.fromLTWH(78, 80, 12, 30)),
    (Muscle.quads, Rect.fromLTWH(32, 94, 16, 50)),
    (Muscle.quads, Rect.fromLTWH(52, 94, 16, 50)),
    (null, Rect.fromLTWH(33, 148, 13, 44)), // shins
    (null, Rect.fromLTWH(54, 148, 13, 44)),
  ];

  static const _back = <(Muscle?, Rect)>[
    (null, Rect.fromLTWH(38, 2, 24, 24)),
    (Muscle.shoulders, Rect.fromLTWH(18, 32, 16, 16)),
    (Muscle.shoulders, Rect.fromLTWH(66, 32, 16, 16)),
    (Muscle.upperBack, Rect.fromLTWH(35, 32, 30, 18)),
    (Muscle.lats, Rect.fromLTWH(32, 52, 14, 24)),
    (Muscle.lats, Rect.fromLTWH(54, 52, 14, 24)),
    (Muscle.lowerBack, Rect.fromLTWH(43, 60, 14, 26)),
    (Muscle.triceps, Rect.fromLTWH(14, 50, 12, 28)),
    (Muscle.triceps, Rect.fromLTWH(74, 50, 12, 28)),
    (null, Rect.fromLTWH(10, 80, 12, 30)),
    (null, Rect.fromLTWH(78, 80, 12, 30)),
    (Muscle.glutes, Rect.fromLTWH(33, 88, 34, 18)),
    (Muscle.hamstrings, Rect.fromLTWH(32, 108, 16, 38)),
    (Muscle.hamstrings, Rect.fromLTWH(52, 108, 16, 38)),
    (Muscle.calves, Rect.fromLTWH(33, 150, 13, 40)),
    (Muscle.calves, Rect.fromLTWH(54, 150, 13, 40)),
  ];

  void _figure(Canvas canvas, List<(Muscle?, Rect)> parts, Offset origin, double scale) {
    for (final (m, r) in parts) {
      final paint = Paint()
        ..color = m == null
            ? base
            : primary.contains(m)
                ? color
                : secondary.contains(m)
                    ? color.withValues(alpha: 0.35)
                    : base;
      final rect = Rect.fromLTWH(origin.dx + r.left * scale, origin.dy + r.top * scale, r.width * scale, r.height * scale);
      canvas.drawRRect(RRect.fromRectAndRadius(rect, Radius.circular(6 * scale)), paint);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.height / 200;
    final figW = 100 * scale;
    final gap = 16 * scale;
    final left = (size.width - figW * 2 - gap) / 2;
    _figure(canvas, _front, Offset(left, 0), scale);
    _figure(canvas, _back, Offset(left + figW + gap, 0), scale);
  }

  @override
  bool shouldRepaint(_MapPainter o) =>
      o.color != color || o.base != base || !_same(o.primary, primary) || !_same(o.secondary, secondary);

  static bool _same(Set<Muscle> a, Set<Muscle> b) => a.length == b.length && a.containsAll(b);
}
