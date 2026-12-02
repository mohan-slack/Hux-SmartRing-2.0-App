/// Personal fit for the Mirror: a one-time guided capture that measures
/// THIS person, so glows sit on them and shaky tracking is caught.
///
/// What "trained to the person" means here: no AI model is retrained and
/// no image is kept. HUX averages tracked points over many frames and
/// several head angles, stores a few proportions (encrypted, in the
/// Vault), and lets the user nudge the overlay by hand.
///
/// - Face: front, turn to one side, the other side, chin up, chin down.
///   Real size comes from the iris: about 11.7 mm across in adults
///   (a standard eye-tracking constant), so no card is needed.
/// - Body: stand facing the camera, arms a little out. Bone-length
///   ratios are stored; later frames whose bones suddenly stretch or
///   shrink beyond what a body can do are treated as tracking errors.
/// - Quality gates: light, distance, stillness, and the face fully in view.
/// - Refit after 30 days (faces and bodies change; so does the phone).
library;

import 'dart:ui';

import 'mirror_anchors.dart';

/// Average adult horizontal visible iris diameter, mm.
const irisDiameterMm = 11.7;

Offset _mid(Offset a, Offset b) => Offset((a.dx + b.dx) / 2, (a.dy + b.dy) / 2);
double _d(Offset a, Offset b) => (a - b).distance;

/// Head turn and tilt from face points, scale-free.
class FacePose {
  /// Nose tip position between the face edges: 0.5 = facing the camera.
  final double turn;

  /// Nose tip between eye line and chin: larger = chin down.
  final double tilt;

  const FacePose(this.turn, this.tilt);

  static FacePose? of(List<Offset> lm) {
    if (lm.length <= MirrorAnchors.leftFaceEdge) return null;
    final r = lm[MirrorAnchors.rightFaceEdge];
    final l = lm[MirrorAnchors.leftFaceEdge];
    final tip = lm[MirrorAnchors.noseTip];
    final span = l.dx - r.dx;
    if (span.abs() < 1e-6) return null;
    final eyes = _mid(
      _mid(lm[MirrorAnchors.rightEyeOuter], lm[MirrorAnchors.rightEyeInner]),
      _mid(lm[MirrorAnchors.leftEyeOuter], lm[MirrorAnchors.leftEyeInner]),
    );
    final chin = lm[MirrorAnchors.chin];
    final drop = chin.dy - eyes.dy;
    if (drop.abs() < 1e-6) return null;
    return FacePose((tip.dx - r.dx) / span, (tip.dy - eyes.dy) / drop);
  }
}

class FaceFit {
  /// Eye centre to eye centre, as a share of face width.
  final double eyeSpacing;

  /// Nose bridge to tip, as a share of face width.
  final double noseLength;

  /// Forehead to chin, as a share of face width.
  final double faceHeight;

  /// Face width in mm (from the iris), or null if the iris was not seen.
  final double? faceWidthMm;

  /// Head turn and tilt the user reached (for the "fit quality" line).
  final double turnRange;
  final double tiltRange;

  const FaceFit({
    required this.eyeSpacing,
    required this.noseLength,
    required this.faceHeight,
    this.faceWidthMm,
    this.turnRange = 0,
    this.tiltRange = 0,
  });

  Map<String, Object?> toJson() => {
        'eye': eyeSpacing,
        'nose': noseLength,
        'height': faceHeight,
        if (faceWidthMm != null) 'widthMm': faceWidthMm,
        'turn': turnRange,
        'tilt': tiltRange,
      };

  static FaceFit? fromJson(Object? j) {
    if (j is! Map) return null;
    double? n(String k) => (j[k] as num?)?.toDouble();
    final e = n('eye'), no = n('nose'), h = n('height');
    if (e == null || no == null || h == null) return null;
    return FaceFit(
      eyeSpacing: e,
      noseLength: no,
      faceHeight: h,
      faceWidthMm: n('widthMm'),
      turnRange: n('turn') ?? 0,
      tiltRange: n('tilt') ?? 0,
    );
  }
}

/// Body segments as (from joint, to joint), names as in mirror_anchors.
const bodySegments = <String, (String, String)>{
  'leftUpperArm': ('leftShoulder', 'leftElbow'),
  'rightUpperArm': ('rightShoulder', 'rightElbow'),
  'leftForearm': ('leftElbow', 'leftWrist'),
  'rightForearm': ('rightElbow', 'rightWrist'),
  'leftThigh': ('leftHip', 'leftKnee'),
  'rightThigh': ('rightHip', 'rightKnee'),
  'leftShin': ('leftKnee', 'leftAnkle'),
  'rightShin': ('rightKnee', 'rightAnkle'),
};

class BodyFit {
  /// Segment length as a share of shoulder width.
  final Map<String, double> ratios;

  const BodyFit(this.ratios);

  Map<String, Object?> toJson() => {for (final e in ratios.entries) e.key: e.value};

  static BodyFit? fromJson(Object? j) {
    if (j is! Map) return null;
    final r = <String, double>{
      for (final e in j.entries)
        if (e.key is String && e.value is num && bodySegments.containsKey(e.key)) e.key as String: (e.value as num).toDouble(),
    };
    return r.isEmpty ? null : BodyFit(r);
  }

  /// Drops end-points of segments that are far LONGER than this person's
  /// bone could look (a tracking jump). Shorter is allowed: a limb
  /// pointing at the camera looks short. Uses the current shoulder width.
  Map<String, BodyPoint> plausible(Map<String, BodyPoint> pts, {double maxStretch = 1.5, double minLikelihood = 0.5}) {
    final scale = MirrorAnchors.bodyScale(pts, minLikelihood: minLikelihood);
    if (scale == null || scale <= 0) return pts;
    final out = {...pts};
    for (final e in bodySegments.entries) {
      final ratio = ratios[e.key];
      final (from, to) = e.value;
      final a = out[from], b = out[to];
      if (ratio == null || a == null || b == null) continue;
      if (a.likelihood < minLikelihood || b.likelihood < minLikelihood) continue;
      if (_d(a.at, b.at) > ratio * scale * maxStretch) out.remove(to);
    }
    return out;
  }
}

/// Hand adjustments from the fit screen, per mode.
class MirrorNudge {
  /// Offset as a share of face width (face) or shoulder width (body).
  final double dx;
  final double dy;

  /// Glow size multiplier.
  final double size;

  const MirrorNudge({this.dx = 0, this.dy = 0, this.size = 1});

  static const none = MirrorNudge();

  Offset apply(Offset p, double scale) => Offset(p.dx + dx * scale, p.dy + dy * scale);

  MirrorNudge copyWith({double? dx, double? dy, double? size}) =>
      MirrorNudge(dx: dx ?? this.dx, dy: dy ?? this.dy, size: size ?? this.size);

  Map<String, Object?> toJson() => {'dx': dx, 'dy': dy, 'size': size};

  static MirrorNudge fromJson(Object? j) {
    if (j is! Map) return none;
    double n(String k, double d) => (j[k] as num?)?.toDouble() ?? d;
    return MirrorNudge(dx: n('dx', 0).clamp(-0.5, 0.5).toDouble(), dy: n('dy', 0).clamp(-0.5, 0.5).toDouble(), size: n('size', 1).clamp(0.5, 2.0).toDouble());
  }
}

class PersonalFit {
  final FaceFit? face;
  final BodyFit? body;
  final MirrorNudge faceNudge;
  final MirrorNudge bodyNudge;
  final DateTime at;

  const PersonalFit({this.face, this.body, this.faceNudge = MirrorNudge.none, this.bodyNudge = MirrorNudge.none, required this.at});

  static const refitAfter = Duration(days: 30);

  bool isStale(DateTime now) => now.difference(at) > refitAfter;

  PersonalFit copyWith({FaceFit? face, BodyFit? body, MirrorNudge? faceNudge, MirrorNudge? bodyNudge, DateTime? at}) => PersonalFit(
        face: face ?? this.face,
        body: body ?? this.body,
        faceNudge: faceNudge ?? this.faceNudge,
        bodyNudge: bodyNudge ?? this.bodyNudge,
        at: at ?? this.at,
      );

  Map<String, Object?> toJson() => {
        if (face != null) 'face': face!.toJson(),
        if (body != null) 'body': body!.toJson(),
        'faceNudge': faceNudge.toJson(),
        'bodyNudge': bodyNudge.toJson(),
        'at': at.toUtc().toIso8601String(),
      };

  static PersonalFit? fromJson(Object? j) {
    if (j is! Map) return null;
    final at = DateTime.tryParse((j['at'] as String?) ?? '');
    if (at == null) return null;
    return PersonalFit(
      face: FaceFit.fromJson(j['face']),
      body: BodyFit.fromJson(j['body']),
      faceNudge: MirrorNudge.fromJson(j['faceNudge']),
      bodyNudge: MirrorNudge.fromJson(j['bodyNudge']),
      at: at.toLocal(),
    );
  }
}

// ---- guided capture ------------------------------------------------------

/// What the person should do now. [ok] = this frame was used.
class FitPrompt {
  final String text;
  final bool ok;
  const FitPrompt(this.text, {this.ok = false});
}

/// Light and distance checks shared by both captures. [brightness] is
/// the mean luma 0..255 of the frame (or null if unknown).
String? _qualityIssue({double? brightness, double? size, double tooSmall = 0, double tooBig = 1}) {
  if (brightness != null && brightness < 60) return 'Too dark — face a window or turn on a light';
  if (brightness != null && brightness > 235) return 'Too bright — move out of direct light';
  if (size != null && size < tooSmall) return 'Come a little closer';
  if (size != null && size > tooBig) return 'Move back a little';
  return null;
}

enum FaceStep { front, sideA, sideB, up, down, done }

/// Face capture: 5 views × [framesPerView] good frames each.
class FaceFitSession {
  static const framesPerView = 12;

  FaceStep step = FaceStep.front;
  int _count = 0;
  Offset? _lastTip;
  double? _frontTilt;
  bool? _sideAWasHigh;
  double _minTurn = 0.5, _maxTurn = 0.5, _minTilt = 1, _maxTilt = 0;

  final List<double> _eye = [], _nose = [], _height = [], _widthMm = [];

  double get progress => (step.index * framesPerView + _count) / (FaceStep.done.index * framesPerView);

  bool get done => step == FaceStep.done;

  String get instruction => switch (step) {
        FaceStep.front => 'Look straight at the phone',
        FaceStep.sideA => 'Slowly turn your head to one side',
        FaceStep.sideB => 'Now slowly turn to the other side',
        FaceStep.up => 'Lift your chin a little',
        FaceStep.down => 'Lower your chin a little',
        FaceStep.done => 'Done',
      };

  FitPrompt feed(List<Offset> lm, {double? brightness}) {
    if (done) return const FitPrompt('Done', ok: true);
    final pose = FacePose.of(lm);
    final width = MirrorAnchors.faceWidth(lm);
    if (pose == null || width == null) return const FitPrompt('Keep your whole face in view');
    final issue = _qualityIssue(brightness: brightness, size: width, tooSmall: 0.22, tooBig: 0.75);
    if (issue != null) return FitPrompt(issue);

    final tip = lm[MirrorAnchors.noseTip];
    final moved = _lastTip == null ? 0.0 : _d(tip, _lastTip!) / width;
    _lastTip = tip;
    // Front view must be still; the turns can be in motion.
    if (step == FaceStep.front && moved > 0.03) return const FitPrompt('Hold still');

    final inView = switch (step) {
      FaceStep.front => (pose.turn - 0.5).abs() < 0.06,
      FaceStep.sideA => (pose.turn - 0.5).abs() > 0.12,
      FaceStep.sideB => (pose.turn - 0.5).abs() > 0.12 && (pose.turn > 0.5) != _sideAWasHigh,
      FaceStep.up => pose.tilt < (_frontTilt ?? 0.45) - 0.06,
      FaceStep.down => pose.tilt > (_frontTilt ?? 0.45) + 0.06,
      FaceStep.done => true,
    };
    if (!inView) return FitPrompt(instruction);

    if (pose.turn < _minTurn) _minTurn = pose.turn;
    if (pose.turn > _maxTurn) _maxTurn = pose.turn;
    if (pose.tilt < _minTilt) _minTilt = pose.tilt;
    if (pose.tilt > _maxTilt) _maxTilt = pose.tilt;

    if (step == FaceStep.front) _measure(lm, width, pose);
    if (step == FaceStep.sideA) _sideAWasHigh = pose.turn > 0.5;

    _count++;
    if (_count >= framesPerView) {
      _count = 0;
      step = FaceStep.values[step.index + 1];
    }
    return FitPrompt(done ? 'Done' : instruction, ok: true);
  }

  void _measure(List<Offset> lm, double width, FacePose pose) {
    final re = _mid(lm[MirrorAnchors.rightEyeOuter], lm[MirrorAnchors.rightEyeInner]);
    final le = _mid(lm[MirrorAnchors.leftEyeOuter], lm[MirrorAnchors.leftEyeInner]);
    _eye.add(_d(re, le) / width);
    _nose.add(_d(lm[MirrorAnchors.noseBridge], lm[MirrorAnchors.noseTip]) / width);
    _height.add(_d(lm[MirrorAnchors.forehead], lm[MirrorAnchors.chin]) / width);
    _frontTilt = _frontTilt == null ? pose.tilt : (_frontTilt! * 0.8 + pose.tilt * 0.2);
    // Iris ring: 469..472 (right), 474..477 (left).
    if (lm.length >= 478) {
      final iris = (_d(lm[469], lm[471]) + _d(lm[470], lm[472]) + _d(lm[474], lm[476]) + _d(lm[475], lm[477])) / 4;
      if (iris > 1e-6) _widthMm.add(width / iris * irisDiameterMm);
    }
  }

  static double _median(List<double> v) {
    final s = [...v]..sort();
    return s[s.length ~/ 2];
  }

  /// The fit, once [done].
  FaceFit? result() {
    if (!done || _eye.isEmpty) return null;
    return FaceFit(
      eyeSpacing: _median(_eye),
      noseLength: _median(_nose),
      faceHeight: _median(_height),
      faceWidthMm: _widthMm.isEmpty ? null : _median(_widthMm),
      turnRange: _maxTurn - _minTurn,
      tiltRange: _maxTilt - _minTilt,
    );
  }
}

/// Body capture: stand facing the camera; [frames] good frames.
class BodyFitSession {
  static const frames = 20;
  static const _needed = [
    'leftShoulder', 'rightShoulder', 'leftElbow', 'rightElbow', 'leftWrist', 'rightWrist',
    'leftHip', 'rightHip', 'leftKnee', 'rightKnee', 'leftAnkle', 'rightAnkle',
  ];

  int _count = 0;
  final Map<String, List<double>> _ratios = {};

  double get progress => _count / frames;
  bool get done => _count >= frames;

  FitPrompt feed(Map<String, BodyPoint> pts, {double? brightness}) {
    if (done) return const FitPrompt('Done', ok: true);
    for (final n in _needed) {
      final p = pts[n];
      if (p == null || p.likelihood < 0.8) return const FitPrompt('Step back so your whole body is in view');
    }
    final scale = MirrorAnchors.bodyScale(pts)!;
    final ankles = _mid(pts['leftAnkle']!.at, pts['rightAnkle']!.at);
    final shoulders = _mid(pts['leftShoulder']!.at, pts['rightShoulder']!.at);
    final issue = _qualityIssue(brightness: brightness, size: (ankles.dy - shoulders.dy).abs(), tooSmall: 0.45, tooBig: 0.95);
    if (issue != null) return FitPrompt(issue);
    for (final e in bodySegments.entries) {
      final (a, b) = e.value;
      (_ratios[e.key] ??= []).add(_d(pts[a]!.at, pts[b]!.at) / scale);
    }
    _count++;
    return FitPrompt(done ? 'Done' : 'Hold still, arms a little out', ok: true);
  }

  BodyFit? result() {
    if (!done) return null;
    return BodyFit({
      for (final e in _ratios.entries) e.key: FaceFitSession._median(e.value),
    });
  }
}
