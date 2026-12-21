import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../core/media/exercise_clips.dart';

/// Lets only one exercise clip play at a time across the app.
class _ClipGate {
  _ClipGate._();
  static _ExerciseClipState? _playing;

  static void claim(_ExerciseClipState s) {
    if (identical(_playing, s)) return;
    _playing?._pauseFromGate();
    _playing = s;
  }

  static void release(_ExerciseClipState s) {
    if (identical(_playing, s)) _playing = null;
  }
}

/// A looping, muted 3D exercise clip on a light "stage" card.
///
/// Shows the poster first; plays only when [autoplay] is on and the system
/// "Reduce motion" setting is off. Tap pauses / resumes.
class ExerciseClip extends StatefulWidget {
  final ClipRef clip;
  final bool autoplay;
  final double aspectRatio;
  final String? semanticLabel;

  const ExerciseClip({
    super.key,
    required this.clip,
    this.autoplay = true,
    this.aspectRatio = 16 / 9,
    this.semanticLabel,
  });

  @override
  State<ExerciseClip> createState() => _ExerciseClipState();
}

class _ExerciseClipState extends State<ExerciseClip> with WidgetsBindingObserver {
  VideoPlayerController? _video;
  bool _ready = false;
  bool _userPaused = false;

  bool get _reduceMotion => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.autoplay && !_reduceMotion && _video == null) _start();
    if (_reduceMotion) _video?.pause();
  }

  @override
  void didUpdateWidget(ExerciseClip old) {
    super.didUpdateWidget(old);
    if (old.clip.video != widget.clip.video) {
      _stop();
      if (widget.autoplay && !_reduceMotion) _start();
    }
  }

  Future<void> _start() async {
    final c = VideoPlayerController.asset(
      widget.clip.video,
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    );
    _video = c;
    try {
      await c.initialize();
      await c.setVolume(0);
      await c.setLooping(true);
      if (!mounted || !identical(_video, c)) return;
      _ClipGate.claim(this);
      await c.play();
      setState(() => _ready = true);
    } catch (_) {
      // Poster stays on screen; a missing clip never breaks the page.
    }
  }

  void _stop() {
    _ClipGate.release(this);
    _video?.dispose();
    _video = null;
    _ready = false;
  }

  void _pauseFromGate() {
    _video?.pause();
    if (mounted) setState(() => _userPaused = true);
  }

  void _toggle() {
    final c = _video;
    if (c == null) {
      if (!_reduceMotion) _start();
      return;
    }
    if (c.value.isPlaying) {
      c.pause();
      setState(() => _userPaused = true);
    } else {
      _ClipGate.claim(this);
      c.play();
      setState(() => _userPaused = false);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final c = _video;
    if (c == null) return;
    if (state == AppLifecycleState.resumed) {
      if (!_userPaused && !_reduceMotion) c.play();
    } else {
      c.pause();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _video;
    final showVideo = _ready && c != null && c.value.isInitialized;
    return Semantics(
      label: widget.semanticLabel,
      image: true,
      child: GestureDetector(
        onTap: _toggle,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: ColoredBox(
            // The clips are drawn on white; keep a light stage in both themes.
            color: const Color(0xFFF7F7F5),
            child: AspectRatio(
              aspectRatio: widget.aspectRatio,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.asset(widget.clip.poster, fit: BoxFit.contain, gaplessPlayback: true),
                  if (showVideo)
                    FittedBox(
                      fit: BoxFit.contain,
                      child: SizedBox(
                        width: c.value.size.width,
                        height: c.value.size.height,
                        child: VideoPlayer(c),
                      ),
                    ),
                  if (widget.clip.similar)
                    const Positioned(left: 8, bottom: 8, child: _Tag('Similar movement')),
                  if (showVideo && _userPaused)
                    const Center(child: Icon(Icons.play_circle_outline, size: 44, color: Colors.black45)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  final String text;
  const _Tag(this.text);

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.55), borderRadius: BorderRadius.circular(8)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        child: Text(text, style: const TextStyle(color: Colors.white, fontSize: 11)),
      ),
    );
  }
}
