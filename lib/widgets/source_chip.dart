/// Small "From Oura" / "Demo data" label under a health number.
/// Tap opens Data sources (where the user can see and change them).
library;

import 'package:material_ui/material_ui.dart';

import '../core/ring/value_source.dart';
import 'hux/hux_kit.dart' show huxMuted;

/// Darker than the banner amber so it reads on light tiles.
const _demoInk = Color(0xFFA36A00);

class SourceChip extends StatelessWidget {
  final ValueSource? source;
  final VoidCallback? onTap;

  const SourceChip(this.source, {super.key, this.onTap});

  @override
  Widget build(BuildContext context) {
    final s = source;
    if (s == null) return const SizedBox.shrink();
    final color = s.isDemo ? _demoInk : huxMuted;
    final chip = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(s.isDemo ? Icons.science_outlined : Icons.sensors_rounded, size: 13, color: color),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            s.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: color),
          ),
        ),
      ],
    );
    return Semantics(
      button: onTap != null,
      label: 'Source: ${s.detail}',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: chip),
      ),
    );
  }
}
