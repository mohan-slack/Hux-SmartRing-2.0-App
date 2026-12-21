/// Circles: codes, names, sharing only what each person chose.
import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/circles/circles.dart';

class _Fake implements CirclesBackend {
  @override
  String? myId = 'me';
  final circles = <Circle>[const Circle('c1', 'Family'), const Circle('c2', 'Gym')];
  final share = <String, bool>{'c1': true, 'c2': false};
  final posts = <(String, CircleEventKind, String)>[];
  bool fail = false;

  @override
  Future<List<Circle>> myCircles() async {
    if (fail) throw Exception('offline');
    return circles;
  }

  @override
  Future<List<CircleMember>> members(String circleId) async =>
      [CircleMember('me', 'Mohan', shareActivity: share[circleId]!), const CircleMember('amma', 'Amma')];

  @override
  Future<void> post(String circleId, CircleEventKind kind, String label, {int? replyTo}) async =>
      posts.add((circleId, kind, label));

  @override
  Future<({String circleId, String code})> create(String name, String myName) async => (circleId: 'c3', code: '123456');
  @override
  Future<String> newCode(String circleId) async => '654321';
  @override
  Future<CirclePreview?> peek(String code) async => null;
  @override
  Future<String?> join(String code, String myName) async => null;
  @override
  Future<void> leave(String circleId) async {}
  @override
  Future<List<CircleEvent>> events(String circleId, {int limit = 50}) async => const [];
  @override
  Future<void> setSharing(String circleId, {required bool activity, required bool goals}) async {}
}

void main() {
  test('codes are exactly 6 digits; names 1–30 characters', () {
    expect(CirclesService.validCode('012345'), isTrue);
    expect(CirclesService.validCode('12345'), isFalse);
    expect(CirclesService.validCode('12a456'), isFalse);
    expect(CirclesService.checkName('  '), isNotNull);
    expect(CirclesService.checkName('A' * 31), isNotNull);
    expect(CirclesService.checkName(' Amma '), isNull);
  });

  test('a finished workout goes only to Circles where you share activity', () async {
    final b = _Fake();
    expect(await CirclesService(b).shareActivity('Full body A'), 1);
    expect(b.posts, [('c1', CircleEventKind.activity, 'Full body A')]);
  });

  test('signed out or offline: nothing sent, nothing thrown', () async {
    final out = _Fake()..myId = null;
    expect(await CirclesService(out).shareActivity('Walk'), 0);
    final off = _Fake()..fail = true;
    expect(await CirclesService(off).shareActivity('Walk'), 0);
  });

  test('long labels are clipped to the server limit', () async {
    final b = _Fake();
    await CirclesService(b).shareActivity('x' * 120);
    expect(b.posts.single.$3.length, 80);
  });

  test('timeline lines', () {
    final names = {'amma': 'Amma'};
    CircleEvent ev(CircleEventKind k, String who, String label) =>
        CircleEvent(id: 1, userId: who, kind: k, label: label, at: DateTime.utc(2026, 12, 10));
    expect(CirclesService.line(ev(CircleEventKind.activity, 'amma', 'After-meal walk'), names, myId: 'me'),
        'Amma finished After-meal walk');
    expect(CirclesService.line(ev(CircleEventKind.reaction, 'me', '👏 Clap'), names, myId: 'me'), 'You sent 👏 Clap');
    expect(CirclesService.line(ev(CircleEventKind.goal, 'x', 'Walk 4× this week: 3/4'), names), 'Someone: Walk 4× this week: 3/4');
  });

  test('rows from the server: bad rows are skipped', () {
    expect(CircleEvent.fromRow({'id': 3, 'user_id': 'u', 'kind': 'activity', 'label': 'Push', 'created_at': '2026-12-10T08:00:00Z'})!.label,
        'Push');
    expect(CircleEvent.fromRow({'id': 3, 'kind': 'hack', 'created_at': '2026-12-10T08:00:00Z'}), isNull);
  });
}
