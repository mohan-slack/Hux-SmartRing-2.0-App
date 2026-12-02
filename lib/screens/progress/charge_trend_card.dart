/// Progress: the morning Charge over the week or month — the dark hero
/// card from the design. Tap a day (or drag along the line) to read it.
library;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';

import '../../core/trends/charge_history.dart';
import '../../theme/hux_tokens.dart';

const _heroBg = Color(0xFF1C0D30);
const _heroMuted = Color(0xFFBFB1D3);
const _heroGrid = Color(0xFF33244A);
const _lineStart = Color(0xFFFF8FCB);
const _lineEnd = Color(0xFF7C8BFF);
const _glow = Color(0xFFF567B5);
const _goodText = Color(0xFF7BE8A9);

const _weekday = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

String _short(DateTime d) => '${d.day} ${_months[d.month - 1]}';

class ChargeTrendCard extends StatefulWidget {
  final List<ChargeDay> days;
  final bool month;

  const ChargeTrendCard({super.key, required this.days, this.month = false});

  @override
  State<ChargeTrendCard> createState() => _ChargeTrendCardState();
}

class _ChargeTrendCardState extends State<ChargeTrendCard> {
  int? _picked;

  int get _latest {
    for (var i = widget.days.length - 1; i >= 0; i--) {
      if (widget.days[i].value != null) return i;
    }
    return widget.days.length - 1;
  }

  @override
  void didUpdateWidget(ChargeTrendCard old) {
    super.didUpdateWidget(old);
    if (old.days.length != widget.days.length) _picked = null;
  }

  /// Nearest day with a value to the touch.
  void _touch(double dx, double width) {
    final n = widget.days.length;
    if (n < 2 || width <= 0) return;
    final raw = (dx / width * (n - 1)).round();
    final i = raw < 0 ? 0 : (raw >= n ? n - 1 : raw);
    int? best;
    for (var d = 0; d < n; d++) {
      for (final j in [i - d, i + d]) {
        if (j >= 0 && j < n && widget.days[j].value != null) {
          best = j;
          break;
        }
      }
      if (best != null) break;
    }
    if (best != null && best != _picked) setState(() => _picked = best);
  }

  @override
  Widget build(BuildContext context) {
    final days = widget.days;
    final picked = _picked ?? _latest;
    final day = days[picked];
    final avg = averageCharge(days);
    final vs = day.value == null ? '' : chargeVsAverage(day.value!, avg);
    final range = '${_short(days.first.day)} – ${_short(days.last.day)}';
    return Semantics(
      container: true,
      label: 'Morning charge, $range',
      child: Container(
        decoration: BoxDecoration(color: _heroBg, borderRadius: BorderRadius.circular(28)),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            Positioned(
              right: -50,
              top: -50,
              child: IgnorePointer(
                child: Container(
                  width: 220,
                  height: 220,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(colors: [_glow.withValues(alpha: 0.34), _glow.withValues(alpha: 0)]),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text('Morning charge',
                            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: _heroMuted)),
                      ),
                      Text(range, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: _heroMuted)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        day.value?.toString() ?? '—',
                        style: const TextStyle(
                          fontSize: 42,
                          height: 1,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${_weekday[day.day.weekday - 1]} ${day.day.day}',
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: _heroMuted),
                      ),
                      const Spacer(),
                      if (vs.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                          decoration: BoxDecoration(
                            color: const Color(0x294FD68A),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(vs, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _goodText)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  LayoutBuilder(
                    builder: (context, box) => GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapDown: (d) => _touch(d.localPosition.dx, box.maxWidth),
                      onHorizontalDragUpdate: (d) => _touch(d.localPosition.dx, box.maxWidth),
                      child: SizedBox(
                        height: 132,
                        width: box.maxWidth,
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0, end: 1),
                          duration: const Duration(milliseconds: 600),
                          curve: Curves.easeOutCubic,
                          builder: (context, t, _) => CustomPaint(
                            painter: ChargeLinePainter(
                              values: [for (final d in days) d.value?.toDouble()],
                              picked: picked,
                              reveal: MediaQuery.of(context).disableAnimations ? 1 : t,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (!widget.month) ...[
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        for (var i = 0; i < days.length; i++)
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 1),
                              child: Semantics(
                                button: true,
                                selected: i == picked,
                                label: '${_weekday[days[i].day.weekday - 1]}, '
                                    '${days[i].value == null ? 'no data' : 'charge ${days[i].value}'}',
                                child: Material(
                                  color: i == picked ? _glow : Colors.transparent,
                                  borderRadius: BorderRadius.circular(14),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(14),
                                    onTap: days[i].value == null ? null : () => setState(() => _picked = i),
                                    child: SizedBox(
                                      height: 44,
                                      child: Center(
                                        child: Text(
                                          _weekday[days[i].day.weekday - 1],
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                            color: i == picked
                                                ? _heroBg
                                                : _heroMuted.withValues(alpha: days[i].value == null ? 0.4 : 1),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ] else
                    const Padding(
                      padding: EdgeInsets.only(top: 4),
                      child: Text('Tap or slide along the line to read a day.',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _heroMuted)),
                    ),
                  const SizedBox(height: 6),
                  Text(
                    'What each night gave you, compared with your own usual — before the day uses it.',
                    style: TextStyle(fontSize: 12, color: _heroMuted.withValues(alpha: 0.8)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Smooth line per run of days with data (a gap stays a gap), area fill,
/// dashed marker and dot on the picked day.
class ChargeLinePainter extends CustomPainter {
  final List<double?> values;
  final int picked;
  final double reveal;

  ChargeLinePainter({required this.values, required this.picked, this.reveal = 1});

  static const top = 10.0;
  static const bottomPad = 10.0;

  /// Y range: at least 30–90 (the design), widened to fit.
  (double, double) get yRange {
    var lo = 30.0, hi = 90.0;
    for (final v in values) {
      if (v == null) continue;
      if (v - 5 < lo) lo = v - 5;
      if (v + 5 > hi) hi = v + 5;
    }
    return (lo, hi);
  }

  Offset point(int i, Size size) {
    final (lo, hi) = yRange;
    final n = values.length;
    final x = n < 2 ? size.width / 2 : i * size.width / (n - 1);
    final bottom = size.height - bottomPad;
    final y = bottom - ((values[i]! - lo) / (hi - lo)) * (bottom - top) * reveal;
    return Offset(x, y);
  }

  /// Index runs of consecutive non-null values.
  List<List<int>> get runs {
    final out = <List<int>>[];
    var cur = <int>[];
    for (var i = 0; i < values.length; i++) {
      if (values[i] == null) {
        if (cur.isNotEmpty) out.add(cur);
        cur = <int>[];
      } else {
        cur.add(i);
      }
    }
    if (cur.isNotEmpty) out.add(cur);
    return out;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = _heroGrid
      ..strokeWidth = 1;
    for (final f in [0.18, 0.5, 0.82]) {
      canvas.drawLine(Offset(0, size.height * f), Offset(size.width, size.height * f), grid);
    }
    final bottom = size.height - bottomPad;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..shader = const LinearGradient(colors: [_lineStart, HuxColors.accentPink, _lineEnd])
          .createShader(Offset.zero & size);
    final fill = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [_glow.withValues(alpha: 0.42), _glow.withValues(alpha: 0)],
      ).createShader(Offset.zero & size);

    for (final run in runs) {
      final pts = [for (final i in run) point(i, size)];
      if (pts.length == 1) {
        canvas.drawCircle(pts.first, 3, Paint()..color = _lineStart);
        continue;
      }
      final line = Path()..moveTo(pts.first.dx, pts.first.dy);
      for (var k = 1; k < pts.length; k++) {
        final a = pts[k - 1], b = pts[k];
        final mx = (a.dx + b.dx) / 2;
        line.cubicTo(mx, a.dy, mx, b.dy, b.dx, b.dy);
      }
      final area = Path.from(line)
        ..lineTo(pts.last.dx, bottom)
        ..lineTo(pts.first.dx, bottom)
        ..close();
      canvas.drawPath(area, fill);
      canvas.drawPath(line, stroke);
    }

    if (picked >= 0 && picked < values.length && values[picked] != null) {
      final p = point(picked, size);
      final dash = Paint()
        ..color = _heroMuted
        ..strokeWidth = 1;
      for (var y = top; y < bottom; y += 6) {
        canvas.drawLine(Offset(p.dx, y), Offset(p.dx, y + 2 > bottom ? bottom : y + 2), dash);
      }
      canvas.drawCircle(p, 11, Paint()..color = const Color(0xFFFFD6EE).withValues(alpha: 0.35));
      canvas.drawCircle(p, 6, Paint()..color = const Color(0xFFFFF4FA));
      canvas.drawCircle(
        p,
        6,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = _glow,
      );
    }
  }

  @override
  bool shouldRepaint(ChargeLinePainter old) =>
      old.picked != picked || old.reveal != reveal || !listEquals(old.values, values);
}
