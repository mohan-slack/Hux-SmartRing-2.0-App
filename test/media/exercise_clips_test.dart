import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/media/exercise_clips.dart';
import 'package:hux_app/core/storage/health_store.dart';

class _Settings implements HealthStore {
  final m = <String, String>{};
  @override
  Future<String?> readSetting(String key) async => m[key];
  @override
  Future<void> writeSetting(String key, String value) async => m[key] = value;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  final catalog = ClipCatalog.fromJson({
    'version': 1,
    'clips': [
      {
        'id': 'push_up',
        'match': 'exact',
        'man': {'video': 'push_up_m.mp4', 'poster': 'push_up_m.jpg', 'fallback': false},
        'woman': {'video': 'push_up_w.mp4', 'poster': 'push_up_w.jpg', 'fallback': false},
      },
      {
        'id': 'plank',
        'match': 'close',
        'woman': {'video': 'plank_w.mp4', 'poster': 'plank_w.jpg', 'fallback': false},
      },
      {'id': 'hip_thrust', 'match': 'none'},
    ],
  });

  test('picks the chosen trainer', () {
    expect(catalog.clipFor('push_up', Trainer.man)!.video, 'assets/clips/push_up_m.mp4');
    expect(catalog.clipFor('push_up', Trainer.woman)!.poster, 'assets/clips/push_up_w.jpg');
  });

  test('falls back to the other trainer and marks similar clips', () {
    final c = catalog.clipFor('plank', Trainer.man)!;
    expect(c.video, 'assets/clips/plank_w.mp4');
    expect(c.similar, isTrue);
    expect(catalog.clipFor('push_up', Trainer.man)!.similar, isFalse);
  });

  test('no clip means null, not a crash', () {
    expect(catalog.has('hip_thrust'), isFalse);
    expect(catalog.clipFor('hip_thrust', Trainer.woman), isNull);
    expect(catalog.clipFor('unknown', Trainer.man), isNull);
    expect(ClipCatalog.fromJson(const {}).length, 0);
  });

  test('trainer choice is remembered, man by default', () async {
    final s = _Settings();
    expect(await TrainerPrefs.get(s), isNull);
    expect(await TrainerPrefs.orDefault(s), Trainer.man);
    await TrainerPrefs.set(s, Trainer.woman);
    expect(await TrainerPrefs.get(s), Trainer.woman);
    s.m[TrainerPrefs.key] = 'garbage';
    expect(await TrainerPrefs.get(s), isNull);
  });
}
