/// Live camera + on-phone tracking, shared by Vault camera screens.
/// Frames stay in memory; nothing is recorded, saved or sent.
library;

import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui';

import 'package:camera/camera.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';
import 'package:mediapipe_face_mesh/mediapipe_face_mesh.dart';

import '../../core/face/glr_engine.dart';
import '../../core/face/glr_frames.dart';
import '../../core/face/gnm_fitter.dart';
import '../../core/vault/mirror_anchors.dart';

/// One processed frame. Points are 0..1 in the on-screen picture
/// (already mirrored for the front camera).
class TrackedFrame {
  final List<Offset> face;
  final Map<String, BodyPoint> body;
  final double? brightness;

  /// GNM's 729 face points (when [LiveTracker.glr] is set), same 0..1
  /// on-screen space as [face].
  final List<Offset> gnmFace;

  /// The same points in upright frame pixels (mirrored like [gnmFace]):
  /// measure angles and distances on these, not on 0..1 values, which
  /// stretch differently across and down a non-square frame.
  final List<Offset> gnmFacePx;

  /// GNM points' mean uncertainty as a share of face width (lower = surer).
  final double? gnmSigma;

  /// How long GNM took on this frame (crop + model), ms.
  final int? gnmMs;

  /// 3D head pose from the fitter (degrees; null until the head shape has
  /// been fitted once this session).
  final double? gnmYaw, gnmPitch;

  /// Lower-face activity from the fitter (below [GnmFitter.relaxedBelow] = relaxed).
  final double? gnmActivity;

  /// Fitter time on this frame, ms.
  final int? gnmFitMs;

  const TrackedFrame({
    this.face = const [],
    this.body = const {},
    this.brightness,
    this.gnmFace = const [],
    this.gnmFacePx = const [],
    this.gnmSigma,
    this.gnmMs,
    this.gnmYaw,
    this.gnmPitch,
    this.gnmActivity,
    this.gnmFitMs,
  });
}

class LiveTracker {
  /// Face mesh (true) or body tracking (false). Can change while running.
  bool face;
  bool front;

  /// The face engine can't run on this phone (e.g. a 32-bit phone).
  bool faceFailed = false;

  /// GNM's face-point engine: when set (and [face]), frames go to GNM
  /// instead of MediaPipe. Set by Recovery for nose line / face balance.
  GlrEngine? glr;

  /// Last frame's face box in upright frame pixels (tracking hint).
  Rect? _glrBox;

  /// 3D head fitter (with [glr]); the head shape is fitted once per
  /// session in the background, then each frame solves pose and
  /// expression only. Identity values stay in memory, never saved.
  GnmFitter? fitter;
  Float64List? _identity;
  bool _identityRunning = false;

  LiveTracker({required this.face, this.front = true});

  CameraController? controller;
  List<CameraDescription> _cameras = const [];
  FaceMeshInferencePipeline? _mesh;
  PoseDetector? _pose;
  bool _busy = false;
  int _frame = 0;

  bool get canSwitch => _cameras.length > 1;

  /// Starts the camera; returns an error message for the user, or null.
  Future<String?> start(void Function(TrackedFrame) onFrame) async {
    if (_cameras.isEmpty) {
      try {
        _cameras = await availableCameras();
      } catch (_) {
        _cameras = const [];
      }
    }
    if (_cameras.isEmpty) return 'No camera found on this phone.';
    final wanted = front ? CameraLensDirection.front : CameraLensDirection.back;
    final desc = _cameras.firstWhere((c) => c.lensDirection == wanted, orElse: () => _cameras.first);
    final c = CameraController(
      desc,
      ResolutionPreset.medium,
      enableAudio: false,
      imageFormatGroup: Platform.isAndroid ? ImageFormatGroup.nv21 : ImageFormatGroup.bgra8888,
    );
    try {
      await c.initialize();
    } on CameraException catch (e) {
      await c.dispose();
      return e.code == 'CameraAccessDenied' || e.code == 'CameraAccessDeniedWithoutPrompt'
          ? 'HUX needs camera access for this. You can allow it in Settings.'
          : "The camera couldn't start.";
    }
    if (face && !await _ensureMesh()) {
      await c.dispose();
      return "Face tracking isn't available on this phone.";
    }
    controller = c;
    await c.startImageStream((img) => _onFrame(img, desc, onFrame));
    return null;
  }

  Future<bool> _ensureMesh() async {
    if (_mesh != null) return true;
    if (faceFailed) return false;
    try {
      _mesh = FaceMeshInferencePipeline(
        detector: await FaceDetectorProcessor.create(),
        mesh: await FaceMeshProcessor.create(),
      );
      return true;
    } catch (_) {
      faceFailed = true;
      return false;
    }
  }

  PoseDetector _ensurePose() =>
      _pose ??= PoseDetector(options: PoseDetectorOptions(mode: PoseDetectionMode.stream, model: PoseDetectionModel.base));

  Future<void> stop() async {
    final c = controller;
    controller = null;
    if (c == null) return;
    try {
      if (c.value.isStreamingImages) await c.stopImageStream();
    } catch (_) {}
    await c.dispose();
  }

  Future<void> dispose() async {
    _identity = null;
    await stop();
    _mesh?.close();
    _mesh = null;
    await _pose?.close();
    _pose = null;
  }

  Future<void> _onFrame(CameraImage img, CameraDescription desc, void Function(TrackedFrame) onFrame) async {
    _frame++;
    if (_busy || _frame.isOdd) return;
    _busy = true;
    try {
      final rotation = desc.sensorOrientation;
      final mirror = desc.lensDirection == CameraLensDirection.front;
      final light = brightness(img);
      if (face && glr != null) {
        onFrame(await _gnmFrame(img, rotation, mirror, light));
      } else if (face) {
        final ok = await _ensureMesh();
        onFrame(TrackedFrame(face: ok ? _faceFrame(img, rotation, mirror) : const [], brightness: light));
      } else {
        onFrame(TrackedFrame(body: await _bodyFrame(img, rotation, mirror), brightness: light));
      }
    } catch (_) {
      // A dropped frame is fine.
    } finally {
      _busy = false;
    }
  }

  static Offset _flip(Offset p, bool mirror) => mirror ? Offset(1 - p.dx, p.dy) : p;

  // Background work lives in static helpers so the isolate closures capture
  // only their arguments (never this tracker or the camera).
  static Future<GlrImage> _convert(
          Uint8List bytes, int w, int h, int stride, GlrPixelFormat format, int rotation) =>
      Isolate.run(() => glrImageFromFrame(
            bytes: bytes,
            width: w,
            height: h,
            bytesPerRow: stride,
            format: format,
            rotation: rotation,
          ));

  static Future<List<double>?> _fitIdentity(GnmFitter f, List<({double x, double y})> pts) =>
      Isolate.run(() => f.fit(pts)?.identity.toList());

  Future<TrackedFrame> _gnmFrame(CameraImage img, int rotation, bool mirror, double? light) async {
    final engine = glr;
    if (engine == null || img.planes.isEmpty) return TrackedFrame(brightness: light);
    final watch = Stopwatch()..start();
    final plane = img.planes.first;
    final format = Platform.isAndroid ? GlrPixelFormat.nv21 : GlrPixelFormat.bgra;
    final frame = await _convert(plane.bytes, img.width, img.height, plane.bytesPerRow, format, rotation);
    final points = await engine.locate(frame, hint: _glrBox);
    watch.stop();
    if (points == null) {
      _glrBox = null;
      return TrackedFrame(brightness: light, gnmMs: watch.elapsedMilliseconds);
    }
    final faceCount = engine.roles.facePoints;
    _glrBox = points.box(faceCount);
    final fw = frame.width.toDouble(), fh = frame.height.toDouble();

    // 3D fit: head shape once (background), then pose + expression per frame.
    double? yaw, pitch, activity;
    int? fitMs;
    final f = fitter;
    if (f != null) {
      final pts = GnmFitter.normalise(
          [for (final p in points.points.take(f.model.points)) (x: p.dx, y: p.dy)], f.model.points);
      final id = _identity;
      if (id == null && !_identityRunning && pts.isNotEmpty) {
        _identityRunning = true;
        _fitIdentity(f, pts).then((v) {
          if (v != null) _identity = Float64List.fromList(v);
        }).whenComplete(() => _identityRunning = false);
      } else if (id != null && pts.isNotEmpty) {
        final fitWatch = Stopwatch()..start();
        final fit = f.fit(pts, identity: id, iterations: 6);
        fitMs = fitWatch.elapsedMilliseconds;
        if (fit != null) {
          // Mirrored front camera: turning left reads as right; sign only.
          yaw = mirror ? -fit.yawDeg : fit.yawDeg;
          pitch = fit.pitchDeg;
          activity = fit.lowerFaceActivity;
        }
      }
    }
    return TrackedFrame(
      brightness: light,
      gnmFace: [for (final p in points.points) _flip(Offset(p.dx / fw, p.dy / fh), mirror)],
      gnmFacePx: [for (final p in points.points) mirror ? Offset(fw - p.dx, p.dy) : p],
      gnmSigma: points.relativeSigma(faceCount),
      gnmMs: watch.elapsedMilliseconds,
      gnmYaw: yaw,
      gnmPitch: pitch,
      gnmActivity: activity,
      gnmFitMs: fitMs,
    );
  }

  List<Offset> _faceFrame(CameraImage img, int rotation, bool mirror) {
    final pipeline = _mesh;
    if (pipeline == null) return const [];
    final plane = img.planes.first;
    final FaceMeshFrame? frame = Platform.isAndroid
        ? FaceMeshNv21Image.tryFromSinglePlane(bytes: plane.bytes, width: img.width, height: img.height, bytesPerRow: plane.bytesPerRow)
        : FaceMeshImage(
            pixels: plane.bytes,
            width: img.width,
            height: img.height,
            pixelFormat: FaceMeshPixelFormat.bgra,
            bytesPerRow: plane.bytesPerRow,
          );
    if (frame == null) return const [];
    final FaceMeshResult? mesh = pipeline.process(frame, rotationDegrees: rotation).meshResult;
    if (mesh == null) return const [];
    return [for (final l in mesh.landmarks) _flip(Offset(l.x, l.y), mirror)];
  }

  Future<Map<String, BodyPoint>> _bodyFrame(CameraImage img, int rotation, bool mirror) async {
    final detector = _ensurePose();
    if (img.planes.length != 1) return const {};
    final plane = img.planes.first;
    final format = InputImageFormatValue.fromRawValue(img.format.raw as int);
    if (format == null) return const {};
    final poses = await detector.processImage(InputImage.fromBytes(
      bytes: plane.bytes,
      metadata: InputImageMetadata(
        size: Size(img.width.toDouble(), img.height.toDouble()),
        rotation: InputImageRotationValue.fromRawValue(rotation) ?? InputImageRotation.rotation0deg,
        format: format,
        bytesPerRow: plane.bytesPerRow,
      ),
    ));
    if (poses.isEmpty) return const {};
    final upright = rotation == 90 || rotation == 270;
    final w = (upright ? img.height : img.width).toDouble();
    final h = (upright ? img.width : img.height).toDouble();
    return {
      for (final e in poses.first.landmarks.entries)
        e.key.name: BodyPoint(_flip(Offset(e.value.x / w, e.value.y / h), mirror), e.value.likelihood),
    };
  }

  /// Mean brightness 0..255 from a sample of pixels, or null.
  static double? brightness(CameraImage img) {
    try {
      final bytes = img.planes.first.bytes;
      if (Platform.isAndroid) {
        final n = img.width * img.height;
        var sum = 0, count = 0;
        for (var i = 0; i < n && i < bytes.length; i += 97) {
          sum += bytes[i];
          count++;
        }
        return count == 0 ? null : sum / count;
      }
      var sum = 0.0, count = 0;
      for (var i = 0; i + 2 < bytes.length; i += 4 * 97) {
        sum += 0.114 * bytes[i] + 0.587 * bytes[i + 1] + 0.299 * bytes[i + 2];
        count++;
      }
      return count == 0 ? null : sum / count;
    } catch (_) {
      return null;
    }
  }
}
