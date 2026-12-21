/// One Circle: the quiet timeline (who finished what, reactions), what
/// you share, a new join code, and Leave.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/circles/circles.dart';
import '../../theme/hux_tokens.dart';
import '../../widgets/hux/hux_kit.dart';
import 'circles_screen.dart' show showCodeSheet;

class CircleScreen extends StatefulWidget {
  final Circle circle;
  final CirclesService service;

  const CircleScreen({super.key, required this.circle, required this.service});

  @override
  State<CircleScreen> createState() => _CircleScreenState();
}

class _CircleScreenState extends State<CircleScreen> {
  List<CircleMember> _members = const [];
  List<CircleEvent>? _events;
  String? _error;

  CirclesBackend get _b => widget.service.backend;
  CircleMember? get _me => _members.where((m) => m.userId == _b.myId).firstOrNull;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final m = await _b.members(widget.circle.id);
      final e = await _b.events(widget.circle.id, limit: 50);
      if (mounted) {
        setState(() {
          _members = m;
          _events = e;
          _error = null;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = "Couldn't load this Circle. Pull down to try again.");
    }
  }

  void _say(String s) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));

  Future<void> _react(CircleEvent e) async {
    final pick = await showModalBottomSheet<String>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [for (final r in circleReactions) ListTile(title: Text(r), onTap: () => Navigator.pop(c, r))],
        ),
      ),
    );
    if (pick == null) return;
    try {
      await _b.post(widget.circle.id, CircleEventKind.reaction, pick, replyTo: e.id);
      await _load();
    } catch (_) {
      _say("Couldn't send. Try again.");
    }
  }

  Future<void> _sharing(bool activity, bool goals) async {
    try {
      await _b.setSharing(widget.circle.id, activity: activity, goals: goals);
      await _load();
    } catch (_) {
      _say("Couldn't save. Try again.");
    }
  }

  Future<void> _invite() async {
    if (_members.length >= 6) {
      _say('A Circle has room for 6 people.');
      return;
    }
    try {
      final code = await _b.newCode(widget.circle.id);
      if (mounted) await showCodeSheet(context, circleName: widget.circle.name, code: code);
    } catch (_) {
      _say("Couldn't make a code. Try again.");
    }
  }

  Future<void> _leave() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Leave ${widget.circle.name}?'),
        content: const Text('Your updates in this Circle are deleted. You can join again with a new code.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Stay')),
          TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('Leave')),
        ],
      ),
    );
    if (sure != true) return;
    try {
      await _b.leave(widget.circle.id);
      if (mounted) Navigator.pop(context);
    } catch (_) {
      _say("Couldn't leave. Try again.");
    }
  }

  static String _time(DateTime t) {
    final l = t.toLocal();
    final h = l.hour % 12 == 0 ? 12 : l.hour % 12;
    final now = DateTime.now();
    final day = DateUtils.isSameDay(l, now)
        ? ''
        : DateUtils.isSameDay(l, now.subtract(const Duration(days: 1)))
            ? 'Yesterday '
            : '${l.day}/${l.month} ';
    return '$day$h:${l.minute.toString().padLeft(2, '0')} ${l.hour < 12 ? 'AM' : 'PM'}';
  }

  @override
  Widget build(BuildContext context) {
    final names = {for (final m in _members) m.userId: m.name};
    final events = _events;
    final me = _me;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.circle.name),
        actions: [IconButton(tooltip: 'Add someone', onPressed: _invite, icon: const Icon(Icons.person_add_alt_rounded))],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(HuxSpacing.lg, HuxSpacing.sm, HuxSpacing.lg, HuxSpacing.xxl),
          children: [
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [for (final m in _members) HuxStatChip(m.userId == _b.myId ? '${m.name} (you)' : m.name)],
            ),
            const SizedBox(height: 16),
            if (_error != null) Text(_error!, style: TextStyle(color: huxMuted)),
            if (events == null && _error == null) const Center(child: CircularProgressIndicator()),
            if (events != null && events.isEmpty)
              Text('Nothing yet. Finish a walk or a workout and it shows up here.', style: TextStyle(color: huxMuted)),
            for (final e in events ?? const <CircleEvent>[])
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(CirclesService.line(e, names, myId: _b.myId)),
                subtitle: Text(_time(e.at)),
                trailing: e.kind == CircleEventKind.reaction || e.userId == _b.myId
                    ? null
                    : IconButton(tooltip: 'React', onPressed: () => _react(e), icon: const Icon(Icons.add_reaction_outlined)),
              ),
            const SizedBox(height: 16),
            if (me != null) ...[
              const HuxTileLabel('What you share here'),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Walks and workouts you finish'),
                value: me.shareActivity,
                onChanged: (v) => _sharing(v, me.shareGoals),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Goal progress'),
                value: me.shareGoals,
                onChanged: (v) => _sharing(me.shareActivity, v),
              ),
              Text('Never shared: health records, medicines, Face check, cycle, sleep, heart or any health number.',
                  style: TextStyle(fontSize: 12, color: huxMuted)),
            ],
            const SizedBox(height: 16),
            TextButton(onPressed: _leave, child: const Text('Leave this Circle')),
          ],
        ),
      ),
    );
  }
}
