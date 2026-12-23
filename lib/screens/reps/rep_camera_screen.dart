/// Camera reps: lean the phone against a wall; HUX counts squats, lunges
/// and push-ups, or times a plank only while it's held, with one spoken
/// correction at a time. Frames stay in memory; nothing is recorded,
/// saved or sent. Pops a [RepResult] ("about 18 squats") or null.
library;

import 'package:camera/camera.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../core/media/exercise_clips.dart';
import '../../core/plans/speaker.dart';
import '../../core/reps/rep_counter.dart';
import '../../core/vault/mirror_anchors.dart' show BodyPoint;
import '../../widgets/exercise_clip.dart';
import '../vault/live_tracker.dart';

class RepCameraScreen extends StatefulWidget {
  final RepExercise exercise;
  final Speaker speaker;

  /// "Last time: about 14" (from the rep log), shown before starting.
  final int? lastTime;

  /// 3D clip of the movement, shown in a corner until Start; null = none.
  final ClipRef? demo;

  const RepCameraScreen({super.key, required this.exercise, required this.speaker, this.lastTime, this.demo});

  @override
  State<RepCameraScreen> createState() => _RepCameraScreenState();
}

class _RepCameraScreenState extends State<RepCameraScreen> {
  final LiveTracker _tracker = LiveTracker(face: false);
  late final RepCounter _counter = RepCounter(widget.exercise);
  Map<String, BodyPoint> _body = const {};
  String? _error;
  String? _cue;
  bool _started = false;

  /// Quiet mode: corrections on screen only, no voice (early mornings).
  bool _quiet = false;
  int _lastSpokenReps = -1;

  @override
  void initState() {
    super.initState();
    widget.speaker.setLanguage('en-IN');
    _openCamera();
  }

  @override
  void dispose() {
    _tracker.dispose();
    widget.speaker.stop();
    try {
      WakelockPlus.disable();
    } catch (_) {}
    super.dispose();
  }

  Future<void> _openCamera() async {
    final err = await _tracker.start(_onFrame);
    if (mounted) setState(() => _error = err);
  }

  Future<void> _switchCamera() async {
    await _tracker.stop();
    _tracker.front = !_tracker.front;
    setState(() {});
    await _openCamera();
  }

  void _say(String text) {
    if (!_quiet) widget.speaker.speak(text);
  }

  void _onFrame(TrackedFrame f) {
    if (!mounted) return;
    if (!_started) {
      setState(() => _body = f.body);
      return;
    }
    final cue = _counter.add(f.body, DateTime.now());
    if (cue != null) _say(cue.text);
    final reps = _counter.reps;
    if (!widget.exercise.isHold && reps != _lastSpokenReps && reps > 0) {
      _lastSpokenReps = reps;
      _say('$reps');
    }
    setState(() {
      _body = f.body;
      if (cue != null) _cue = cue.text;
    });
  }

  void _start() {
    try {
      WakelockPlus.enable();
    } catch (_) {}
    setState(() => _started = true);
    _say(widget.exercise.isHold ? 'Hold when you are ready.' : 'Start when you are ready.');
  }

  Future<void> _finish() async {
    await _tracker.stop();
    if (!mounted) return;
    final summary = _counter.summary();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Done'),
        content: Text('${summary[0].toUpperCase()}${summary.substring(1)}.\n\n'
            'Camera counting is still being tested, so HUX says "about" for now.'),
        actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
      ),
    );
    final RepResult result = (
      exercise: widget.exercise,
      count: widget.exercise.isHold ? _counter.held.inSeconds : _counter.reps,
      summary: summary,
    );
    if (mounted) Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    final c = _tracker.controller;
    final e = widget.exercise;
    final big = e.isHold ? '${_counter.held.inSeconds}s' : '${_counter.reps}';
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        // The app theme's title colour is dark; keep it readable on black.
        title: Text(e.label, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700)),
        actions: [
          IconButton(
            tooltip: _quiet ? 'Voice off (quiet mode)' : 'Voice on',
            icon: Icon(_quiet ? Icons.volume_off_rounded : Icons.volume_up_rounded),
            onPressed: () => setState(() => _quiet = !_quiet),
          ),
          if (_tracker.canSwitch && !_started)
            IconButton(tooltip: 'Switch camera', icon: const Icon(Icons.cameraswitch_rounded), onPressed: _switchCamera),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Text(e.setup, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 15)),
            ),
            // How the move looks, until counting starts (then the camera gets the room).
            if (!_started && widget.demo != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 260),
                  child: ExerciseClip(clip: widget.demo!, semanticLabel: '${e.label}, 3D demonstration'),
                ),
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
                                CustomPaint(painter: _BodyPainter(_body)),
                                if (_started)
                                  Align(
                                    alignment: Alignment.topCenter,
                                    child: Padding(
                                      padding: const EdgeInsets.only(top: 12),
                                      child: Text(big,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 72,
                                            fontWeight: FontWeight.w800,
                                            shadows: [Shadow(blurRadius: 8)],
                                          )),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Column(
                children: [
                  if (!_started && widget.lastTime != null)
                    Text(
                      widget.exercise.isHold ? 'Last time: about ${widget.lastTime} seconds' : 'Last time: about ${widget.lastTime}',
                      style: const TextStyle(color: Colors.white70, fontSize: 15),
                    ),
                  if (_cue != null)
                    Text(_cue!, style: const TextStyle(color: Color(0xFFFFD27A), fontSize: 17, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _error != null ? null : (_started ? _finish : _start),
                      child: Text(_started ? 'Finish' : 'Start'),
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text('Nothing is recorded or sent. The camera picture stays on this phone.',
                      style: TextStyle(color: Colors.white60, fontSize: 12)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A thin outline over the body; joints the camera is sure of in green.
class _BodyPainter extends CustomPainter {
  final Map<String, BodyPoint> body;
  _BodyPainter(this.body);

  static const _bones = [
    ['leftShoulder', 'rightShoulder'],
    ['leftShoulder', 'leftElbow'],
    ['leftElbow', 'leftWrist'],
    ['rightShoulder', 'rightElbow'],
    ['rightElbow', 'rightWrist'],
    ['leftShoulder', 'leftHip'],
    ['rightShoulder', 'rightHip'],
    ['leftHip', 'rightHip'],
    ['leftHip', 'leftKnee'],
    ['leftKnee', 'leftAnkle'],
    ['rightHip', 'rightKnee'],
    ['rightKnee', 'rightAnkle'],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    Offset s(Offset p) => Offset(p.dx * size.width, p.dy * size.height);
    final line = Paint()
      ..color = const Color(0xCC7CE0A3)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    for (final b in _bones) {
      final p = body[b[0]], q = body[b[1]];
      if (p == null || q == null || p.likelihood < RepCounter.minLikelihood || q.likelihood < RepCounter.minLikelihood) continue;
      canvas.drawLine(s(p.at), s(q.at), line);
    }
  }

  @override
  bool shouldRepaint(_BodyPainter old) => old.body != body;
}
