/// A short timed routine (gym warm-up or cool-down): one move at a time
/// with its 3D clip, a countdown, and Skip. Pops true when finished.
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../core/gym/warm_up.dart';
import '../../core/media/exercise_clips.dart';
import '../../theme/hux_tokens.dart';
import '../../widgets/exercise_clip.dart';
import '../../widgets/hux/hux_kit.dart';

class GuidedMovesScreen extends StatefulWidget {
  final String title;
  final List<Move> moves;
  final ClipChoice? clips;

  /// Clock for tests; null = the real time.
  final DateTime Function()? now;

  const GuidedMovesScreen({super.key, required this.title, required this.moves, this.clips, this.now});

  @override
  State<GuidedMovesScreen> createState() => _GuidedMovesScreenState();
}

class _GuidedMovesScreenState extends State<GuidedMovesScreen> {
  int _index = 0;
  Timer? _timer;

  /// Wall-clock end of the current move (null while paused).
  DateTime? _endAt;

  /// Seconds left, kept while paused.
  late int _left = widget.moves.first.seconds;

  DateTime _now() => (widget.now ?? DateTime.now)();

  Move get _move => widget.moves[_index];

  @override
  void initState() {
    super.initState();
    _keepAwake(true);
    _resume();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _keepAwake(false);
    super.dispose();
  }

  void _keepAwake(bool on) {
    try {
      on ? WakelockPlus.enable() : WakelockPlus.disable();
    } catch (_) {}
  }

  void _resume() {
    _endAt = _now().add(Duration(seconds: _left));
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 250), (_) => _tick());
    setState(() {});
  }

  void _pause() {
    _timer?.cancel();
    _endAt = null;
    setState(() {});
  }

  void _tick() {
    final end = _endAt;
    if (end == null || !mounted) return;
    final left = end.difference(_now()).inMilliseconds;
    final secs = (left / 1000).ceil().clamp(0, 9999);
    if (secs != _left) setState(() => _left = secs);
    if (left <= 0) _next();
  }

  void _next() {
    HapticFeedback.mediumImpact();
    if (_index + 1 >= widget.moves.length) {
      _timer?.cancel();
      Navigator.pop<bool>(context, true);
      return;
    }
    setState(() {
      _index++;
      _left = _move.seconds;
    });
    _resume();
  }

  @override
  Widget build(BuildContext context) {
    final m = _move;
    final clip = widget.clips?.of(m.id);
    final paused = _endAt == null;
    final upNext = _index + 1 < widget.moves.length ? widget.moves[_index + 1].name : null;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(HuxSpacing.lg, HuxSpacing.sm, HuxSpacing.lg, 24),
          children: [
            Text('${_index + 1} of ${widget.moves.length}', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: huxMuted)),
            const SizedBox(height: 8),
            if (clip != null) ...[
              ExerciseClip(key: ValueKey(m.id), clip: clip, semanticLabel: '${m.name}, 3D demonstration'),
              const SizedBox(height: 16),
            ],
            Text(m.name, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: huxInk)),
            const SizedBox(height: 6),
            Text(m.cue, style: TextStyle(fontSize: 15, height: 1.4, color: huxInk)),
            const SizedBox(height: 20),
            Center(
              child: Semantics(
                liveRegion: true,
                label: '$_left seconds left',
                excludeSemantics: true,
                child: Text(
                  '${_left ~/ 60}:${(_left % 60).toString().padLeft(2, '0')}',
                  style: TextStyle(fontSize: 56, fontWeight: FontWeight.w800, color: huxInk, fontFeatures: const [FontFeature.tabularFigures()]),
                ),
              ),
            ),
            if (upNext != null)
              Center(child: Text('Next: $upNext', style: TextStyle(fontSize: 14, color: huxMuted))),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: paused ? _resume : _pause,
                    icon: Icon(paused ? Icons.play_arrow_rounded : Icons.pause_rounded),
                    label: Text(paused ? 'Resume' : 'Pause'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _next,
                    icon: const Icon(Icons.skip_next_rounded),
                    label: Text(upNext == null ? 'Done' : 'Next'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
