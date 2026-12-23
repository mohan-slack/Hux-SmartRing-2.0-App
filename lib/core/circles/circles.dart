/// Circles: 2–6 people who keep each other going. Pairing by a 6-digit
/// code; only activity ("finished Full body A"), goals and reactions are
/// shared — never health records, medicines, Face check, cycle or any
/// health number. Server: supabase/migrations/20261210000000_circles.sql.
library;

import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

class Circle {
  final String id;
  final String name;
  const Circle(this.id, this.name);
}

class CircleMember {
  final String userId;
  final String name;
  final bool shareActivity;
  final bool shareGoals;
  const CircleMember(this.userId, this.name, {this.shareActivity = true, this.shareGoals = true});
}

enum CircleEventKind { activity, goal, reaction }

class CircleEvent {
  final int id;
  final String userId;
  final CircleEventKind kind;
  final String label;
  final int? replyTo;
  final DateTime at;

  const CircleEvent({required this.id, required this.userId, required this.kind, required this.label, this.replyTo, required this.at});

  static CircleEvent? fromRow(Map<String, Object?> r) {
    final kind = CircleEventKind.values.where((k) => k.name == r['kind']).firstOrNull;
    final at = DateTime.tryParse('${r['created_at']}');
    if (kind == null || at == null || r['id'] is! num) return null;
    return CircleEvent(
      id: (r['id'] as num).toInt(),
      userId: '${r['user_id']}',
      kind: kind,
      label: '${r['label']}',
      replyTo: (r['reply_to'] as num?)?.toInt(),
      at: at,
    );
  }
}

/// What a code would join.
class CirclePreview {
  final String circleId;
  final String name;
  final List<String> members;
  const CirclePreview(this.circleId, this.name, this.members);
}

/// The server calls, behind an interface so the logic is testable.
abstract class CirclesBackend {
  String? get myId;
  Future<List<Circle>> myCircles();
  Future<({String circleId, String code})> create(String name, String myName);
  Future<String> newCode(String circleId);
  Future<CirclePreview?> peek(String code);
  Future<String?> join(String code, String myName);
  Future<void> leave(String circleId);
  Future<List<CircleMember>> members(String circleId);
  Future<List<CircleEvent>> events(String circleId, {int limit});
  Future<void> post(String circleId, CircleEventKind kind, String label, {int? replyTo});
  Future<void> setSharing(String circleId, {required bool activity, required bool goals});
}

class SupabaseCirclesBackend implements CirclesBackend {
  final SupabaseClient _c;
  SupabaseCirclesBackend(this._c);

  @override
  String? get myId => _c.auth.currentUser?.id;

  @override
  Future<List<Circle>> myCircles() async {
    final me = myId;
    if (me == null) return const [];
    final rows = await _c.from('circle_members').select('circle_id, circles(name)').eq('user_id', me);
    return [
      for (final r in rows)
        Circle('${r['circle_id']}', '${(r['circles'] as Map?)?['name'] ?? 'Circle'}'),
    ];
  }

  @override
  Future<({String circleId, String code})> create(String name, String myName) async {
    final r = await _c.rpc('circle_create', params: {'circle_name': name, 'my_name': myName}) as Map;
    return (circleId: '${r['circle_id']}', code: '${r['code']}');
  }

  @override
  Future<String> newCode(String circleId) async => '${await _c.rpc('circle_new_code', params: {'c': circleId})}';

  @override
  Future<CirclePreview?> peek(String code) async {
    final r = await _c.rpc('circle_peek', params: {'join_code': code});
    if (r is! Map) return null;
    return CirclePreview('${r['circle_id']}', '${r['name']}', [for (final m in (r['members'] as List?) ?? const []) '$m']);
  }

  @override
  Future<String?> join(String code, String myName) async {
    final r = await _c.rpc('circle_join', params: {'join_code': code, 'my_name': myName});
    return r == null ? null : '$r';
  }

  @override
  Future<void> leave(String circleId) => _c.rpc('circle_leave', params: {'c': circleId});

  @override
  Future<List<CircleMember>> members(String circleId) async {
    final rows = await _c.from('circle_members').select().eq('circle_id', circleId).order('joined_at');
    return [
      for (final r in rows)
        CircleMember('${r['user_id']}', '${r['display_name']}',
            shareActivity: r['share_activity'] == true, shareGoals: r['share_goals'] == true),
    ];
  }

  @override
  Future<List<CircleEvent>> events(String circleId, {int limit = 50}) async {
    final rows =
        await _c.from('circle_events').select().eq('circle_id', circleId).order('created_at', ascending: false).limit(limit);
    return [for (final r in rows) ?CircleEvent.fromRow(r)];
  }

  @override
  Future<void> post(String circleId, CircleEventKind kind, String label, {int? replyTo}) => _c.from('circle_events').insert({
        'circle_id': circleId,
        'user_id': myId,
        'kind': kind.name,
        'label': label,
        'reply_to': ?replyTo,
      });

  @override
  Future<void> setSharing(String circleId, {required bool activity, required bool goals}) => _c
      .from('circle_members')
      .update({'share_activity': activity, 'share_goals': goals})
      .eq('circle_id', circleId)
      .eq('user_id', myId ?? '');
}

/// Reactions people can send (plain words, no free text: nothing to moderate).
const circleReactions = ['👏 Clap', '💪 Well done', '🚶 Nudge'];

class CirclesService {
  final CirclesBackend backend;
  const CirclesService(this.backend);

  static final _code = RegExp(r'^\d{6}$');
  static bool validCode(String s) => _code.hasMatch(s.trim());

  /// Display names: 1–30 characters, trimmed.
  static String? checkName(String s) {
    final t = s.trim();
    if (t.isEmpty) return 'Enter a name';
    if (t.length > 30) return 'Up to 30 characters';
    return null;
  }

  /// Tells every Circle that shares activity (best-effort, never throws).
  /// [label] is plain words like "Full body A" or "Japanese Interval Walk".
  Future<int> shareActivity(String label) async {
    final me = backend.myId;
    if (me == null) return 0;
    var sent = 0;
    try {
      for (final c in await backend.myCircles()) {
        final mine = (await backend.members(c.id)).where((m) => m.userId == me).firstOrNull;
        if (mine == null || !mine.shareActivity) continue;
        await backend.post(c.id, CircleEventKind.activity, _clip(label));
        sent++;
      }
    } catch (_) {
      // Sharing is a bonus; the workout is already saved on the phone.
    }
    return sent;
  }

  static String _clip(String s) => s.length <= 80 ? s : '${s.substring(0, 79)}…';

  /// "Amma finished Full body A · 8:40 PM" style line for the timeline.
  static String line(CircleEvent e, Map<String, String> names, {String? myId}) {
    final who = e.userId == myId ? 'You' : (names[e.userId] ?? 'Someone');
    return switch (e.kind) {
      CircleEventKind.activity => '$who finished ${e.label}',
      CircleEventKind.goal => '$who: ${e.label}',
      CircleEventKind.reaction => '$who sent ${e.label}',
    };
  }
}
