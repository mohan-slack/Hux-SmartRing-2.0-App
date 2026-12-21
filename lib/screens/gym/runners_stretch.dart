/// After a run or interval walk: offer a short guided stretch.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/gym/warm_up.dart';
import '../../core/media/exercise_clips.dart';
import '../../core/plans/plan_library.dart' show runPlanIds;
import '../../core/storage/health_store.dart';
import '../../widgets/hux/hux_kit.dart';
import 'guided_moves_screen.dart';

/// Plans whose finished sessions get the stretch offer.
const stretchAfterPlanIds = {...runPlanIds, 'interval_walk'};

/// Asks once after a finished session; does nothing when the user said
/// "Don't ask after runs".
Future<void> offerRunnersStretch(BuildContext context, {required String planId, required HealthStore store, ClipChoice? clips}) async {
  if (!stretchAfterPlanIds.contains(planId)) return;
  if (!await WarmUpPrefs.runOn(store)) return;
  if (!context.mounted) return;
  final moves = runnersStretch();
  final choice = await showModalBottomSheet<String>(
    context: context,
    builder: (c) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text("Stretch while you're warm · ${GymWarmUp.minutes(moves)}",
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: huxInk)),
            const SizedBox(height: 6),
            Text(moves.map((m) => m.name).join(' · '), style: TextStyle(fontSize: 14, height: 1.35, color: huxMuted)),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton(onPressed: () => Navigator.pop(c, 'start'), child: const Text('Start stretch')),
            ),
            Row(
              children: [
                TextButton(onPressed: () => Navigator.pop(c), child: const Text('Not now')),
                const Spacer(),
                TextButton(onPressed: () => Navigator.pop(c, 'never'), child: const Text("Don't ask after runs")),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  if (!context.mounted) return;
  if (choice == 'never') {
    await WarmUpPrefs.setRun(store, false);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Turned off. Turn it back on in Settings → Workouts.')));
    }
  } else if (choice == 'start') {
    await Navigator.of(context).push(MaterialPageRoute<bool>(
      builder: (_) => GuidedMovesScreen(title: "Runner's stretch", moves: moves, clips: clips),
    ));
  }
}
