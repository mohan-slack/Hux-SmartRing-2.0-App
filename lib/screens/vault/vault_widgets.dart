/// Small shared pieces for the Health Vault screens.
library;

import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

import '../../core/vault/lab_parser.dart';
import '../../core/vault/vault_models.dart';
import '../../theme/hux_fonts.dart';
import '../../theme/hux_tokens.dart';

const vaultColor = HuxColors.accentIndigo;

/// Fingerprint / face / phone PIN for the Vault.
class VaultLock {
  const VaultLock._();

  static Future<bool> available() async {
    try {
      return await LocalAuthentication().isDeviceSupported();
    } catch (_) {
      return false;
    }
  }

  static Future<bool> unlock() async {
    try {
      return await LocalAuthentication().authenticate(localizedReason: 'Unlock Health Vault');
    } catch (_) {
      return false;
    }
  }
}

/// While a Vault screen is open:
/// - Android: no screenshots, recording or app-switcher preview
///   (MainActivity.kt, FLAG_SECURE).
/// - iPhone: covered in the app switcher and while the screen is
///   recorded or mirrored; screenshots can't be blocked, so HUX tells
///   the user when one was taken (AppDelegate.swift, HuxPrivacyShield).
class VaultSecure {
  const VaultSecure._();
  static const _channel = MethodChannel('hux/secure');

  /// Open Vault screens; protection stays on until the last one closes.
  static int _open = 0;

  /// Bumped when the user takes a screenshot of a Vault screen (iPhone
  /// can't block it; HUX says so instead).
  static final screenshots = ValueNotifier<int>(0);
  static bool _listening = false;

  static Future<void> set(bool on) async {
    _open = on ? _open + 1 : (_open > 0 ? _open - 1 : 0);
    if (!Platform.isAndroid && !Platform.isIOS) return;
    if (Platform.isIOS && !_listening) {
      _listening = true;
      _channel.setMethodCallHandler((call) async {
        if (call.method == 'screenshotTaken' && _open > 0) screenshots.value++;
      });
    }
    try {
      await _channel.invokeMethod<void>('setSecure', _open > 0);
    } catch (_) {
      // Best effort.
    }
  }
}

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// "12 Nov 2026".
String vaultDate(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';

String vaultNum(double v) {
  if (v == v.roundToDouble()) return v.toInt().toString();
  final s = v.toStringAsFixed(2);
  return s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
}

IconData vaultIcon(VaultDocType t) => switch (t) {
      VaultDocType.prescription => Icons.medication_rounded,
      VaultDocType.lab => Icons.science_rounded,
      VaultDocType.imaging => Icons.radio_button_checked_rounded,
      VaultDocType.discharge => Icons.local_hospital_rounded,
      VaultDocType.other => Icons.description_rounded,
    };

Color vaultTypeColor(VaultDocType t) => switch (t) {
      VaultDocType.prescription => HuxColors.ringFood,
      VaultDocType.lab => HuxColors.ringSleep,
      VaultDocType.imaging => HuxColors.accentPink,
      VaultDocType.discharge => HuxColors.ringHeart,
      VaultDocType.other => HuxColors.ringSteps,
    };

Color labFlagColor(LabFlag f) => switch (f) {
      LabFlag.low || LabFlag.high => HuxColors.stretched,
      LabFlag.normal => HuxColors.recharged,
      LabFlag.unknown => HuxColors.learning,
    };

/// Questions to take to the doctor — never conclusions.
List<String> doctorQuestions(VaultDocType t) => switch (t) {
      VaultDocType.imaging => const [
          'What does this finding mean for me?',
          'Do I need another scan, and when?',
          'What should I avoid while it heals?',
        ],
      VaultDocType.lab => const [
          'Which of these results need attention?',
          'When should I repeat these tests?',
          'Can food, sleep or exercise help these numbers?',
        ],
      VaultDocType.prescription => const [
          'What is each medicine for?',
          'What should I do if I miss a dose?',
          'Which side effects should I watch for?',
        ],
      VaultDocType.discharge || VaultDocType.other => const [
          'What should I watch for at home?',
          'When is my next check-up?',
        ],
    };

/// Amber "Check this" strip with a confirm tick.
class VaultCheckStrip extends StatelessWidget {
  final bool confirmed;
  final bool fromAi;
  final VoidCallback onConfirm;

  const VaultCheckStrip({super.key, required this.confirmed, required this.fromAi, required this.onConfirm});

  @override
  Widget build(BuildContext context) {
    final bg = confirmed ? HuxColors.softGood : HuxColors.softWatch;
    final fg = confirmed ? HuxColors.onSoftGood : HuxColors.onSoftWatch;
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          Icon(confirmed ? Icons.check_circle_rounded : Icons.error_outline_rounded, size: 18, color: fg),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              confirmed
                  ? 'You checked this line'
                  : fromAi
                      ? 'Filled in with AI help — check it against the paper'
                      : "HUX wasn't sure — check it against the paper",
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: fg),
            ),
          ),
          if (!confirmed)
            TextButton(
              onPressed: onConfirm,
              style: TextButton.styleFrom(foregroundColor: fg, visualDensity: VisualDensity.compact),
              child: const Text('Looks right'),
            ),
        ],
      ),
    );
  }
}

/// Section title inside a Vault page.
class VaultSectionTitle extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const VaultSectionTitle(this.text, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
        child: Row(
          children: [
            Expanded(
              child: Text(text,
                  style: huxSora(textStyle: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: HuxColors.ink))),
            ),
            if (trailing != null) trailing!,
          ],
        ),
      );
}

/// One test over time: chart with the latest report's range, history.
Future<void> showLabTrend(BuildContext context, LabSeries series) => showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: HuxColors.bg,
      builder: (c) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: _LabTrendBody(series),
        ),
      ),
    );

class _LabTrendBody extends StatelessWidget {
  final LabSeries series;
  const _LabTrendBody(this.series);

  @override
  Widget build(BuildContext context) {
    final latest = series.latest.value;
    final pts = series.points;
    final low = latest.low;
    final high = latest.high;
    final values = [for (final p in pts) p.value.value, if (low != null) low, if (high != null) high];
    final minY = values.reduce((a, b) => a < b ? a : b);
    final maxY = values.reduce((a, b) => a > b ? a : b);
    final pad = (maxY - minY).abs() < 1e-9 ? (maxY.abs() * 0.2 + 1) : (maxY - minY) * 0.25;
    final about = series.about;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(series.test, style: huxSora(textStyle: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: HuxColors.ink))),
        if (about != null) ...[
          const SizedBox(height: 4),
          Text(about, style: TextStyle(fontSize: 15, color: HuxColors.mutedText)),
        ],
        const SizedBox(height: 16),
        if (pts.length >= 2)
          SizedBox(
            height: 180,
            width: double.infinity,
            child: CustomPaint(
              painter: _TrendPainter(
                values: [for (final p in pts) p.value.value],
                minY: minY - pad,
                maxY: maxY + pad,
                low: low,
                high: high,
                line: vaultColor,
                band: HuxColors.recharged,
                track: HuxColors.hairline,
              ),
            ),
          ),
        if (low != null || high != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('Dashed lines: the range printed on your latest report (${latest.rangeLabel}).',
                style: TextStyle(fontSize: 13, color: HuxColors.mutedText)),
          ),
        const SizedBox(height: 12),
        for (final p in pts.reversed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                Expanded(child: Text(vaultDate(p.date), style: TextStyle(fontSize: 15, color: HuxColors.ink))),
                Text(p.value.valueLabel, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: HuxColors.ink)),
                const SizedBox(width: 10),
                _FlagDot(p.value.flag),
              ],
            ),
          ),
        const SizedBox(height: 12),
        Text(
          'Each lab prints its own range, so compare with the same lab when you can. '
          'Ask your doctor what these results mean for you.',
          style: TextStyle(fontSize: 13, height: 1.4, color: HuxColors.mutedText),
        ),
      ],
    );
  }
}

class _FlagDot extends StatelessWidget {
  final LabFlag flag;
  const _FlagDot(this.flag);

  @override
  Widget build(BuildContext context) => Tooltip(
        message: flag.label,
        child: Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: labFlagColor(flag), shape: BoxShape.circle),
        ),
      );
}

/// Label + value pill for a lab flag.
class LabFlagPill extends StatelessWidget {
  final LabFlag flag;
  const LabFlagPill(this.flag, {super.key});

  @override
  Widget build(BuildContext context) {
    final c = labFlagColor(flag);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(99)),
      child: Text(flag.label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color.lerp(c, HuxColors.ink, 0.3))),
    );
  }
}

class _TrendPainter extends CustomPainter {
  final List<double> values;
  final double minY, maxY;
  final double? low, high;
  final Color line, band, track;

  _TrendPainter({
    required this.values,
    required this.minY,
    required this.maxY,
    required this.low,
    required this.high,
    required this.line,
    required this.band,
    required this.track,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const inset = 10.0;
    final w = size.width - inset * 2;
    final h = size.height - inset * 2;
    double y(double v) => inset + h - (v - minY) / (maxY - minY) * h;
    double x(int i) => inset + (values.length == 1 ? w / 2 : w * i / (values.length - 1));

    if (low != null && high != null) {
      canvas.drawRect(
        Rect.fromLTRB(inset, y(high!), inset + w, y(low!)),
        Paint()..color = band.withValues(alpha: 0.10),
      );
    }
    final dash = Paint()
      ..color = band.withValues(alpha: 0.7)
      ..strokeWidth = 1.5;
    for (final v in [low, high]) {
      if (v == null) continue;
      for (var dx = inset; dx < inset + w; dx += 10) {
        canvas.drawLine(Offset(dx, y(v)), Offset(dx + 6 > inset + w ? inset + w : dx + 6, y(v)), dash);
      }
    }
    canvas.drawLine(Offset(inset, inset + h), Offset(inset + w, inset + h), Paint()..color = track);

    final path = Path();
    for (var i = 0; i < values.length; i++) {
      final o = Offset(x(i), y(values[i]));
      i == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    for (var i = 0; i < values.length; i++) {
      final o = Offset(x(i), y(values[i]));
      canvas.drawCircle(o, 5, Paint()..color = line);
      canvas.drawCircle(o, 2.5, Paint()..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(_TrendPainter old) =>
      old.values != values || old.low != low || old.high != high || old.minY != minY || old.maxY != maxY;
}
