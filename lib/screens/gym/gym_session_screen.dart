/// A guided gym session: each exercise with today's target and why,
/// sets pre-filled from last time, a rest timer after each set, personal
/// bests spotted live, and a swap when the machine is taken.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/reps/rep_counter.dart';
import '../../core/gym/exercises.dart';
import '../../core/gym/gym_log.dart';
import '../../core/gym/progression.dart';
import '../../core/gym/splits.dart';
import '../../core/gym/warm_up.dart';
import '../../core/media/exercise_clips.dart';
import '../../theme/hux_tokens.dart';
import '../../widgets/exercise_clip.dart';
import '../../widgets/hux/hux_kit.dart';
import 'exercise_detail_screen.dart';
import 'guided_moves_screen.dart';

class _SetEntry {
  double? weight;
  int reps;
  bool done = false;
  bool best = false;

  _SetEntry(this.weight, this.reps);
}

class _SlotState {
  final Slot planned;
  String exerciseId;
  late Target target;
  late List<_SetEntry> sets;

  _SlotState(this.planned) : exerciseId = planned.exerciseId;

  Slot get slot => Slot(exerciseId, planned.sets, planned.repsLow, planned.repsHigh);
  Exercise get exercise => exerciseById(exerciseId);
}

class GymSessionScreen extends StatefulWidget {
  final GymSplit split;
  final GymDay day;
  final GymLog log;
  /// Clock for tests; null = the real time.
  final DateTime Function()? now;

  /// Light day (low Charge, back after a break): never adds weight.
  final bool light;

  /// Counts a set with the camera (squats, lunges, push-ups, plank); null hides it.
  final Future<RepResult?> Function(RepExercise e)? countWithCamera;

  /// 3D exercise clips with the user's trainer; null shows none.
  final ClipChoice? clips;

  const GymSessionScreen({
    super.key,
    required this.split,
    required this.day,
    required this.log,
    this.now,
    this.light = false,
    this.countWithCamera,
    this.clips,
  });

  @override
  State<GymSessionScreen> createState() => _GymSessionScreenState();
}

class _GymSessionScreenState extends State<GymSessionScreen> {
  List<GymSession> _history = const [];
  late final List<_SlotState> _slots = [for (final s in widget.day.slots) _SlotState(s)];
  bool _loaded = false;
  Timer? _timer;
  int _rest = 0;

  late final List<Move> _warmMoves = GymWarmUp.warmUp(widget.day);
  late final List<Move> _coolMoves = GymWarmUp.coolDown(widget.day);
  bool _warmOn = false;
  bool _coolOn = false;
  bool _warmDone = false;
  bool _coolDone = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    _history = await widget.log.sessions();
    _warmOn = await WarmUpPrefs.warmOn(widget.log.store);
    _coolOn = await WarmUpPrefs.coolOn(widget.log.store);
    for (final s in _slots) {
      _plan(s);
    }
    if (mounted) setState(() => _loaded = true);
  }

  /// Target and pre-filled sets for [s] from its history.
  void _plan(_SlotState s) {
    final past = GymLog.historyOf(_history, s.exerciseId);
    final last = past.isEmpty ? const <SetLog>[] : past.last;
    var target = Progression.next(s.slot, past);
    if (widget.light && last.isNotEmpty) {
      final lastTop = last.map((x) => x.weight ?? 0).fold<double>(0, (a, b) => a > b ? a : b);
      if ((target.weight ?? 0) > lastTop) {
        target = Target(lastTop == 0 ? null : lastTop, target.repsLow, target.repsHigh,
            'Light day: same weight as last time, stop 2 reps before hard.');
      }
    }
    s.target = target;
    s.sets = [
      for (var i = 0; i < s.planned.sets; i++)
        _SetEntry(
          s.target.weight,
          // Same weight as last time: start from last time's reps; else the bottom of the range.
          i < last.length && last[i].weight == s.target.weight && !s.target.deload
              ? last[i].reps.clamp(s.target.repsLow, s.target.repsHigh)
              : s.target.repsLow,
        ),
    ];
  }

  void _startRest(int seconds) {
    _timer?.cancel();
    setState(() => _rest = seconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      setState(() => _rest = (_rest - 1).clamp(0, 9999));
      if (_rest == 0) t.cancel();
    });
  }

  void _toggle(_SlotState s, _SetEntry e) {
    setState(() {
      e.done = !e.done;
      e.best = false;
      if (e.done) {
        final past = GymLog.historyOf(_history, s.exerciseId);
        final done = SetLog(e.weight, e.reps);
        // Best against history and against earlier sets today.
        final today = [for (final x in s.sets) if (x.done && !identical(x, e)) SetLog(x.weight, x.reps)];
        e.best = Progression.isBest(done, [...past, if (today.isNotEmpty) today]);
      }
    });
    if (e.done) {
      if (e.best) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('New best: ${e.weight == null ? '' : '${kg(e.weight!)} × '}${e.reps} on ${s.exercise.name}'),
        ));
      }
      _startRest(s.exercise.restSeconds);
    }
  }

  Future<void> _swap(_SlotState s) async {
    final options = s.exercise.swaps.map(exerciseById).toList();
    if (options.isEmpty) return;
    final picked = await showModalBottomSheet<String>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(title: Text('Equipment busy? Swap for:')),
            for (final o in options)
              ListTile(
                title: Text(o.name),
                subtitle: Text(o.equipment.label),
                onTap: () => Navigator.pop(c, o.id),
              ),
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      s.exerciseId = picked;
      _plan(s);
    });
  }

  /// The exercise explained; a swap picked there replaces this slot.
  Future<void> _details(_SlotState s) async {
    final past = GymLog.historyOf(_history, s.exerciseId);
    final picked = await Navigator.of(context).push(MaterialPageRoute<String>(
      builder: (_) => ExerciseDetailScreen(
        exercise: s.exercise,
        clips: widget.clips,
        lastTime: past.isEmpty ? const [] : past.last,
        canSwap: s.sets.every((e) => !e.done),
      ),
    ));
    if (picked == null || !mounted) return;
    setState(() {
      s.exerciseId = picked;
      _plan(s);
    });
  }

  Future<void> _guided({required bool warm}) async {
    final done = await Navigator.of(context).push(MaterialPageRoute<bool>(
      builder: (_) => GuidedMovesScreen(
        title: warm ? 'Warm-up' : 'Cool-down',
        moves: warm ? _warmMoves : _coolMoves,
        clips: widget.clips,
      ),
    ));
    if (done != true || !mounted) return;
    setState(() {
      if (warm) {
        _warmDone = true;
      } else {
        _coolDone = true;
      }
    });
  }

  /// Hides the warm-up or cool-down card on every gym day (Settings turns it back on).
  Future<void> _hideAlways({required bool warm}) async {
    final store = widget.log.store;
    if (warm) {
      await WarmUpPrefs.setWarm(store, false);
    } else {
      await WarmUpPrefs.setCool(store, false);
    }
    if (!mounted) return;
    setState(() {
      if (warm) {
        _warmOn = false;
      } else {
        _coolOn = false;
      }
    });
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('${warm ? 'Warm-up' : 'Cool-down'} hidden. Turn it back on in Settings → Workouts.'),
    ));
  }

  /// The exercise being worked on: the first one with a set left.
  _SlotState? get _current {
    for (final s in _slots) {
      if (s.sets.any((e) => !e.done)) return s;
    }
    return null;
  }

  /// Fills the next set's reps from the camera; the user still ticks it.
  Future<void> _camera(_SlotState s, RepExercise e) async {
    final count = widget.countWithCamera;
    if (count == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final r = await count(e);
    if (r == null || r.count <= 0 || !mounted) return;
    final i = s.sets.indexWhere((x) => !x.done);
    if (i < 0) return;
    setState(() => s.sets[i].reps = r.count);
    messenger.showSnackBar(SnackBar(content: Text('Set ${i + 1}: ${r.summary}. Check the number, then tick the set.')));
  }

  Future<void> _finish() async {
    final sets = <String, List<SetLog>>{};
    for (final s in _slots) {
      final done = [for (final e in s.sets) if (e.done) SetLog(e.weight, e.reps)];
      if (done.isNotEmpty) (sets[s.exerciseId] ??= []).addAll(done);
    }
    final count = sets.values.fold(0, (a, x) => a + x.length);
    if (count == 0) {
      Navigator.pop<({int sets, int bests})>(context);
      return;
    }
    await widget.log.add(GymSession(at: (widget.now ?? DateTime.now)(), splitId: widget.split.id, dayId: widget.day.id, sets: sets));
    final bests = _slots.expand((s) => s.sets).where((e) => e.done && e.best).length;
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('${widget.day.name} done'),
        content: Text('$count sets${bests > 0 ? ', $bests new best${bests == 1 ? '' : 's'}' : ''}. '
            'Next time HUX sets your targets from today.'),
        actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('OK'))],
      ),
    );
    if (mounted) Navigator.pop<({int sets, int bests})>(context, (sets: count, bests: bests));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.day.name),
        actions: [TextButton(onPressed: _loaded ? _finish : null, child: const Text('Finish'))],
      ),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(HuxSpacing.lg, HuxSpacing.sm, HuxSpacing.lg, 120),
              children: [
                if (_warmOn && !_warmDone && _warmMoves.isNotEmpty) ...[
                  _RoutineCard(
                    title: 'Warm-up',
                    moves: _warmMoves,
                    why: 'Easy cardio, then moving stretches for today\'s muscles.',
                    onStart: () => _guided(warm: true),
                    onSkip: () => setState(() => _warmDone = true),
                    onHide: () => _hideAlways(warm: true),
                  ),
                  const SizedBox(height: 12),
                ],
                for (final s in _slots) ...[
                  _ExerciseCard(
                    state: s,
                    clip: widget.clips?.of(s.exerciseId),
                    current: identical(s, _current),
                    onDetails: () => _details(s),
                    onToggle: (e) => _toggle(s, e),
                    onChanged: () => setState(() {}),
                    onSwap: s.exercise.swaps.isEmpty ? null : () => _swap(s),
                    onCamera: widget.countWithCamera != null && repExerciseFor(s.exercise.id) != null
                        ? () => _camera(s, repExerciseFor(s.exercise.id)!)
                        : null,
                  ),
                  const SizedBox(height: 12),
                ],
                if (_coolOn && !_coolDone && _coolMoves.isNotEmpty)
                  _RoutineCard(
                    title: 'Cool-down',
                    moves: _coolMoves,
                    why: 'Held stretches for the muscles you worked most. Then tap Finish.',
                    onStart: () => _guided(warm: false),
                    onSkip: () => setState(() => _coolDone = true),
                    onHide: () => _hideAlways(warm: false),
                  ),
              ],
            ),
      bottomNavigationBar: _rest > 0
          ? SafeArea(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: HuxSpacing.lg, vertical: 10),
                color: HuxColors.card,
                child: Row(
                  children: [
                    Icon(Icons.timer_outlined, color: huxInk),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Rest ${_rest ~/ 60}:${(_rest % 60).toString().padLeft(2, '0')}',
                              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: huxInk)),
                          if (_current != null)
                            Text('Up next: ${_current!.exercise.name}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 13, color: huxMuted)),
                        ],
                      ),
                    ),
                    TextButton(onPressed: () => setState(() => _rest += 30), child: const Text('+30 s')),
                    TextButton(
                      onPressed: () {
                        _timer?.cancel();
                        setState(() => _rest = 0);
                      },
                      child: const Text('Skip'),
                    ),
                  ],
                ),
              ),
            )
          : null,
    );
  }
}

class _ExerciseCard extends StatelessWidget {
  final _SlotState state;

  /// The 3D clip; null when this exercise has none.
  final ClipRef? clip;

  /// The exercise being worked on now: its clip plays, the others show a still.
  final bool current;
  final VoidCallback onDetails;
  final ValueChanged<_SetEntry> onToggle;
  final VoidCallback onChanged;
  final VoidCallback? onSwap;

  /// Count the next set with the camera; null when it can't be counted.
  final VoidCallback? onCamera;

  const _ExerciseCard({
    required this.state,
    this.clip,
    this.current = false,
    required this.onDetails,
    required this.onToggle, required this.onChanged, this.onSwap, this.onCamera});

  @override
  Widget build(BuildContext context) {
    final ex = state.exercise;
    final t = state.target;
    final bodyweight = ex.equipment == Equipment.bodyweight;
    final step = ex.step;
    return HuxTile(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (clip != null) ...[
            ExerciseClip(
              // A new key restarts the player when the exercise is swapped.
              key: ValueKey('${ex.id}-$current'),
              clip: clip!,
              autoplay: current,
              semanticLabel: '${ex.name}, 3D demonstration',
            ),
            const SizedBox(height: 10),
          ],
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: onDetails,
                  child: Text(ex.name, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: huxInk)),
                ),
              ),
              IconButton(
                tooltip: 'How to do ${ex.name}',
                onPressed: onDetails,
                icon: const Icon(Icons.info_outline_rounded),
              ),
              if (onCamera != null)
                IconButton(
                  tooltip: 'Count this set with the camera',
                  onPressed: onCamera,
                  icon: const Icon(Icons.videocam_outlined),
                ),
              if (onSwap != null) TextButton(onPressed: onSwap, child: const Text('Swap')),
            ],
          ),
          Text(
            '${state.slot.label}${t.weight == null ? '' : ' · ${kg(t.weight!)}'}',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: t.deload ? HuxColors.ringSleep : huxMuted),
          ),
          const SizedBox(height: 2),
          Text(t.reason, style: TextStyle(fontSize: 13, height: 1.35, color: huxInk)),
          const SizedBox(height: 4),
          Text(ex.cue, style: TextStyle(fontSize: 12, height: 1.35, color: huxMuted)),
          const SizedBox(height: 8),
          for (var i = 0; i < state.sets.length; i++)
            _SetRow(
              index: i,
              entry: state.sets[i],
              step: step,
              bodyweight: bodyweight,
              onToggle: () => onToggle(state.sets[i]),
              onChanged: onChanged,
            ),
        ],
      ),
    );
  }
}

class _SetRow extends StatelessWidget {
  final int index;
  final _SetEntry entry;
  final double step;
  final bool bodyweight;
  final VoidCallback onToggle;
  final VoidCallback onChanged;

  const _SetRow({
    required this.index,
    required this.entry,
    required this.step,
    required this.bodyweight,
    required this.onToggle,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final e = entry;
    Widget stepper(String label, String value, VoidCallback? minus, VoidCallback? plus) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: 'Less $label',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 44),
              onPressed: e.done ? null : minus,
              icon: const Icon(Icons.remove_rounded, size: 18),
            ),
            SizedBox(
              width: 50,
              child: Text(value, textAlign: TextAlign.center, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: huxInk)),
            ),
            IconButton(
              tooltip: 'More $label',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 44),
              onPressed: e.done ? null : plus,
              icon: const Icon(Icons.add_rounded, size: 18),
            ),
          ],
        );
    final w = e.weight;
    // Scales down on narrow phones instead of overflowing.
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
      children: [
        SizedBox(width: 44, child: Text('Set ${index + 1}', style: TextStyle(fontSize: 13, color: huxMuted))),
        if (!bodyweight)
          stepper(
            'weight',
            w == null ? '— kg' : kg(w),
            () {
              e.weight = w == null || w - step < 0 ? 0 : w - step;
              onChanged();
            },
            () {
              e.weight = (w ?? 0) + step;
              onChanged();
            },
          ),
        stepper(
          'reps',
          '${e.reps}',
          () {
            if (e.reps > 0) e.reps--;
            onChanged();
          },
          () {
            e.reps++;
            onChanged();
          },
        ),
        const SizedBox(width: 6),
        SizedBox(
          width: 20,
          child: e.best ? const Icon(Icons.emoji_events_rounded, color: HuxColors.ringHabit, size: 20) : null,
        ),
        Checkbox(value: e.done, onChanged: (_) => onToggle()),
      ],
      ),
    );
  }
}

/// The warm-up / cool-down card: what's in it, how long, Start or Skip.
class _RoutineCard extends StatelessWidget {
  final String title;
  final List<Move> moves;
  final String why;
  final VoidCallback onStart;
  final VoidCallback onSkip;
  final VoidCallback onHide;

  const _RoutineCard({
    required this.title,
    required this.moves,
    required this.why,
    required this.onStart,
    required this.onSkip,
    required this.onHide,
  });

  @override
  Widget build(BuildContext context) {
    return HuxTile(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('$title · ${GymWarmUp.minutes(moves)}',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: huxInk)),
              ),
              PopupMenuButton<int>(
                tooltip: 'More',
                onSelected: (_) => onHide(),
                itemBuilder: (_) => const [PopupMenuItem(value: 0, child: Text("Don't show on gym days"))],
              ),
            ],
          ),
          Text(why, style: TextStyle(fontSize: 13, height: 1.35, color: huxMuted)),
          const SizedBox(height: 6),
          Text(moves.map((m) => m.name).join(' · '), style: TextStyle(fontSize: 14, height: 1.35, color: huxInk)),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: FilledButton(onPressed: onStart, child: Text('Start ${title.toLowerCase()}'))),
              const SizedBox(width: 12),
              TextButton(onPressed: onSkip, child: const Text('Skip today')),
            ],
          ),
        ],
      ),
    );
  }
}
