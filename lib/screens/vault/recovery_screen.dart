/// Weekly recovery check-ins: the same guided measure each week, compared
/// with week 1. Joint bend, neck turn, nose line, face balance.
library;

import 'package:camera/camera.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/journeys/journey_service.dart';
import '../../core/vault/mirror_anchors.dart';
import '../../core/vault/recovery.dart';
import '../../core/vault/vault_models.dart';
import '../../core/vault/vault_service.dart';
import '../../theme/hux_page.dart';
import '../../theme/hux_tokens.dart';
import '../../widgets/hux/hux_kit.dart';
import 'body_map_screen.dart';
import 'live_tracker.dart';
import 'swelling_photos.dart';
import 'swelling_screens.dart';
import 'vault_widgets.dart';

Color _trendColor(RecoveryTrend t) => switch (t) {
      RecoveryTrend.better => HuxColors.recharged,
      RecoveryTrend.worse => HuxColors.stretched,
      RecoveryTrend.same || RecoveryTrend.first => HuxColors.learning,
    };

class RecoveryScreen extends StatefulWidget {
  final VaultService vault;

  /// Passed on to the Body Map ("switch to Low impact" offer).
  final JourneyService? journeys;
  final DateTime Function()? now;

  const RecoveryScreen({super.key, required this.vault, this.journeys, this.now});

  @override
  State<RecoveryScreen> createState() => _RecoveryScreenState();
}

class _RecoveryScreenState extends State<RecoveryScreen> {
  List<RecoverySeries> _series = const [];

  DateTime _now() => (widget.now ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    VaultSecure.set(true);
    _reload();
  }

  @override
  void dispose() {
    VaultSecure.set(false);
    super.dispose();
  }

  Future<void> _reload() async {
    try {
      final d = await widget.vault.load();
      if (mounted) setState(() => _series = d.recoverySeries);
    } on VaultLockedOut {
      // Vault screen explains.
    }
  }

  Future<void> _new() async {
    final depth = await Face3D.supported();
    if (!mounted) return;
    final pick = await showModalBottomSheet<(RecoveryKind, BodySide?)>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: HuxColors.bg,
      builder: (c) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text('What do you want to track?', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              ),
              for (final k in RecoveryKind.values)
                if (k.byTape || k.byDepth)
                  const SizedBox.shrink()
                else if (k.sided && k != RecoveryKind.neckTurn)
                  for (final s in [BodySide.left, BodySide.right])
                    ListTile(
                      leading: Icon(k.usesFace ? Icons.face_rounded : Icons.accessibility_new_rounded, color: vaultColor),
                      title: Text('${s.label} ${k.label.toLowerCase()}'),
                      onTap: () => Navigator.pop(c, (k, s)),
                    )
                else
                  ListTile(
                    leading: Icon(k.usesFace ? Icons.face_rounded : Icons.accessibility_new_rounded, color: vaultColor),
                    title: Text(k == RecoveryKind.neckTurn ? 'Neck turn (both ways)' : k.label),
                    onTap: () => Navigator.pop(c, (k, null)),
                  ),
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 12, 20, 4),
                child: Text('Swelling', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              ),
              if (depth)
                ListTile(
                  leading: const Icon(Icons.face_retouching_natural_rounded, color: vaultColor),
                  title: const Text('Face swelling (3D)'),
                  subtitle: const Text('Face ID depth camera'),
                  onTap: () => Navigator.pop(c, (RecoveryKind.cheekSwelling, null)),
                ),
              for (final k in RecoveryKind.values)
                if (k.byTape)
                  ListTile(
                    leading: const Icon(Icons.straighten_rounded, color: vaultColor),
                    title: Text(k.label),
                    subtitle: const Text('Tape measure, both sides'),
                    onTap: () => Navigator.pop(c, (k, null)),
                  ),
            ],
          ),
        ),
      ),
    );
    if (pick == null || !mounted) return;
    await _measure(pick.$1, pick.$2);
  }

  Future<void> _measure(RecoveryKind kind, BodySide? side) async {
    final saved = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => kind.byTape
          ? TapeMeasureScreen(vault: widget.vault, kind: kind, now: widget.now)
          : kind.byDepth
              ? FaceSwellingScreen(vault: widget.vault, now: widget.now)
              : RecoveryCaptureScreen(vault: widget.vault, kind: kind, side: side, now: widget.now),
    ));
    if (saved == true) await _reload();
  }

  Future<void> _history(RecoverySeries s) async {
    final remove = await showModalBottomSheet<RecoveryEntry>(
      context: context,
      showDragHandle: true,
      backgroundColor: HuxColors.bg,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(s.label, style: Theme.of(c).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(s.kind.how, style: TextStyle(color: HuxColors.mutedText)),
              const SizedBox(height: 8),
              for (final e in s.entries.reversed)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(e.valueLabel, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text('${vaultDate(e.at)}${identical(e, s.baseline) ? ' · week 1' : ''}'),
                  trailing: IconButton(
                    tooltip: 'Remove this result',
                    icon: const Icon(Icons.delete_outline_rounded),
                    onPressed: () => Navigator.pop(c, e),
                  ),
                ),
              const SizedBox(height: 8),
              if (s.photoPair != null)
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(c);
                    Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => PhotoCompareScreen(vault: widget.vault, series: s),
                    ));
                  },
                  icon: const Icon(Icons.compare_rounded),
                  label: const Text('Compare photos'),
                ),
              FilledButton(
                onPressed: () {
                  Navigator.pop(c);
                  _measure(s.kind, s.kind == RecoveryKind.neckTurn ? null : s.side);
                },
                child: const Text('Check in now'),
              ),
            ],
          ),
        ),
      ),
    );
    if (remove == null) return;
    await widget.vault.deleteRecovery(remove);
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final now = _now();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Recovery check-ins'),
        actions: [
          TextButton.icon(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => BodyMapScreen(vault: widget.vault, journeys: widget.journeys, now: widget.now),
            )),
            icon: const Icon(Icons.accessibility_new_rounded),
            label: const Text('Body map'),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _new,
        icon: const Icon(Icons.add_rounded),
        label: const Text('New check-in'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(HuxSpacing.lg, HuxSpacing.sm, HuxSpacing.lg, 100),
        children: [
          const HuxHeroCard(
            icon: Icons.trending_up_rounded,
            color: vaultColor,
            eyebrow: 'Weekly',
            title: 'See your recovery, week by week',
            subtitle: 'The same short check with the camera each week, compared with week 1.',
          ),
          if (_series.isEmpty) ...[
            const SizedBox(height: HuxSpacing.md),
            const HuxEmptyState(
              icon: Icons.accessibility_new_rounded,
              color: vaultColor,
              title: 'No check-ins yet',
              body: 'Tap New check-in. Your first one becomes week 1.',
            ),
          ] else ...[
            const VaultSectionTitle('Your measures'),
            for (final s in _series)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: HuxCard(
                  onTap: () => _history(s),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(s.label, style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                            const SizedBox(height: 2),
                            Text(s.changeLabel, style: text.bodySmall?.copyWith(color: _trendColor(s.trend), fontWeight: FontWeight.w600)),
                            Text(
                              now.isAfter(s.nextDue) ? 'Check-in due' : 'Next check-in ${vaultDate(s.nextDue)}',
                              style: text.bodySmall?.copyWith(color: HuxColors.mutedText),
                            ),
                          ],
                        ),
                      ),
                      if (s.entries.length >= 2)
                        SizedBox(width: 60, child: HuxSparkline(values: [for (final e in s.entries) e.value], color: vaultColor, height: 24)),
                      const SizedBox(width: 10),
                      Text(s.latest.valueLabel, style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                    ],
                  ),
                ),
              ),
          ],
          const SizedBox(height: HuxSpacing.lg),
          Text(
            'Phone-camera estimates for tracking your own progress, not medical measurements. '
            'Small changes can be measuring noise. Stop if anything hurts, and follow your doctor or physiotherapist.',
            style: text.bodySmall?.copyWith(color: HuxColors.mutedText),
          ),
        ],
      ),
    );
  }
}

// ---- capture ---------------------------------------------------------------

class RecoveryCaptureScreen extends StatefulWidget {
  final VaultService vault;
  final RecoveryKind kind;
  final BodySide? side;
  final DateTime Function()? now;

  const RecoveryCaptureScreen({super.key, required this.vault, required this.kind, this.side, this.now});

  @override
  State<RecoveryCaptureScreen> createState() => _RecoveryCaptureScreenState();
}

class _RecoveryCaptureScreenState extends State<RecoveryCaptureScreen> {
  late final LiveTracker _tracker = LiveTracker(face: widget.kind.usesFace);
  late RecoveryCapture? _capture = widget.kind == RecoveryKind.neckTurn ? null : RecoveryCapture(widget.kind, side: widget.side);
  late NeckTurnCapture? _neck = widget.kind == RecoveryKind.neckTurn ? NeckTurnCapture() : null;
  String? _error;
  TrackedFrame _frame = const TrackedFrame();
  double? _live;
  List<RecoveryEntry>? _results;
  RecoverySeries? _before;
  RecoverySeries? _beforeOther;
  bool _saving = false;

  DateTime _now() => (widget.now ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    VaultSecure.set(true);
    _loadBefore();
    _start();
  }

  @override
  void dispose() {
    VaultSecure.set(false);
    _tracker.dispose();
    super.dispose();
  }

  Future<void> _loadBefore() async {
    try {
      final d = await widget.vault.load();
      for (final s in d.recoverySeries) {
        if (s.kind != widget.kind) continue;
        if (widget.kind == RecoveryKind.neckTurn) {
          if (s.side == BodySide.left) _before = s;
          if (s.side == BodySide.right) _beforeOther = s;
        } else if (s.side == widget.side) {
          _before = s;
        }
      }
    } catch (_) {}
  }

  Future<void> _start() async {
    final err = await _tracker.start(_onFrame);
    if (mounted) setState(() => _error = err);
  }

  Future<void> _switchCamera() async {
    await _tracker.stop();
    _tracker.front = !_tracker.front;
    setState(() {});
    await _start();
  }

  void _onFrame(TrackedFrame f) {
    if (!mounted || _results != null) return;
    final dark = f.brightness != null && f.brightness! < 50;
    double? v;
    switch (widget.kind) {
      case RecoveryKind.kneeBend:
      case RecoveryKind.elbowBend:
      case RecoveryKind.shoulderRaise:
        v = dark ? null : RecoveryMath.bodyValue(widget.kind, widget.side ?? BodySide.left, f.body);
        _capture?.feed(v);
      case RecoveryKind.neckTurn:
        // Picture's right is the person's left on the (mirrored) front camera.
        final t = dark ? null : RecoveryMath.headTurn(f.face);
        v = t?.abs();
        _neck?.feed(t == null ? null : (_tracker.front ? t : -t));
      case RecoveryKind.noseLine:
        v = dark ? null : RecoveryMath.noseLine(f.face);
        _capture?.feed(v);
      case RecoveryKind.faceBalance:
        v = dark ? null : RecoveryMath.faceBalance(f.face);
        _capture?.feed(v);
      default:
        // Tape and depth measures have their own screens.
        return;
    }
    final now = _now();
    List<RecoveryEntry>? results;
    final c = _capture, n = _neck;
    if (c != null && c.done) {
      final r = c.result(now);
      results = r == null ? const [] : [r];
    } else if (n != null && n.done) {
      results = [?n.left.result(now), ?n.right.result(now)];
    }
    setState(() {
      _frame = f;
      _live = v;
      if (results != null) {
        _results = results;
        _tracker.stop();
      }
    });
  }

  void _retake() {
    setState(() {
      _results = null;
      _capture = widget.kind == RecoveryKind.neckTurn ? null : RecoveryCapture(widget.kind, side: widget.side);
      _neck = widget.kind == RecoveryKind.neckTurn ? NeckTurnCapture() : null;
    });
    _start();
  }

  Future<void> _save() async {
    final r = _results;
    if (r == null || r.isEmpty) return;
    setState(() => _saving = true);
    await widget.vault.addRecovery(r);
    if (mounted) Navigator.of(context).pop(true);
  }

  String get _title {
    final s = widget.side;
    return widget.kind.sided && s != null && widget.kind != RecoveryKind.neckTurn
        ? '${s.label} ${widget.kind.label.toLowerCase()}'
        : widget.kind.label;
  }

  @override
  Widget build(BuildContext context) {
    final c = _tracker.controller;
    final results = _results;
    final progress = _capture?.progress ?? _neck?.progress ?? 0;
    final tryNo = _capture?.currentTry;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(_title),
        actions: [
          if (_tracker.canSwitch && results == null)
            IconButton(tooltip: 'Switch camera', onPressed: _switchCamera, icon: const Icon(Icons.cameraswitch_rounded)),
        ],
      ),
      body: SafeArea(
        child: results != null
            ? _ResultView(results: results, before: _before, beforeOther: _beforeOther, saving: _saving, onSave: _save, onRetake: _retake)
            : Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                    child: Text(widget.kind.how, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 15)),
                  ),
                  Expanded(
                    child: _error != null
                        ? Center(child: Text(_error!, style: const TextStyle(color: Colors.white)))
                        : c == null || !c.value.isInitialized
                            ? const Center(child: CircularProgressIndicator())
                            : Center(
                                child: AspectRatio(
                                  aspectRatio: 1 / c.value.aspectRatio,
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      CameraPreview(c),
                                      CustomPaint(painter: _GuidePainter(kind: widget.kind, side: widget.side ?? BodySide.left, frame: _frame)),
                                    ],
                                  ),
                                ),
                              ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                    child: Column(
                      children: [
                        Text(
                          _live == null
                              ? (widget.kind.usesFace ? 'Keep your face in view' : 'Keep the whole limb in view')
                              : 'Now: ${widget.kind.unit == '%' ? '${_live!.round()}%' : '${_live!.round()}°'}',
                          style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 6),
                        if (tryNo != null)
                          Text('Try ${tryNo > RecoveryCapture.tries ? RecoveryCapture.tries : tryNo} of ${RecoveryCapture.tries}',
                              style: const TextStyle(color: Colors.white70)),
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(99),
                          child: LinearProgressIndicator(
                            value: progress.clamp(0.0, 1.0).toDouble(),
                            minHeight: 6,
                            backgroundColor: Colors.white24,
                            color: const Color(0xFF7CE0A3),
                          ),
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

class _ResultView extends StatelessWidget {
  final List<RecoveryEntry> results;
  final RecoverySeries? before;
  final RecoverySeries? beforeOther;
  final bool saving;
  final VoidCallback onSave;
  final VoidCallback onRetake;

  const _ResultView({
    required this.results,
    required this.before,
    required this.beforeOther,
    required this.saving,
    required this.onSave,
    required this.onRetake,
  });

  @override
  Widget build(BuildContext context) {
    if (results.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Not enough clear frames. Try again in better light.', style: TextStyle(color: Colors.white)),
            const SizedBox(height: 12),
            FilledButton(onPressed: onRetake, child: const Text('Try again')),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Spacer(),
          for (final r in results) ...[
            Text(r.label, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 16)),
            Text(r.valueLabel,
                textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 56, fontWeight: FontWeight.w800)),
            Builder(builder: (_) {
              final prev = r.side == BodySide.right && r.kind == RecoveryKind.neckTurn ? beforeOther : before;
              if (prev == null) {
                return const Text('This becomes your week 1.', textAlign: TextAlign.center, style: TextStyle(color: Colors.white70));
              }
              final next = RecoverySeries(r.kind, r.side, [...prev.entries, r]);
              return Text(next.changeLabel, textAlign: TextAlign.center, style: TextStyle(color: _trendColor(next.trend), fontWeight: FontWeight.w700));
            }),
            if (r.quality < 0.5)
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text('Many frames were unclear — this one is rougher.', textAlign: TextAlign.center, style: TextStyle(color: Colors.white54)),
              ),
            const SizedBox(height: 20),
          ],
          const Spacer(),
          FilledButton(onPressed: saving ? null : onSave, child: const Text('Save check-in')),
          TextButton(onPressed: onRetake, style: TextButton.styleFrom(foregroundColor: Colors.white70), child: const Text('Retake')),
        ],
      ),
    );
  }
}

/// Draws the limb being measured, or the face midline and nose line.
class _GuidePainter extends CustomPainter {
  final RecoveryKind kind;
  final BodySide side;
  final TrackedFrame frame;

  _GuidePainter({required this.kind, required this.side, required this.frame});

  @override
  void paint(Canvas canvas, Size size) {
    Offset s(Offset p) => Offset(p.dx * size.width, p.dy * size.height);
    final line = Paint()
      ..color = const Color(0xFF7CE0A3)
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    final dot = Paint()..color = Colors.white;
    if (!kind.usesFace) {
      final names = switch (kind) {
        RecoveryKind.kneeBend => ['Hip', 'Knee', 'Ankle'],
        RecoveryKind.elbowBend => ['Shoulder', 'Elbow', 'Wrist'],
        _ => ['Hip', 'Shoulder', 'Elbow'],
      };
      final pts = [for (final n in names) frame.body['${side.name}$n']];
      if (pts.any((p) => p == null || p.likelihood < 0.7)) return;
      final a = s(pts[0]!.at), b = s(pts[1]!.at), c = s(pts[2]!.at);
      canvas.drawLine(a, b, line);
      canvas.drawLine(b, c, line);
      for (final p in [a, b, c]) {
        canvas.drawCircle(p, 6, dot);
      }
      return;
    }
    final lm = frame.face;
    if (lm.length <= MirrorAnchors.leftFaceEdge) return;
    final mid = Paint()
      ..color = Colors.white54
      ..strokeWidth = 1.5;
    canvas.drawLine(s(lm[MirrorAnchors.forehead]), s(lm[MirrorAnchors.chin]), mid);
    if (kind == RecoveryKind.noseLine) {
      canvas.drawLine(s(lm[MirrorAnchors.noseBridge]), s(lm[MirrorAnchors.noseTip]), line);
    } else {
      for (final i in [33, 263, 61, 291, 234, 454]) {
        canvas.drawCircle(s(lm[i]), 3.5, dot);
      }
    }
  }

  @override
  bool shouldRepaint(_GuidePainter old) => old.frame != frame;
}
