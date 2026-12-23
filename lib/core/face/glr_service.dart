/// One place the app gets GNM's face-point model: the download store, the
/// bundled roles, and the engine (opened once, only when the checked
/// model is already on the phone). Never downloads by itself: the user
/// starts the 33 MB download from Recovery.
library;

import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'glr_engine.dart';
import 'gnm_fitter.dart';
import 'glr_landmarks.dart';
import 'glr_model_store.dart';

class GlrService {
  GlrService._();
  static final instance = GlrService._();

  GlrModelStore? _store;
  GlrRoles? _roles;
  GlrEngine? _engine;
  bool _engineFailed = false;
  GnmFitter? _fitter;

  /// The 3D head fitter (bundled model, ~0.9 MB); null if it won't load.
  Future<GnmFitter?> fitter() async {
    try {
      return _fitter ??= GnmFitter(await GnmFitModel.load());
    } catch (_) {
      return null;
    }
  }

  Future<GlrModelStore> store() async =>
      _store ??= GlrModelStore(dir: Directory('${(await getApplicationCacheDirectory()).path}/models'));

  Future<GlrRoles> roles() async => _roles ??= await GlrRoles.load();

  /// Whether the checked model is on the phone.
  Future<bool> ready() async {
    try {
      return await (await store()).isReady();
    } catch (_) {
      return false;
    }
  }

  /// Downloads (once) and checks the model. True when ready.
  Future<bool> download({void Function(double)? onProgress}) async {
    try {
      return await (await store()).ensure(onProgress: onProgress);
    } catch (_) {
      return false;
    }
  }

  /// The engine, or null (model missing, or it can't run on this phone:
  /// then the model file is removed so a fresh copy can be fetched later).
  Future<GlrEngine?> engine() async {
    if (_engine != null) return _engine;
    if (_engineFailed || !await ready()) return null;
    final s = await store();
    _engine = await GlrEngine.open(s.file, await roles());
    if (_engine == null) {
      _engineFailed = true;
      await s.remove();
    }
    return _engine;
  }
}
