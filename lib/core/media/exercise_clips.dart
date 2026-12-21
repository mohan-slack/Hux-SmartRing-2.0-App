import 'dart:convert';

import 'package:flutter/services.dart';

import '../storage/health_store.dart';

/// Which 3D trainer the user sees in exercise clips.
enum Trainer { man, woman }

/// One playable clip for one exercise and trainer.
class ClipRef {
  final String video;
  final String poster;

  /// True when this trainer has no clip of its own and the other trainer's
  /// clip is shown instead.
  final bool fallback;

  /// True when the clip shows a similar movement, not the exact exercise.
  final bool similar;

  const ClipRef({required this.video, required this.poster, this.fallback = false, this.similar = false});
}

/// The bundled clip list (assets/clips/clips.json), keyed by exercise,
/// stretch or cardio id. Clips are local assets: nothing is downloaded and
/// nothing about what the user watches leaves the phone.
class ClipCatalog {
  static const assetDir = 'assets/clips';
  static const assetJson = '$assetDir/clips.json';

  final Map<String, Map<Trainer, ClipRef>> _byId;

  const ClipCatalog._(this._byId);

  static const empty = ClipCatalog._({});

  factory ClipCatalog.fromJson(Map<String, dynamic> json) {
    final byId = <String, Map<Trainer, ClipRef>>{};
    for (final raw in (json['clips'] as List? ?? const [])) {
      final c = raw as Map<String, dynamic>;
      final id = c['id'] as String?;
      if (id == null) continue;
      final similar = c['match'] == 'close';
      final sides = <Trainer, ClipRef>{};
      for (final t in Trainer.values) {
        final s = c[t.name] as Map<String, dynamic>?;
        if (s == null || s['video'] == null || s['poster'] == null) continue;
        sides[t] = ClipRef(
          video: '$assetDir/${s['video']}',
          poster: '$assetDir/${s['poster']}',
          fallback: s['fallback'] == true,
          similar: similar,
        );
      }
      if (sides.isNotEmpty) byId[id] = sides;
    }
    return ClipCatalog._(byId);
  }

  /// Loads the bundled list; an empty catalog if it is missing or broken,
  /// so screens simply show no clip.
  static Future<ClipCatalog> load([AssetBundle? bundle]) async {
    try {
      final text = await (bundle ?? rootBundle).loadString(assetJson);
      return ClipCatalog.fromJson(jsonDecode(text) as Map<String, dynamic>);
    } catch (_) {
      return empty;
    }
  }

  bool has(String id) => _byId.containsKey(id);

  int get length => _byId.length;

  /// The clip for [id] with the chosen [trainer]; the other trainer's clip
  /// when this one has none; null when the exercise has no clip.
  ClipRef? clipFor(String id, Trainer trainer) {
    final sides = _byId[id];
    if (sides == null) return null;
    return sides[trainer] ?? sides[trainer == Trainer.man ? Trainer.woman : Trainer.man];
  }
}

/// Settings → Workouts → "Trainer shown". Null until the user picks.
class TrainerPrefs {
  static const key = 'trainer_shown';

  const TrainerPrefs._();

  static Future<Trainer?> get(HealthStore store) async {
    try {
      final v = await store.readSetting(key);
      for (final t in Trainer.values) {
        if (t.name == v) return t;
      }
    } catch (_) {}
    return null;
  }

  /// The trainer to show when the user has not picked yet.
  static Future<Trainer> orDefault(HealthStore store) async => await get(store) ?? Trainer.man;

  static Future<void> set(HealthStore store, Trainer t) => store.writeSetting(key, t.name);
}

/// The catalog plus the user's trainer: what screens need to show a clip.
class ClipChoice {
  final ClipCatalog catalog;
  final Trainer trainer;

  const ClipChoice(this.catalog, this.trainer);

  ClipRef? of(String id) => catalog.clipFor(id, trainer);

  static Future<ClipChoice> load(HealthStore store, {ClipCatalog? catalog}) async =>
      ClipChoice(catalog ?? await ClipCatalog.load(), await TrainerPrefs.orDefault(store));
}
