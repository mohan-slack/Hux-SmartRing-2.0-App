/// Mirror view: the live camera, with every body part that has a Vault
/// record (or recent pain) lit up where it is on YOUR body right now.
///
/// - Face mode: front camera + 478-point face mesh (MediaPipe), for
///   head, face, eyes, ears, nose, mouth and neck records.
/// - Body mode: 33-point body tracking (ML Kit) for everything else.
///   Stand back so the whole body is in view, or use the back camera.
/// - Frames are processed in memory on the phone. Nothing is recorded,
///   saved or sent.
/// - The glow marks where a record belongs. It is not a scan of you.
library;

import 'dart:ui' as ui;

import 'package:camera/camera.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/vault/mirror_anchors.dart';
import '../../core/vault/personal_fit.dart';
import '../../core/vault/vault_models.dart';
import '../../core/vault/vault_service.dart';
import '../../theme/hux_tokens.dart';
import 'body_map_screen.dart' show painColor;
import 'live_tracker.dart';
import 'vault_record_screen.dart';
import 'vault_widgets.dart';

enum MirrorMode { face, body }

/// One thing to light up: a part (and side) with its records / pain.
class _Mark {
  final BodyPart part;
  final BodySide? side;
  final List<VaultDoc> records;
  final int pain;

  _Mark(this.part, this.side, this.records, this.pain);

  String get label => part.paired && side != null ? '${side!.label} ${part.label.toLowerCase()}' : part.label;

  bool get fracture => records.any((d) => RegExp(r'fractur', caseSensitive: false).hasMatch(d.findings));

  Color get color => pain > 0 && records.isEmpty
      ? painColor(pain)
      : records.isEmpty
          ? vaultColor
          : vaultTypeColor(records.first.type);
}

class MirrorScreen extends StatefulWidget {
  final VaultService vault;
  final DateTime Function()? now;

  const MirrorScreen({super.key, required this.vault, this.now});

  @override
  State<MirrorScreen> createState() => _MirrorScreenState();
}

class _MirrorScreenState extends State<MirrorScreen> with WidgetsBindingObserver {
  MirrorMode _mode = MirrorMode.face;

  /// Camera + face / body tracking (shared with recovery check-ins).
  final LiveTracker _tracker = LiveTracker(face: true);
  bool _running = false;
  String? _error;

  List<_Mark> _marks = const [];

  /// Latest anchors, normalised to the preview (already mirrored).
  Map<_Mark, List<Offset>> _anchors = const {};
  List<Offset> _faceLine = const []; // nose bridge → tip, for a fracture line
  double _scale = 0.2;
  final Map<String, OneEuroPoint> _smooth = {};
  final Stopwatch _clock = Stopwatch()..start();
  DateTime? _lastSeen;

  // Personal fit.
  PersonalFit? _fit;
  FaceFitSession? _faceSession;
  BodyFitSession? _bodySession;
  FitPrompt? _fitPrompt;
  bool _nudging = false;
  List<Offset> _lastLm = const [];
  Map<String, BodyPoint> _lastPts = const {};

  bool get _fitting => _faceSession != null || _bodySession != null;
  MirrorNudge get _nudge =>
      (_mode == MirrorMode.face ? _fit?.faceNudge : _fit?.bodyNudge) ?? MirrorNudge.none;

  DateTime _now() => (widget.now ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    VaultSecure.set(true);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    VaultSecure.set(false);
    _tracker.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Release the camera in the background; reopen on return.
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused) {
      _stopCamera();
    } else if (state == AppLifecycleState.resumed && !_running) {
      _startCamera();
    }
  }

  Future<void> _load() async {
    try {
      final data = (await widget.vault.load()).of(null);
      final now = _now();
      final marks = <String, _Mark>{};
      for (final d in data.sorted) {
        final p = d.part;
        if (p == null || p == BodyPart.wholeBody || p == BodyPart.skin) continue;
        final side = p.paired ? d.side : null;
        final key = '${p.name}|${side?.name}';
        marks.putIfAbsent(key, () => _Mark(p, side, [], 0)).records.add(d);
      }
      for (final e in data.recentPain(now)) {
        if (e.level <= 0) continue;
        final key = '${e.part.name}|${e.side?.name}';
        final old = marks[key];
        marks[key] = _Mark(e.part, e.side, old?.records ?? [], e.level);
      }
      _marks = marks.values.toList();
      _fit = data.fit;
      // Start where the records are.
      if (_marks.isNotEmpty && _marks.every((m) => !MirrorAnchors.faceParts.contains(m.part) && m.part != BodyPart.neck)) {
        _mode = MirrorMode.body;
      }
    } on VaultLockedOut {
      _marks = const [];
    }
    if (!mounted) return;
    await _startCamera();
  }

  Future<void> _startCamera() async {
    _tracker.face = _mode == MirrorMode.face;
    _running = true;
    final err = await _tracker.start(_onTracked);
    if (!mounted) return;
    setState(() {
      _error = err;
      _running = err == null;
    });
  }

  Future<void> _stopCamera() async {
    _running = false;
    await _tracker.stop();
  }

  Future<void> _switchCamera() async {
    await _stopCamera();
    _smooth.clear();
    _tracker.front = !_tracker.front;
    setState(() => _anchors = const {});
    await _startCamera();
  }

  void _setMode(MirrorMode m) {
    setState(() {
      _mode = m;
      _anchors = const {};
      _smooth.clear();
      _error = null;
    });
    _tracker.face = m == MirrorMode.face;
  }

  void _onTracked(TrackedFrame f) {
    if (!mounted) return;
    if (_mode == MirrorMode.face && _tracker.faceFailed) {
      setState(() => _error = "Face tracking isn't available on this phone. Body mode still works.");
      return;
    }
    final anchors = _mode == MirrorMode.face ? _faceAnchors(f.face) : _bodyAnchors(f.body);
    if (_fitting) {
      _feedFit(f.brightness);
      return;
    }
    final t = _clock.elapsed;
    final smoothed = <_Mark, List<Offset>>{};
    for (final e in anchors.entries) {
      smoothed[e.key] = [
        for (var i = 0; i < e.value.length; i++)
          (_smooth['${e.key.label}#$i'] ??= OneEuroPoint()).filter(e.value[i], t),
      ];
    }
    setState(() {
      _anchors = smoothed;
      if (smoothed.isNotEmpty) _lastSeen = DateTime.now();
    });
  }

  Map<_Mark, List<Offset>> _faceAnchors(List<Offset> lm) {
    _lastLm = lm;
    if (lm.isEmpty) {
      _faceLine = const [];
      return const {};
    }
    _scale = MirrorAnchors.faceWidth(lm) ?? _scale;
    _faceLine = lm.length > MirrorAnchors.noseTip ? [lm[MirrorAnchors.noseBridge], lm[MirrorAnchors.noseTip]] : const [];
    final nudge = _fit?.faceNudge ?? MirrorNudge.none;
    return {
      for (final m in _marks)
        if (MirrorAnchors.faceParts.contains(m.part) || m.part == BodyPart.neck)
          m: [for (final a in MirrorAnchors.face(lm, m.part)) nudge.apply(a, _scale)],
    }..removeWhere((_, v) => v.isEmpty);
  }

  Map<_Mark, List<Offset>> _bodyAnchors(Map<String, BodyPoint> raw) {
    _lastPts = raw;
    _faceLine = const [];
    if (raw.isEmpty) return const {};
    // Bones that suddenly look longer than this person's are tracking jumps.
    final pts = _fit?.body?.plausible(raw) ?? raw;
    _scale = MirrorAnchors.bodyScale(pts) ?? _scale;
    final nudge = _fit?.bodyNudge ?? MirrorNudge.none;
    return {
      for (final m in _marks) m: [for (final a in MirrorAnchors.body(pts, m.part, m.side)) nudge.apply(a, _scale)],
    }..removeWhere((_, v) => v.isEmpty);
  }

  void _startFit() {
    setState(() {
      _nudging = false;
      _faceSession = _mode == MirrorMode.face ? FaceFitSession() : null;
      _bodySession = _mode == MirrorMode.body ? BodyFitSession() : null;
      _fitPrompt = FitPrompt(_mode == MirrorMode.face ? 'Look straight at the phone' : 'Step back so your whole body is in view');
    });
  }

  void _cancelFit() => setState(() {
        _faceSession = null;
        _bodySession = null;
        _fitPrompt = null;
      });

  void _feedFit(double? brightness) {
    final face = _faceSession;
    final body = _bodySession;
    final FitPrompt prompt;
    if (face != null) {
      prompt = _lastLm.isEmpty ? const FitPrompt('Keep your whole face in view') : face.feed(_lastLm, brightness: brightness);
      if (face.done) {
        _finishFit(face: face.result());
        return;
      }
    } else if (body != null) {
      prompt = _lastPts.isEmpty ? const FitPrompt('Step back so your whole body is in view') : body.feed(_lastPts, brightness: brightness);
      if (body.done) {
        _finishFit(body: body.result());
        return;
      }
    } else {
      return;
    }
    setState(() => _fitPrompt = prompt);
  }

  Future<void> _finishFit({FaceFit? face, BodyFit? body}) async {
    final now = _now();
    final old = _fit;
    final fit = old == null ? PersonalFit(face: face, body: body, at: now) : old.copyWith(face: face, body: body, at: now);
    setState(() {
      _fit = fit;
      _faceSession = null;
      _bodySession = null;
      _fitPrompt = null;
      _nudging = true;
    });
    try {
      await widget.vault.saveFit(fit);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Couldn't save the fit. Try again.")));
      }
    }
  }

  Future<void> _saveNudge(MirrorNudge n) async {
    final now = _now();
    final fit = (_fit ?? PersonalFit(at: now)).copyWith(
      faceNudge: _mode == MirrorMode.face ? n : null,
      bodyNudge: _mode == MirrorMode.body ? n : null,
    );
    setState(() => _fit = fit);
    await widget.vault.saveFit(fit);
  }

  void _tapAt(Offset local, Size size) {
    _Mark? best;
    var bestD = double.infinity;
    for (final e in _anchors.entries) {
      for (final a in e.value) {
        final d = (Offset(a.dx * size.width, a.dy * size.height) - local).distance;
        if (d < bestD) {
          bestD = d;
          best = e.key;
        }
      }
    }
    if (best != null && bestD < 60) _openMark(best);
  }

  Future<void> _openMark(_Mark m) async {
    final doc = await showModalBottomSheet<VaultDoc>(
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
              Text(m.label, style: Theme.of(c).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
              if (m.pain > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('Pain ${m.pain}/10 recently', style: TextStyle(color: painColor(m.pain), fontWeight: FontWeight.w700)),
                ),
              const SizedBox(height: 8),
              for (final d in m.records)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(vaultIcon(d.type), color: vaultTypeColor(d.type)),
                  title: Text(d.title),
                  subtitle: Text(vaultDate(d.date)),
                  onTap: () => Navigator.pop(c, d),
                ),
              if (m.records.isEmpty) const Text('No records here yet.'),
            ],
          ),
        ),
      ),
    );
    if (doc == null || !mounted) return;
    await _stopCamera();
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<bool>(builder: (_) => VaultRecordScreen(doc: doc, vault: widget.vault)));
    if (mounted) await _startCamera();
  }

  String _fitSummary() {
    final f = _fit;
    if (f == null) return '';
    if (_mode == MirrorMode.face) {
      final face = f.face;
      if (face == null) return '';
      final mm = face.faceWidthMm;
      return mm == null ? 'Fitted to your face.' : 'Fitted to your face (about ${mm.round()} mm wide, measured from your iris).';
    }
    return f.body == null ? '' : 'Fitted to your body proportions.';
  }

  @override
  Widget build(BuildContext context) {
    final c = _tracker.controller;
    final seen = _lastSeen != null && DateTime.now().difference(_lastSeen!) < const Duration(seconds: 1);
    final hint = _marks.isEmpty
        ? 'No records with a body part yet. Add one from the Body Map.'
        : _mode == MirrorMode.face
            ? (seen ? 'Tap a glow to open its record' : 'Hold the phone at arm\'s length, face in view')
            : (seen ? 'Tap a glow to open its record' : 'Step back so your whole body is in view');
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Mirror'),
        actions: [
          if (_marks.isNotEmpty)
            IconButton(tooltip: 'Fit the mirror to me', onPressed: _fitting ? _cancelFit : _startFit, icon: Icon(_fitting ? Icons.close_rounded : Icons.tune_rounded)),
          if (_tracker.canSwitch)
            IconButton(tooltip: 'Switch camera', onPressed: _switchCamera, icon: const Icon(Icons.cameraswitch_rounded)),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: SegmentedButton<MirrorMode>(
                showSelectedIcon: false,
                style: SegmentedButton.styleFrom(
                  foregroundColor: Colors.white,
                  selectedForegroundColor: Colors.black,
                  selectedBackgroundColor: Colors.white,
                ),
                segments: const [
                  ButtonSegment(value: MirrorMode.face, label: Text('Face'), icon: Icon(Icons.face_rounded)),
                  ButtonSegment(value: MirrorMode.body, label: Text('Body'), icon: Icon(Icons.accessibility_new_rounded)),
                ],
                selected: {_mode},
                onSelectionChanged: (s) => _setMode(s.first),
              ),
            ),
            Expanded(
              child: _error != null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white)),
                      ),
                    )
                  : c == null || !c.value.isInitialized
                      ? const Center(child: CircularProgressIndicator())
                      : Center(
                          child: AspectRatio(
                            aspectRatio: 1 / c.value.aspectRatio,
                            child: LayoutBuilder(
                              builder: (_, box) => GestureDetector(
                                onTapUp: (d) => _tapAt(d.localPosition, box.biggest),
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    CameraPreview(c),
                                    CustomPaint(
                                      painter: _GlowPainter(
                                        anchors: _fitting ? const {} : _anchors,
                                        scale: _scale * _nudge.size,
                                        faceLine: _anchors.keys.any((m) => m.part == BodyPart.nose && m.fracture) ? _faceLine : const [],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
            ),
            if (_fitting)
              _FitPanel(
                prompt: _fitPrompt,
                progress: _faceSession?.progress ?? _bodySession?.progress ?? 0,
                onCancel: _cancelFit,
              )
            else if (_nudging)
              _NudgePanel(
                nudge: _nudge,
                summary: _fitSummary(),
                onChanged: (n) => setState(() {
                  final f = _fit ?? PersonalFit(at: _now());
                  _fit = _mode == MirrorMode.face ? f.copyWith(faceNudge: n) : f.copyWith(bodyNudge: n);
                }),
                onDone: () async {
                  await _saveNudge(_nudge);
                  if (mounted) setState(() => _nudging = false);
                },
              )
            else ...[
              if (_marks.isNotEmpty && (_fit == null || _fit!.isStale(_now()) ||
                  (_mode == MirrorMode.face ? _fit!.face == null : _fit!.body == null)))
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white54)),
                    onPressed: _startFit,
                    icon: const Icon(Icons.tune_rounded),
                    label: Text(_fit != null && _fit!.isStale(_now()) ? 'Refit the mirror to you (1 min)' : 'Fit the mirror to you (1 min)'),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                child: Text(hint, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 15)),
              ),
            ],
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: Text(
                'Your records, placed on your body. Not a scan of you. Nothing is recorded.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GlowPainter extends CustomPainter {
  final Map<_Mark, List<Offset>> anchors;
  final double scale;
  final List<Offset> faceLine;

  _GlowPainter({required this.anchors, required this.scale, required this.faceLine});

  @override
  void paint(Canvas canvas, Size size) {
    final unit = scale * size.width;
    for (final e in anchors.entries) {
      final m = e.key;
      for (final a in e.value) {
        final c = Offset(a.dx * size.width, a.dy * size.height);
        final size0 = unit * (MirrorAnchors.faceParts.contains(m.part) ? 0.22 : 0.35);
        final r = size0 < 14 ? 14.0 : (size0 > 70 ? 70.0 : size0);
        canvas.drawCircle(
          c,
          r,
          Paint()
            ..shader = ui.Gradient.radial(c, r, [m.color.withValues(alpha: 0.75), m.color.withValues(alpha: 0)]),
        );
        canvas.drawCircle(
          c,
          r * 0.55,
          Paint()
            ..color = Colors.white.withValues(alpha: 0.85)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5,
        );
        if (m.fracture && m.part != BodyPart.nose) _crack(canvas, c - Offset(r * 0.4, r * 0.3), c + Offset(r * 0.4, r * 0.3));
      }
      // Label once per mark, by its first point.
      if (e.value.isNotEmpty) {
        final c = Offset(e.value.first.dx * size.width, e.value.first.dy * size.height);
        final tp = TextPainter(
          text: TextSpan(
            text: m.records.length > 1 ? '${m.label} · ${m.records.length}' : m.label,
            style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700),
          ),
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: 160);
        final box = Rect.fromLTWH(c.dx - tp.width / 2 - 8, c.dy + 18, tp.width + 16, tp.height + 6);
        canvas.drawRRect(RRect.fromRectAndRadius(box, const Radius.circular(10)), Paint()..color = Colors.black.withValues(alpha: 0.55));
        tp.paint(canvas, Offset(box.left + 8, box.top + 3));
      }
    }
    if (faceLine.length == 2) {
      _crack(
        canvas,
        Offset(faceLine[0].dx * size.width, faceLine[0].dy * size.height),
        Offset(faceLine[1].dx * size.width, faceLine[1].dy * size.height),
      );
    }
  }

  /// A thin zig-zag where the report describes a fracture.
  void _crack(Canvas canvas, Offset a, Offset b) {
    final path = Path()..moveTo(a.dx, a.dy);
    const steps = 6;
    final d = b - a;
    final n = d.distance == 0 ? Offset.zero : Offset(-d.dy, d.dx) / d.distance;
    for (var i = 1; i <= steps; i++) {
      final t = i / steps;
      final wiggle = i == steps ? 0.0 : (i.isOdd ? 3.0 : -3.0);
      final p = a + d * t + n * wiggle;
      path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_GlowPainter old) => true;
}

class _FitPanel extends StatelessWidget {
  final FitPrompt? prompt;
  final double progress;
  final VoidCallback onCancel;

  const _FitPanel({required this.prompt, required this.progress, required this.onCancel});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
        child: Column(
          children: [
            Text(
              prompt?.text ?? '',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: prompt?.ok == true ? const Color(0xFF7CE0A3) : Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: progress.clamp(0.0, 1.0).toDouble(),
                minHeight: 6,
                backgroundColor: Colors.white24,
                color: const Color(0xFF7CE0A3),
              ),
            ),
            TextButton(onPressed: onCancel, style: TextButton.styleFrom(foregroundColor: Colors.white70), child: const Text('Cancel')),
          ],
        ),
      );
}

class _NudgePanel extends StatelessWidget {
  final MirrorNudge nudge;
  final String summary;
  final ValueChanged<MirrorNudge> onChanged;
  final VoidCallback onDone;

  const _NudgePanel({required this.nudge, required this.summary, required this.onChanged, required this.onDone});

  @override
  Widget build(BuildContext context) {
    Widget slider(String label, double value, double min, double max, ValueChanged<double> on) => Row(
          children: [
            SizedBox(width: 92, child: Text(label, style: const TextStyle(color: Colors.white, fontSize: 14))),
            Expanded(child: Slider(value: value.clamp(min, max).toDouble(), min: min, max: max, onChanged: on)),
          ],
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (summary.isNotEmpty) Text(summary, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 13)),
          const Text('Line the glow up with where it belongs', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
          slider('Left · right', nudge.dx, -0.3, 0.3, (v) => onChanged(nudge.copyWith(dx: v))),
          slider('Up · down', nudge.dy, -0.3, 0.3, (v) => onChanged(nudge.copyWith(dy: v))),
          slider('Glow size', nudge.size, 0.5, 2.0, (v) => onChanged(nudge.copyWith(size: v))),
          Row(
            children: [
              TextButton(
                onPressed: () => onChanged(MirrorNudge.none),
                style: TextButton.styleFrom(foregroundColor: Colors.white70),
                child: const Text('Reset'),
              ),
              const Spacer(),
              FilledButton(onPressed: onDone, child: const Text('Save fit')),
            ],
          ),
        ],
      ),
    );
  }
}
