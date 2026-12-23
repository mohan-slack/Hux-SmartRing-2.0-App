/// DEBUG BUILDS ONLY. Phase 4 accuracy sessions: a few good frames per
/// sitting → face proportions from the fitted 3D head, saved as numbers
/// (encrypted in Health Records) with a participant code, plus the
/// same-day iPhone Face check when there is one. Export as CSV to judge,
/// after about two weeks, whether an Android Face check estimate is steady
/// enough. Frames stay in memory; no photo, point or face shape is kept.
library;

import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/face/face_ratios.dart';
import '../../core/face/glr_service.dart';
import '../../core/face/gnm_fitter.dart';
import '../../core/vault/vault_service.dart';
import '../vault/live_tracker.dart';

class AccuracySessionScreen extends StatefulWidget {
  final VaultService vault;
  const AccuracySessionScreen({super.key, required this.vault});

  @override
  State<AccuracySessionScreen> createState() => _AccuracySessionScreenState();
}

class _AccuracySessionScreenState extends State<AccuracySessionScreen> {
  static const framesNeeded = 5;

  final _code = TextEditingController(text: 'P1');
  final LiveTracker _tracker = LiveTracker(face: true);
  GnmFitter? _fitter;
  FaceRatioPoints? _points;
  List<AccuracySession> _sessions = const [];
  final List<FaceRatios> _got = [];
  bool _running = false, _fitting = false;
  String _status = '';
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _tracker.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final d = await widget.vault.load();
    if (mounted) setState(() => _sessions = d.accuracy);
  }

  Future<void> _startSession() async {
    final engine = await GlrService.instance.engine();
    final fitter = await GlrService.instance.fitter();
    if (engine == null || fitter == null) {
      setState(() => _error = 'Face model not on this phone yet: download it from a Face balance check-in first.');
      return;
    }
    _fitter = fitter;
    _points = FaceRatioPoints.pick(fitter.model, engine.roles);
    _tracker
      ..glr = engine
      ..fitter = fitter;
    _got.clear();
    setState(() {
      _running = true;
      _error = null;
      _status = 'Look straight at the phone, face relaxed';
    });
    final err = await _tracker.start(_onFrame);
    if (err != null && mounted) setState(() => _error = err);
  }

  void _onFrame(TrackedFrame f) {
    if (!mounted || !_running || _fitting) return;
    final yaw = f.gnmYaw, pitch = f.gnmPitch, act = f.gnmActivity;
    String? why;
    if (f.gnmFacePx.isEmpty) {
      why = 'Keep your face in view';
    } else if (yaw == null || pitch == null || act == null) {
      why = 'Getting ready…';
    } else if (yaw.abs() > 3) {
      why = 'Look straight at the phone';
    } else if (pitch.abs() > 10) {
      why = 'Hold the phone at eye level';
    } else if (act >= GnmFitter.relaxedBelow) {
      why = 'Relax your face';
    } else if ((f.gnmSigma ?? 1) > 0.02) {
      why = 'Hold still';
    }
    if (why != null) {
      setState(() => _status = why!);
      return;
    }
    _fitting = true;
    final m = _fitter!.model;
    final pts = GnmFitter.normalise([for (final p in f.gnmFacePx.take(m.points)) (x: p.dx, y: p.dy)], m.points);
    _ratios(_fitter!, _points!, pts).then((r) {
      if (!mounted) return;
      if (r != null) _got.add(FaceRatios(r[0], r[1], r[2]));
      setState(() => _status = 'Good frames: ${_got.length} of $framesNeeded');
      if (_got.length >= framesNeeded) _finish();
    }).whenComplete(() => _fitting = false);
  }

  /// Full fit (head shape) on one frame, off the UI thread → ratios.
  static Future<List<double>?> _ratios(GnmFitter f, FaceRatioPoints p, List<({double x, double y})> pts) =>
      Isolate.run(() {
        final fit = f.fit(pts);
        if (fit == null) return null;
        return p.of(FaceRatioPoints.neutral(f.model, Float64List.fromList(fit.identity)))?.values;
      });

  Future<void> _finish() async {
    _running = false;
    await _tracker.stop();
    final now = DateTime.now();
    final d = await widget.vault.load();
    final today = d.faceChecks.where((c) => c.at.year == now.year && c.at.month == now.month && c.at.day == now.day);
    final iphone = today.isEmpty ? null : today.last.metrics;
    final code = _code.text.trim().isEmpty ? 'P?' : _code.text.trim();
    final s = AccuracySession(
      at: now,
      participant: code,
      ratios: FaceRatios.median(_got),
      spread: FaceRatios.spread(_got),
      frames: _got.length,
      iphoneCheekMm: iphone?.cheekWidthMm,
      iphoneJawMm: iphone?.jawWidthMm,
      iphoneFullnessMm: iphone?.fullnessMm,
    );
    await widget.vault.addAccuracy(s);
    await _load();
    if (mounted) setState(() => _status = 'Saved: ${s.toCsv()}');
  }

  Future<void> _export() async {
    final csv = AccuracySession.csv(_sessions);
    await SharePlus.instance.share(ShareParams(
      files: [XFile.fromData(utf8.encode(csv), mimeType: 'text/csv', name: 'hux-face-accuracy.csv')],
      subject: 'HUX face accuracy sessions',
      sharePositionOrigin: const Rect.fromLTWH(0, 0, 1, 1),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final c = _tracker.controller;
    return Scaffold(
      appBar: AppBar(title: const Text('Face accuracy (debug)'), actions: [
        IconButton(tooltip: 'Export CSV', onPressed: _sessions.isEmpty ? null : _export, icon: const Icon(Icons.ios_share)),
      ]),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'For volunteer adults with their consent. Use a code (P1, P2…), never a name. '
            'Same light, same spot, phone at eye level. On iPhone, do a Face check the same day too.',
          ),
          const SizedBox(height: 12),
          TextField(controller: _code, decoration: const InputDecoration(labelText: 'Participant code')),
          const SizedBox(height: 12),
          if (_running && c != null && c.value.isInitialized)
            AspectRatio(aspectRatio: 1 / c.value.aspectRatio, child: CameraPreview(c)),
          if (_error != null) Text(_error!, style: const TextStyle(color: Colors.red)),
          if (_status.isNotEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(_status)),
          FilledButton(onPressed: _running ? null : _startSession, child: const Text('Start a session')),
          const SizedBox(height: 16),
          Text('${_sessions.length} sessions saved', style: const TextStyle(fontWeight: FontWeight.w700)),
          for (final s in _sessions.reversed.take(20))
            Text('${s.at.toLocal().toString().substring(0, 16)}  ${s.participant}  '
                'cheek ${s.ratios.cheekWidth.toStringAsFixed(3)}  lower ${s.ratios.jawWidth.toStringAsFixed(3)}  '
                'full ${s.ratios.fullness.toStringAsFixed(3)}'),
          if (_sessions.isNotEmpty)
            TextButton(
              onPressed: () async {
                await widget.vault.clearAccuracy();
                await _load();
              },
              child: const Text('Delete all sessions'),
            ),
        ],
      ),
    );
  }
}
