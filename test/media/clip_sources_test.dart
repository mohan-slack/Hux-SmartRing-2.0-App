import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/gym/exercises.dart';

void main() {
  final data = jsonDecode(File('tool/media/clip_sources.json').readAsStringSync()) as Map<String, dynamic>;
  final clips = (data['clips'] as List).cast<Map<String, dynamic>>();

  test('ids are unique', () {
    final ids = clips.map((c) => c['id']).toList();
    expect(ids.toSet().length, ids.length);
  });

  test('every gym exercise has an entry', () {
    final ids = clips.map((c) => c['id']).toSet();
    final missing = [for (final e in exerciseLibrary) if (!ids.contains(e.id)) e.id];
    expect(missing, isEmpty);
  });

  test('kinds and match values are known', () {
    for (final c in clips) {
      expect(['exercise', 'stretch', 'cardio'], contains(c['kind']), reason: '${c['id']}');
      expect(['exact', 'close', 'none'], contains(c['match']), reason: '${c['id']}');
    }
  });

  test('entries with a match have at least one clip, none have no clip', () {
    for (final c in clips) {
      final has = c['man'] != null || c['woman'] != null;
      expect(has, c['match'] != 'none', reason: '${c['id']}');
    }
  });

  test('no path points into the watermarked reel folders', () {
    final numbered = RegExp(r'^\d+');
    for (final c in clips) {
      for (final p in [c['man'], c['woman']].whereType<String>()) {
        expect(numbered.hasMatch(p.split('/').first), isFalse, reason: p);
        expect(p.endsWith('.mp4'), isTrue, reason: p);
      }
    }
  });
}
