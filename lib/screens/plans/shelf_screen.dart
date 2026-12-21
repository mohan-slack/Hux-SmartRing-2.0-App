/// One Plans tile opened: its named programmes, each with one line of why.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/plans/plan_shelf.dart';
import '../../theme/hux_tokens.dart';
import '../../widgets/hux/hux_kit.dart';

class ShelfScreen extends StatelessWidget {
  final ShelfTile tile;
  final List<ShelfEntry> entries;
  final Future<void> Function(ShelfEntry entry) onOpen;

  const ShelfScreen({super.key, required this.tile, required this.entries, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tile.label)),
      body: entries.isEmpty
          ? Padding(
              padding: const EdgeInsets.all(HuxSpacing.lg),
              child: Text(
                '${tile.label} programmes are coming soon. Until then, Walking and Home workouts are ready to start.',
                style: TextStyle(fontSize: 16, height: 1.4, color: huxMuted),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(HuxSpacing.lg, HuxSpacing.sm, HuxSpacing.lg, HuxSpacing.xxl),
              itemCount: entries.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, i) {
                final e = entries[i];
                return HuxTile(
                  onTap: () => onOpen(e),
                  semanticLabel: '${e.name}. ${e.meta}. ${e.why}',
                  child: ExcludeSemantics(
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(e.name, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: huxInk)),
                              const SizedBox(height: 2),
                              Text(e.meta, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: huxMuted)),
                              const SizedBox(height: 8),
                              Text(e.why, style: TextStyle(fontSize: 14, height: 1.35, color: huxInk)),
                            ],
                          ),
                        ),
                        Icon(Icons.chevron_right_rounded, color: huxMuted),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
