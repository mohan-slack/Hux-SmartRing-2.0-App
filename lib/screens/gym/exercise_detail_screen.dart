/// One exercise, explained: the 3D clip, muscles worked, how to do it,
/// what you did last time, and swaps when the equipment is busy.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/gym/exercises.dart';
import '../../core/gym/progression.dart';
import '../../core/media/exercise_clips.dart';
import '../../theme/hux_tokens.dart';
import '../../widgets/exercise_clip.dart';
import '../../widgets/hux/hux_kit.dart';
import 'muscle_map.dart';

/// "3 × 10 · 20 kg" style summary of one past session's sets.
String lastTimeLabel(List<SetLog> sets) {
  if (sets.isEmpty) return '';
  final reps = sets.map((s) => s.reps).toList();
  final same = reps.every((r) => r == reps.first);
  final top = sets.map((s) => s.weight ?? 0).fold<double>(0, (a, b) => a > b ? a : b);
  final repText = same ? '${sets.length} × ${reps.first}' : reps.join(', ');
  return top > 0 ? '$repText · ${kg(top)}' : repText;
}

/// 75 → "75 s", 120 → "2 min", 150 → "2.5 min".
String restLabel(int seconds) {
  if (seconds % 60 == 0) return '${seconds ~/ 60} min';
  if (seconds > 90) return '${(seconds / 60).toStringAsFixed(1)} min';
  return '$seconds s';
}

class ExerciseDetailScreen extends StatelessWidget {
  final Exercise exercise;
  final ClipChoice? clips;

  /// Sets from the last time this exercise was done; empty when never.
  final List<SetLog> lastTime;

  /// When true, tapping a swap returns its id to the caller.
  final bool canSwap;

  const ExerciseDetailScreen({
    super.key,
    required this.exercise,
    this.clips,
    this.lastTime = const [],
    this.canSwap = false,
  });

  @override
  Widget build(BuildContext context) {
    final ex = exercise;
    final clip = clips?.of(ex.id);
    final swaps = [for (final id in ex.swaps) if (exerciseLibrary.any((e) => e.id == id)) exerciseById(id)];
    final title = TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: huxInk);
    final body = TextStyle(fontSize: 14, height: 1.4, color: huxInk);
    return Scaffold(
      appBar: AppBar(title: Text(ex.name)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(HuxSpacing.lg, HuxSpacing.sm, HuxSpacing.lg, 40),
        children: [
          if (clip != null) ...[
            ExerciseClip(clip: clip, semanticLabel: '${ex.name}, 3D demonstration'),
            const SizedBox(height: 16),
          ],
          Text(ex.equipment.label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: huxMuted)),
          const SizedBox(height: 12),
          Text('Muscles worked', style: title),
          const SizedBox(height: 8),
          MuscleMap(primary: ex.primary.toSet(), secondary: ex.secondary.toSet(), color: HuxColors.ringHeart, height: 120),
          const SizedBox(height: 8),
          Text(
            'Main: ${ex.primary.map((m) => m.label).join(', ')}'
            '${ex.secondary.isEmpty ? '' : '\nHelping: ${ex.secondary.map((m) => m.label).join(', ')}'}',
            style: body,
          ),
          const SizedBox(height: 16),
          Text('How to do it', style: title),
          const SizedBox(height: 6),
          Text(ex.cue, style: body),
          const SizedBox(height: 6),
          Text('Rest about ${restLabel(ex.restSeconds)} between sets.', style: TextStyle(fontSize: 13, color: huxMuted)),
          if (lastTime.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text('Last time', style: title),
            const SizedBox(height: 6),
            Text(lastTimeLabel(lastTime), style: body),
          ],
          if (swaps.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(canSwap ? 'Equipment busy? Swap for' : 'Alternatives', style: title),
            const SizedBox(height: 6),
            for (final s in swaps)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: _Thumb(clips?.of(s.id)),
                title: Text(s.name),
                subtitle: Text(s.equipment.label),
                trailing: canSwap ? const Icon(Icons.swap_horiz_rounded) : null,
                onTap: canSwap ? () => Navigator.pop<String>(context, s.id) : null,
              ),
          ],
        ],
      ),
    );
  }
}

class _Thumb extends StatelessWidget {
  final ClipRef? clip;
  const _Thumb(this.clip);

  @override
  Widget build(BuildContext context) {
    final c = clip;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 64,
        height: 36,
        color: const Color(0xFFF7F7F5),
        child: c == null ? null : Image.asset(c.poster, fit: BoxFit.contain),
      ),
    );
  }
}
