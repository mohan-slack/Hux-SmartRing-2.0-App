/// One gym split: why it works, its days with the muscles each one
/// works, and Start on the next day in the rotation.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/reps/rep_counter.dart';
import '../../core/gym/exercises.dart';
import '../../core/gym/gym_log.dart';
import '../../core/gym/splits.dart';
import '../../core/media/exercise_clips.dart';
import '../../theme/hux_tokens.dart';
import '../../widgets/hux/hux_kit.dart';
import 'gym_session_screen.dart';
import 'muscle_map.dart';

class GymSplitScreen extends StatefulWidget {
  final GymSplit split;
  final GymLog log;

  /// Told after a saved session (e.g. share with a Circle, the morning note).
  final void Function(GymDay day, ({int sets, int bests}) result)? onFinished;

  /// Counts a set with the camera (squats, lunges, push-ups, plank); null hides it.
  final Future<RepResult?> Function(RepExercise e)? countWithCamera;

  /// 3D exercise clips with the user's trainer; null shows none.
  final ClipChoice? clips;

  const GymSplitScreen({super.key, required this.split, required this.log, this.onFinished, this.countWithCamera, this.clips});

  @override
  State<GymSplitScreen> createState() => _GymSplitScreenState();
}

class _GymSplitScreenState extends State<GymSplitScreen> {
  GymDay? _next;
  int _done = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final cur = await widget.log.current();
    final all = await widget.log.sessions();
    if (!mounted) return;
    setState(() {
      _next = cur != null && cur.split.id == widget.split.id ? cur.next : widget.split.days.first;
      _done = all.where((s) => s.splitId == widget.split.id).length;
    });
  }

  Future<void> _start(GymDay day) async {
    final result = await Navigator.of(context).push(MaterialPageRoute<({int sets, int bests})>(
      builder: (_) => GymSessionScreen(
        split: widget.split,
        day: day,
        log: widget.log,
        countWithCamera: widget.countWithCamera,
        clips: widget.clips,
      ),
    ));
    await _load();
    if (result != null) widget.onFinished?.call(day, result);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.split;
    final next = _next ?? s.days.first;
    return Scaffold(
      appBar: AppBar(title: Text(s.name)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(HuxSpacing.lg, HuxSpacing.sm, HuxSpacing.lg, HuxSpacing.xxl),
        children: [
          Text(s.why, style: TextStyle(fontSize: 15, height: 1.4, color: huxInk)),
          const SizedBox(height: 6),
          Text('${s.frequency} · ${s.level}${_done > 0 ? ' · $_done done' : ''}',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: huxMuted)),
          const SizedBox(height: 16),
          for (final day in s.days) ...[
            _DayCard(day: day, isNext: day.id == next.id, onStart: () => _start(day)),
            const SizedBox(height: 12),
          ],
          Text('Lift with good form and stop if anything hurts sharply. If you have a heart, joint or back problem, '
              'check with your doctor or physiotherapist before heavy lifting.',
              style: TextStyle(fontSize: 12, height: 1.35, color: huxMuted)),
        ],
      ),
    );
  }
}

class _DayCard extends StatelessWidget {
  final GymDay day;
  final bool isNext;
  final VoidCallback onStart;

  const _DayCard({required this.day, required this.isNext, required this.onStart});

  @override
  Widget build(BuildContext context) {
    final muscles = musclesOf(day.exercises);
    return HuxTile(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(day.name, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: huxInk))),
              if (isNext) const HuxStatChip('Next', tone: HuxTone.good),
            ],
          ),
          const SizedBox(height: 10),
          MuscleMap(primary: muscles.primary, secondary: muscles.secondary, color: HuxColors.ringHeart, height: 120),
          const SizedBox(height: 10),
          for (final slot in day.slots)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  Expanded(child: Text(slot.exercise.name, style: TextStyle(fontSize: 15, color: huxInk))),
                  Text(slot.label, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: huxMuted)),
                ],
              ),
            ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: isNext
                ? FilledButton(onPressed: onStart, child: Text('Start ${day.name}'))
                : OutlinedButton(onPressed: onStart, child: Text('Start ${day.name}')),
          ),
        ],
      ),
    );
  }
}
