/// Breathe 2 minutes: a circle that grows as you breathe in (4 s) and
/// shrinks as you breathe out (6 s), with a light tap at each change so
/// the eyes can close. No stress score is invented.
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../core/mind/daily_wisdom.dart';
import '../../theme/hux_tokens.dart';
import '../../widgets/hux/hux_kit.dart';

class BreathingScreen extends StatefulWidget {
  final Duration length;
  final BreathPattern pattern;

  /// Light taps at each change of breath (off in widget tests).
  final bool haptics;

  const BreathingScreen({
    super.key,
    this.length = const Duration(minutes: 2),
    this.pattern = BreathPattern.calm,
    this.haptics = true,
  });

  @override
  State<BreathingScreen> createState() => _BreathingScreenState();
}

class _BreathingScreenState extends State<BreathingScreen> {
  DateTime? _startedAt;
  int _elapsedMs = 0;
  Timer? _timer;
  BreathPhase? _lastPhase;
  bool _done = false;

  @override
  void dispose() {
    _timer?.cancel();
    _awake(false);
    super.dispose();
  }

  void _awake(bool on) {
    try {
      on ? WakelockPlus.enable() : WakelockPlus.disable();
    } catch (_) {}
  }

  void _start() {
    _awake(true);
    setState(() => _startedAt = DateTime.now());
    _timer = Timer.periodic(const Duration(milliseconds: 50), (_) => _tick());
  }

  void _tick() {
    final ms = DateTime.now().difference(_startedAt!).inMilliseconds;
    if (ms >= widget.length.inMilliseconds) {
      _timer?.cancel();
      _awake(false);
      if (widget.haptics) HapticFeedback.mediumImpact();
      setState(() {
        _elapsedMs = widget.length.inMilliseconds;
        _done = true;
      });
      return;
    }
    final phase = widget.pattern.phaseAt(ms);
    if (phase != _lastPhase) {
      _lastPhase = phase;
      if (widget.haptics) HapticFeedback.lightImpact();
    }
    setState(() => _elapsedMs = ms);
  }

  @override
  Widget build(BuildContext context) {
    final started = _startedAt != null;
    final phase = widget.pattern.phaseAt(_elapsedMs);
    final size = started && !_done ? widget.pattern.sizeAt(_elapsedMs) : 0.4;
    final left = Duration(milliseconds: widget.length.inMilliseconds - _elapsedMs);
    final secs = left.inSeconds;
    return Scaffold(
      appBar: AppBar(title: const Text('Breathe')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(HuxSpacing.lg),
          child: Column(
            children: [
              const Spacer(),
              Text(
                _done
                    ? 'Done'
                    : !started
                        ? 'In for ${widget.pattern.inSeconds}, out for ${widget.pattern.outSeconds}'
                        : phase == BreathPhase.inhale
                            ? 'Breathe in'
                            : 'Breathe out',
                style: huxDisplay(28),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: 260,
                height: 260,
                child: Center(
                  child: Container(
                    width: 100 + 160 * size,
                    height: 100 + 160 * size,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: HuxColors.ringSleep.withValues(alpha: 0.25 + 0.35 * size),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Text(
                _done
                    ? '${widget.pattern.breathsIn(widget.length)} slow breaths. Notice how you feel now.'
                    : started
                        ? '${secs ~/ 60}:${(secs % 60).toString().padLeft(2, '0')} left'
                        : 'Sit comfortably. A light tap marks each change, so you can close your eyes.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16, height: 1.4, color: huxMuted),
              ),
              const Spacer(),
              if (!started)
                FilledButton(onPressed: _start, child: const Text('Start'))
              else if (_done)
                FilledButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Done'))
              else
                TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Stop')),
            ],
          ),
        ),
      ),
    );
  }
}
