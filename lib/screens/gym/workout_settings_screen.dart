/// Settings → Workouts: which 3D trainer the clips show, and the
/// warm-up / cool-down / after-run stretch switches.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/gym/warm_up.dart';
import '../../core/media/exercise_clips.dart';
import '../../core/storage/health_store.dart';
import '../../theme/hux_tokens.dart';
import '../../widgets/hux/hux_kit.dart';

/// The clip used to preview each trainer.
const _previewId = 'push_up';

class WorkoutSettingsScreen extends StatefulWidget {
  final HealthStore store;
  final ClipCatalog catalog;

  const WorkoutSettingsScreen({super.key, required this.store, required this.catalog});

  @override
  State<WorkoutSettingsScreen> createState() => _WorkoutSettingsScreenState();
}

class _WorkoutSettingsScreenState extends State<WorkoutSettingsScreen> {
  Trainer? _trainer;
  bool _warm = true, _cool = true, _run = true;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final s = widget.store;
    final t = await TrainerPrefs.orDefault(s);
    final warm = await WarmUpPrefs.warmOn(s);
    final cool = await WarmUpPrefs.coolOn(s);
    final run = await WarmUpPrefs.runOn(s);
    if (!mounted) return;
    setState(() {
      _trainer = t;
      _warm = warm;
      _cool = cool;
      _run = run;
      _loaded = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final body = TextStyle(fontSize: 13, height: 1.35, color: huxMuted);
    return Scaffold(
      appBar: AppBar(title: const Text('Workouts')),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(HuxSpacing.lg, HuxSpacing.sm, HuxSpacing.lg, 40),
              children: [
                const HuxTileLabel('Trainer in exercise clips'),
                TrainerPicker(
                  catalog: widget.catalog,
                  selected: _trainer,
                  onPick: (t) async {
                    await TrainerPrefs.set(widget.store, t);
                    if (mounted) setState(() => _trainer = t);
                  },
                ),
                const SizedBox(height: 6),
                Text('Only changes the 3D figure. Plans and numbers stay the same.', style: body),
                const SizedBox(height: 20),
                const HuxTileLabel('Before and after'),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Gym warm-up'),
                  subtitle: const Text('Easy bike and moving stretches before each gym day'),
                  value: _warm,
                  onChanged: (v) async {
                    await WarmUpPrefs.setWarm(widget.store, v);
                    setState(() => _warm = v);
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Gym cool-down'),
                  subtitle: const Text('Held stretches for the muscles you worked'),
                  value: _cool,
                  onChanged: (v) async {
                    await WarmUpPrefs.setCool(widget.store, v);
                    setState(() => _cool = v);
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Stretch after runs'),
                  subtitle: const Text('Offered after runs and interval walks'),
                  value: _run,
                  onChanged: (v) async {
                    await WarmUpPrefs.setRun(widget.store, v);
                    setState(() => _run = v);
                  },
                ),
              ],
            ),
    );
  }
}

/// Two still frames (man / woman) to tap; used in Settings and the
/// one-time question before the first workout.
class TrainerPicker extends StatelessWidget {
  final ClipCatalog catalog;
  final Trainer? selected;
  final ValueChanged<Trainer> onPick;

  const TrainerPicker({super.key, required this.catalog, required this.selected, required this.onPick});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        for (final t in Trainer.values) ...[
          if (t != Trainer.values.first) const SizedBox(width: 12),
          Expanded(
            child: Semantics(
              button: true,
              selected: selected == t,
              label: t == Trainer.man ? 'Man' : 'Woman',
              excludeSemantics: true,
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => onPick(t),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: selected == t ? scheme.primary : huxMuted.withValues(alpha: 0.3),
                      width: selected == t ? 3 : 1,
                    ),
                  ),
                  child: Column(
                    children: [
                      ClipRRect(
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
                        child: AspectRatio(
                          aspectRatio: 16 / 9,
                          child: ColoredBox(
                            color: const Color(0xFFF7F7F5),
                            child: switch (catalog.clipFor(_previewId, t)) {
                              final c? => Image.asset(c.poster, fit: BoxFit.contain),
                              null => const SizedBox.shrink(),
                            },
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (selected == t) ...[
                              Icon(Icons.check_circle_rounded, size: 18, color: scheme.primary),
                              const SizedBox(width: 4),
                            ],
                            Text(t == Trainer.man ? 'Man' : 'Woman',
                                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: huxInk)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Asks once, before the first workout with clips. Returns the pick, or
/// null when dismissed (the default is then used and the question stays).
Future<Trainer?> askTrainerOnce(BuildContext context, ClipCatalog catalog) {
  return showModalBottomSheet<Trainer>(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Who should show you the moves?', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: huxInk)),
            const SizedBox(height: 4),
            Text('A 3D trainer shows each exercise. Change it any time in Settings → Workouts.',
                style: TextStyle(fontSize: 14, height: 1.35, color: huxMuted)),
            const SizedBox(height: 14),
            TrainerPicker(catalog: catalog, selected: null, onPick: (t) => Navigator.pop(c, t)),
          ],
        ),
      ),
    ),
  );
}
