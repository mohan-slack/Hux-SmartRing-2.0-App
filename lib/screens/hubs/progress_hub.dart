/// Progress tab: week Score, Trends, weekly Story and Streaks behind one segmented
/// switch. [section] lets other parts of the app open a given section.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/meaning/weekly_story.dart';
import '../../core/progress/progress_service.dart';
import '../../core/storage/health_store.dart';
import '../../core/vault/check_in_status.dart';
import '../../core/vault/vault_service.dart';
import '../../theme/hux_tokens.dart';
import '../progress/progress_screen.dart';
import '../progress/score_screen.dart';
import '../story_screen.dart';
import '../trends_screen.dart';

enum ProgressSection { score, trends, story, streaks }

class ProgressHub extends StatelessWidget {
  final HealthStore store;
  final WeeklyStoryService storyService;
  final ProgressService progress;
  final ValueNotifier<ProgressSection> section;

  /// Pinged when the Progress tab becomes visible (see AppShell).
  final Listenable? refreshSignal;

  /// Health Records: a strip for an active recovery or Face check.
  final VaultService? vault;
  final VoidCallback? onOpenRecovery;
  final VoidCallback? onOpenFaceCheck;

  const ProgressHub({
    super.key,
    required this.store,
    required this.storyService,
    required this.progress,
    required this.section,
    this.refreshSignal,
    this.vault,
    this.onOpenRecovery,
    this.onOpenFaceCheck,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return ValueListenableBuilder<ProgressSection>(
      valueListenable: section,
      builder: (context, current, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(HuxSpacing.lg, HuxSpacing.sm, HuxSpacing.lg, HuxSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Progress', style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: HuxSpacing.md),
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<ProgressSection>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: ProgressSection.score, label: Text('Score')),
                      ButtonSegment(value: ProgressSection.trends, label: Text('Trends')),
                      ButtonSegment(value: ProgressSection.story, label: Text('Story')),
                      ButtonSegment(value: ProgressSection.streaks, label: Text('Streaks')),
                    ],
                    selected: {current},
                    onSelectionChanged: (s) => section.value = s.first,
                  ),
                ),
                if (vault != null)
                  _CheckInStrip(
                    vault: vault!,
                    refreshSignal: refreshSignal,
                    onOpenRecovery: onOpenRecovery,
                    onOpenFaceCheck: onOpenFaceCheck,
                  ),
              ],
            ),
          ),
          Expanded(
            child: IndexedStack(
              index: current.index,
              children: [
                ScoreScreen(store: store, progress: progress, refreshSignal: refreshSignal),
                TrendsScreen(store: store, refreshSignal: refreshSignal),
                StoryScreen(storyService: storyService, refreshSignal: refreshSignal),
                ProgressScreen(progress: progress, embedded: true, refreshSignal: refreshSignal),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One or two tappable lines while a recovery or Face check is active.
/// No body parts or numbers here: those stay behind the Health Records lock.
class _CheckInStrip extends StatefulWidget {
  final VaultService vault;
  final Listenable? refreshSignal;
  final VoidCallback? onOpenRecovery;
  final VoidCallback? onOpenFaceCheck;

  const _CheckInStrip({required this.vault, this.refreshSignal, this.onOpenRecovery, this.onOpenFaceCheck});

  @override
  State<_CheckInStrip> createState() => _CheckInStripState();
}

class _CheckInStripState extends State<_CheckInStrip> {
  CheckInStatus _status = const CheckInStatus();

  @override
  void initState() {
    super.initState();
    widget.refreshSignal?.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    widget.refreshSignal?.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      if (await widget.vault.consent() == null) return;
      final status = CheckInStatus.of((await widget.vault.load()).of(null), DateTime.now());
      if (mounted) setState(() => _status = status);
    } catch (_) {
      // Locked out or unreadable: no strip.
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_status.isEmpty) return const SizedBox.shrink();
    final now = DateTime.now();
    Widget row(IconData icon, String line, VoidCallback? onTap) => InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Icon(icon, size: 20, color: HuxColors.accentIndigo),
                const SizedBox(width: 10),
                Expanded(child: Text(line, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600))),
                const Icon(Icons.chevron_right_rounded, size: 20),
              ],
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.only(top: HuxSpacing.md),
      child: Material(
        color: HuxColors.accentIndigo.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        child: Column(
          children: [
            if (_status.recoveryLine(now) case final l?) row(Icons.trending_up_rounded, l, widget.onOpenRecovery),
            if (_status.faceLine(now) case final l?) row(Icons.face_rounded, l, widget.onOpenFaceCheck),
          ],
        ),
      ),
    );
  }
}
