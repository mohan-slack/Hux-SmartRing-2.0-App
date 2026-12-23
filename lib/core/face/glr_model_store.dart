/// GNM's small face-point model (GLR edge_xxs, Google, Apache 2.0) for
/// Recovery check-ins. 33 MB, so it is downloaded once on first use
/// instead of bundled, from HUX's own storage (public "models" bucket).
///
/// Safety:
/// - The file is checked against a fixed SHA-256 and size before it is
///   ever loaded; anything else is deleted and never used.
/// - Written to a ".part" file and renamed only after the check, so a
///   half-finished download can't be mistaken for a good one.
/// - Kept in the app's cache folder (not backed up; the OS may clear it,
///   then it downloads again). Only the model is fetched: no user data
///   is sent, the request carries no health information.
/// Until the model is ready, check-ins keep using MediaPipe.
library;

import 'dart:async';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:http/http.dart' as http;

import '../auth/supabase_config.dart';

enum GlrModelState { missing, downloading, ready, failed }

class GlrModelStore {
  /// GNM commit 2852a99, glr_head_small_v4_0 (tool/face/README.md).
  static const sha256Hex = '3bc19356b095dd4973e9781c771eb0838787f7dc5c3e1544b56c7670d01cb174';
  static const sizeBytes = 33359088;
  static const fileName = 'glr_head_small_v4_0.tflite';
  static const objectPath = 'models/glr_head_small_v4_0/model.tflite';

  /// Where the model is kept on the phone.
  final Directory dir;
  final http.Client _client;
  final Uri url;

  /// Expected hash and size: the real model's unless a test overrides them.
  final String expectedSha256;
  final int expectedSize;

  GlrModelStore({
    required this.dir,
    http.Client? client,
    Uri? url,
    this.expectedSha256 = sha256Hex,
    this.expectedSize = sizeBytes,
  })  : _client = client ?? http.Client(),
        url = url ?? Uri.parse('${SupabaseConfig.url}/storage/v1/object/public/$objectPath');

  File get file => File('${dir.path}/$fileName');
  File get _part => File('${dir.path}/$fileName.part');

  GlrModelState _state = GlrModelState.missing;
  GlrModelState get state => _state;

  Future<void>? _running;

  /// Whether a checked model is already on the phone (cheap: size only;
  /// the hash was checked when it was saved).
  Future<bool> isReady() async {
    if (await file.exists() && await file.length() == expectedSize) {
      _state = GlrModelState.ready;
      return true;
    }
    return false;
  }

  /// Downloads and checks the model if needed. [onProgress] gets 0..1.
  /// Returns true when a checked model is ready. Never throws.
  Future<bool> ensure({void Function(double)? onProgress}) async {
    if (await isReady()) return true;
    final running = _running ??= _download(onProgress).whenComplete(() => _running = null);
    await running;
    return _state == GlrModelState.ready;
  }

  Future<void> _download(void Function(double)? onProgress) async {
    _state = GlrModelState.downloading;
    IOSink? out;
    try {
      await dir.create(recursive: true);
      final res = await _client.send(http.Request('GET', url)).timeout(const Duration(seconds: 30));
      if (res.statusCode != 200) throw HttpException('status ${res.statusCode}');
      out = _part.openWrite();
      final hasher = Sha256().newHashSink();
      var got = 0;
      await for (final chunk in res.stream.timeout(const Duration(seconds: 30))) {
        got += chunk.length;
        if (got > expectedSize) throw const FormatException('model larger than expected');
        hasher.add(chunk);
        out.add(chunk);
        onProgress?.call(got / expectedSize);
      }
      await out.flush();
      await out.close();
      out = null;
      hasher.close();
      final digest = (await hasher.hash()).bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
      if (got != expectedSize || digest != expectedSha256) throw const FormatException('model check failed');
      await _part.rename(file.path);
      _state = GlrModelState.ready;
    } catch (_) {
      _state = GlrModelState.failed;
      try {
        await out?.close();
      } catch (_) {}
      try {
        if (await _part.exists()) await _part.delete();
      } catch (_) {}
    }
  }

  /// Removes the model (Settings, or a failed load).
  Future<void> remove() async {
    for (final f in [file, _part]) {
      try {
        if (await f.exists()) await f.delete();
      } catch (_) {}
    }
    _state = GlrModelState.missing;
  }
}
