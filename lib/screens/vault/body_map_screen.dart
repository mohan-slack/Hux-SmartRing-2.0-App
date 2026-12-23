/// Body Map: every Vault record pinned to the part it is about, and a
/// quick 0–10 pain log per part. Front and back, the whole body.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/journeys/journey_service.dart';
import '../../core/vault/body_map_layout.dart';
import '../../core/vault/doc_reader.dart';
import '../../core/vault/vault_models.dart';
import '../../core/vault/vault_service.dart';
import '../../theme/hux_page.dart';
import '../../theme/hux_tokens.dart';
import 'mirror_screen.dart';
import 'vault_record_screen.dart';
import 'vault_review_screen.dart';
import 'vault_widgets.dart';

/// Pain above this on a weight-bearing part suggests low-impact workouts.
const _lowImpactAbove = 4;
const _weightBearing = {
  BodyPart.hip,
  BodyPart.thigh,
  BodyPart.knee,
  BodyPart.leg,
  BodyPart.ankle,
  BodyPart.foot,
  BodyPart.lowerBack,
  BodyPart.spine,
  BodyPart.wrist,
};

Color painColor(int level) => level >= 7
    ? HuxColors.ringHeart
    : level >= 4
        ? HuxColors.ringSteps
        : HuxColors.ringHabit;

class BodyMapScreen extends StatefulWidget {
  final VaultService vault;

  /// For the "switch to Low impact" offer; null = no offer.
  final JourneyService? journeys;
  final DateTime Function()? now;

  const BodyMapScreen({super.key, required this.vault, this.journeys, this.now});

  @override
  State<BodyMapScreen> createState() => _BodyMapScreenState();
}

class _BodyMapScreenState extends State<BodyMapScreen> {
  bool _front = true;
  VaultData _data = VaultData.empty;
  BodyRegion? _selected;

  DateTime _now() => (widget.now ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    VaultSecure.set(true);
    _reload();
  }

  @override
  void dispose() {
    VaultSecure.set(false);
    super.dispose();
  }

  Future<void> _reload() async {
    try {
      final d = (await widget.vault.load()).of(null);
      if (mounted) setState(() => _data = d);
    } on VaultLockedOut {
      // The Vault screen explains this; the map just stays empty.
    }
  }

  void _tap(Offset local, Size size) {
    final p = Offset(local.dx / size.width * BodyMapLayout.width, local.dy / size.height * BodyMapLayout.height);
    final r = BodyMapLayout.hit(p, front: _front);
    if (r == null) return;
    setState(() => _selected = r);
    _openPart(r.part, r.side);
  }

  Future<void> _openPart(BodyPart part, BodySide? side) async {
    final action = await showModalBottomSheet<_PartAction>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: HuxColors.bg,
      builder: (_) => _PartSheet(part: part, side: side, data: _data),
    );
    if (!mounted) return;
    setState(() => _selected = null);
    switch (action) {
      case null:
        return;
      case _OpenRecord(:final doc):
        await Navigator.of(context).push(MaterialPageRoute<bool>(builder: (_) => VaultRecordScreen(doc: doc, vault: widget.vault)));
      case _AddRecord():
        final today = _now();
        final label = part.paired && side != null ? '${side.label} ${part.label.toLowerCase()}' : part.label;
        await Navigator.of(context).push(MaterialPageRoute<VaultDoc>(
          builder: (_) => VaultReviewScreen(
            draft: VaultDraft(
              type: VaultDocType.other,
              title: '$label note',
              date: DateTime(today.year, today.month, today.day),
              part: part,
              side: part.paired ? side : null,
              text: '',
            ),
            pages: const [],
            vault: widget.vault,
            now: widget.now,
          ),
        ));
      case _LogPain(:final level):
        await widget.vault.logPain(part, side, level);
        await _offerLowImpact(part, level);
    }
    await _reload();
  }

  Future<void> _openMirror() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => MirrorScreen(vault: widget.vault, now: widget.now)));
    await _reload();
  }

  Future<void> _offerLowImpact(BodyPart part, int level) async {
    final j = widget.journeys;
    if (j == null || level <= _lowImpactAbove || !_weightBearing.contains(part)) return;
    if (await j.lowImpact()) return;
    if (!mounted) return;
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Go easier on it?'),
        content: Text(
          'You rated your ${part.label.toLowerCase()} $level out of 10. Switch Journey workouts to Low impact '
          '(no jumping, joint-friendly moves)? You can switch back any time. If the pain is new or strong, check with your doctor.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Not now')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Switch to Low impact')),
        ],
      ),
    );
    if (yes == true) {
      await j.setLowImpact(true);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Journey workouts are now Low impact.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final now = _now();
    final pain = _data.recentPain(now);
    final pinned = <BodyRegion, List<VaultDoc>>{};
    for (final d in _data.sorted) {
      final p = d.part;
      if (p == null) continue;
      final r = BodyMapLayout.find(p, d.side, front: _front) ?? BodyMapLayout.find(p, d.side, front: !_front);
      if (r == null || r.front != _front) continue;
      (pinned[r] ??= []).add(d);
    }
    final onMap = <(BodyPart, BodySide?)>{
      for (final d in _data.docs)
        if (d.part != null) (d.part!, d.part!.paired ? d.side : null),
      for (final p in pain)
        if (p.level > 0) (p.part, p.side),
    }.toList()
      ..sort((a, b) => a.$1.index.compareTo(b.$1.index));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Body Map'),
        actions: [
          TextButton.icon(
            onPressed: _openMirror,
            icon: const Icon(Icons.face_retouching_natural_rounded),
            label: const Text('Mirror'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(HuxSpacing.lg, HuxSpacing.sm, HuxSpacing.lg, HuxSpacing.xxl),
        children: [
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: true, label: Text('Front')),
              ButtonSegment(value: false, label: Text('Back')),
            ],
            selected: {_front},
            onSelectionChanged: (s) => setState(() => _front = s.first),
          ),
          const SizedBox(height: HuxSpacing.md),
          HuxCard(
            padding: const EdgeInsets.symmetric(vertical: HuxSpacing.lg),
            child: Column(
              children: [
                Text('Tap a part to see its records or log pain',
                    style: text.bodyMedium?.copyWith(color: HuxColors.mutedText)),
                const SizedBox(height: 8),
                Center(
                  child: SizedBox(
                    width: 230,
                    height: 460,
                    child: LayoutBuilder(
                      builder: (_, box) => Semantics(
                        label: '${_front ? 'Front' : 'Back'} of the body. The list below has every part with a record.',
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTapUp: (d) => _tap(d.localPosition, box.biggest),
                          child: CustomPaint(
                            size: box.biggest,
                            painter: _BodyPainter(
                              front: _front,
                              pain: pain,
                              pinned: pinned,
                              selected: _selected,
                              skin: HuxColors.chartTrack,
                              outline: HuxColors.hairline,
                              ink: HuxColors.ink,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(_front ? 'Facing you: their right is on your left' : 'From behind: their left is on your left',
                    style: text.bodySmall?.copyWith(color: HuxColors.mutedText)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 14,
                  runSpacing: 6,
                  alignment: WrapAlignment.center,
                  children: [
                    const _Key(color: vaultColor, label: 'Record', dot: true),
                    _Key(color: painColor(2), label: 'Mild pain'),
                    _Key(color: painColor(5), label: 'Moderate'),
                    _Key(color: painColor(8), label: 'Strong'),
                  ],
                ),
              ],
            ),
          ),
          const VaultSectionTitle('Not on the figure'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final p in [BodyPart.heart, ...BodyMapLayout.offFigure])
                ActionChip(
                  avatar: const Icon(Icons.add_circle_outline_rounded, size: 18),
                  label: Text(p.label),
                  onPressed: () => _openPart(p, null),
                ),
            ],
          ),
          if (onMap.isNotEmpty) ...[
            const VaultSectionTitle('On your map'),
            HuxCard(
              padding: const EdgeInsets.symmetric(horizontal: HuxSpacing.lg, vertical: 4),
              child: Column(
                children: [
                  for (final (part, side) in onMap)
                    _PlaceRow(
                      part: part,
                      side: side,
                      records: _data.recordsFor(part, side).length,
                      pain: _data.painFor(part, side).firstOrNull,
                      onTap: () => _openPart(part, side),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: HuxSpacing.lg),
          Text(
            'A map of your own records and pain ratings, not a diagnosis. For new, strong or lasting pain, see a doctor.',
            style: text.bodySmall?.copyWith(color: HuxColors.mutedText),
          ),
        ],
      ),
    );
  }
}

class _PlaceRow extends StatelessWidget {
  final BodyPart part;
  final BodySide? side;
  final int records;
  final PainEntry? pain;
  final VoidCallback onTap;

  const _PlaceRow({required this.part, required this.side, required this.records, required this.pain, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final label = part.paired && side != null ? '${side!.label} ${part.label.toLowerCase()}' : part.label;
    final p = pain;
    return HuxListRow(
      icon: Icons.place_rounded,
      color: p != null && p.level > 0 ? painColor(p.level) : vaultColor,
      title: label,
      subtitle: [
        if (records > 0) '$records ${records == 1 ? 'record' : 'records'}',
        if (p != null) 'pain ${p.level}/10 on ${vaultDate(p.at)}',
      ].join(' · '),
      onTap: onTap,
    );
  }
}

class _Key extends StatelessWidget {
  final Color color;
  final String label;
  final bool dot;
  const _Key({required this.color, required this.label, this.dot = false});

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: dot ? 10 : 14,
            height: 10,
            decoration: BoxDecoration(
              color: dot ? color : color.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(dot ? 5 : 3),
            ),
          ),
          const SizedBox(width: 6),
          Text(label, style: TextStyle(fontSize: 13, color: HuxColors.mutedText)),
        ],
      );
}

// ---- part sheet ----------------------------------------------------------

sealed class _PartAction {
  const _PartAction();
}

class _OpenRecord extends _PartAction {
  final VaultDoc doc;
  const _OpenRecord(this.doc);
}

class _AddRecord extends _PartAction {
  const _AddRecord();
}

class _LogPain extends _PartAction {
  final int level;
  const _LogPain(this.level);
}

class _PartSheet extends StatefulWidget {
  final BodyPart part;
  final BodySide? side;
  final VaultData data;
  const _PartSheet({required this.part, required this.side, required this.data});

  @override
  State<_PartSheet> createState() => _PartSheetState();
}

class _PartSheetState extends State<_PartSheet> {
  late final List<PainEntry> _history = widget.data.painFor(widget.part, widget.side);
  late double _level = (_history.firstOrNull?.level ?? 0).toDouble();

  static String _word(int l) => switch (l) {
        0 => 'No pain',
        <= 3 => 'Mild',
        <= 6 => 'Moderate',
        <= 8 => 'Strong',
        _ => 'Worst',
      };

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final part = widget.part;
    final side = widget.side;
    final label = part.paired && side != null ? '${side.label} ${part.label.toLowerCase()}' : part.label;
    final records = widget.data.recordsFor(part, side);
    final level = _level.round();
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(label, style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            Text('Records', style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
            if (records.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text('No records for this part yet.', style: text.bodyMedium?.copyWith(color: HuxColors.mutedText)),
              ),
            for (final d in records)
              HuxListRow(
                icon: vaultIcon(d.type),
                color: vaultTypeColor(d.type),
                title: d.title,
                subtitle: vaultDate(d.date),
                onTap: () => Navigator.pop(context, _OpenRecord(d)),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => Navigator.pop(context, const _AddRecord()),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add a note or record for this part'),
              ),
            ),
            const Divider(height: 24),
            Row(
              children: [
                Expanded(child: Text('Pain today', style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700))),
                Text('$level/10 · ${_word(level)}',
                    style: text.titleSmall?.copyWith(color: level == 0 ? HuxColors.mutedText : painColor(level), fontWeight: FontWeight.w700)),
              ],
            ),
            Slider(
              value: _level,
              max: 10,
              divisions: 10,
              label: '$level',
              activeColor: level == 0 ? HuxColors.learning : painColor(level),
              onChanged: (v) => setState(() => _level = v),
            ),
            FilledButton(onPressed: () => Navigator.pop(context, _LogPain(level)), child: const Text('Save pain rating')),
            if (_history.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text('Earlier', style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              for (final p in _history.take(6))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: [
                      Expanded(child: Text(vaultDate(p.at), style: text.bodyMedium)),
                      Text('${p.level}/10', style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

// ---- figure --------------------------------------------------------------

class _BodyPainter extends CustomPainter {
  final bool front;
  final List<PainEntry> pain;
  final Map<BodyRegion, List<VaultDoc>> pinned;
  final BodyRegion? selected;
  final Color skin, outline, ink;

  _BodyPainter({
    required this.front,
    required this.pain,
    required this.pinned,
    required this.selected,
    required this.skin,
    required this.outline,
    required this.ink,
  });

  static Rect _m(Rect r) => Rect.fromLTRB(100 - r.right, r.top, 100 - r.left, r.bottom);

  /// The figure, as rounded shapes in the 100 × 200 box.
  static final List<RRect> _shapes = () {
    final halves = <(Rect, double)>[
      (const Rect.fromLTRB(23, 41, 36, 72), 6), // upper arm
      (const Rect.fromLTRB(19, 69, 31, 100), 6), // forearm
      (const Rect.fromLTRB(15, 99, 30, 118), 7), // hand
      (const Rect.fromLTRB(37, 93, 50, 134), 6), // thigh
      (const Rect.fromLTRB(38, 131, 49, 180), 5), // lower leg
      (const Rect.fromLTRB(34, 177, 49, 192), 5), // foot
    ];
    return [
      RRect.fromRectAndRadius(const Rect.fromLTRB(44.5, 29, 55.5, 41), const Radius.circular(4)), // neck
      RRect.fromRectAndRadius(const Rect.fromLTRB(31, 37, 69, 50), const Radius.circular(12)), // shoulders
      RRect.fromRectAndRadius(const Rect.fromLTRB(35, 40, 65, 86), const Radius.circular(11)), // torso
      RRect.fromRectAndRadius(const Rect.fromLTRB(35.5, 78, 64.5, 99), const Radius.circular(9)), // hips
      for (final (r, rad) in halves) ...[
        RRect.fromRectAndRadius(r, Radius.circular(rad)),
        RRect.fromRectAndRadius(_m(r), Radius.circular(rad)),
      ],
    ];
  }();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / BodyMapLayout.width, size.height / BodyMapLayout.height);

    final fill = Paint()..color = skin;
    final line = Paint()
      ..color = outline
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.6;
    for (final s in _shapes) {
      canvas.drawRRect(s, fill);
    }
    const head = Rect.fromLTRB(38, 4, 62, 33);
    canvas.drawOval(head, fill);
    for (final s in _shapes) {
      canvas.drawRRect(s, line);
    }
    canvas.drawOval(head, line);

    // Light guides so the view reads at a glance.
    final guide = Paint()
      ..color = outline
      ..strokeWidth = 0.5
      ..style = PaintingStyle.stroke;
    if (front) {
      canvas.drawLine(const Offset(44, 15), const Offset(48, 15), guide);
      canvas.drawLine(const Offset(52, 15), const Offset(56, 15), guide);
      canvas.drawArc(const Rect.fromLTRB(46, 23, 54, 28), 0.3, 2.5, false, guide);
    } else {
      canvas.drawLine(const Offset(50, 41), const Offset(50, 84), guide);
    }

    // Pain shading.
    for (final p in pain) {
      if (p.level <= 0) continue;
      final r = BodyMapLayout.find(p.part, p.side, front: front);
      if (r == null) continue;
      final paint = Paint()..color = painColor(p.level).withValues(alpha: 0.25 + p.level * 0.04);
      _region(canvas, r, paint);
    }

    // Selected part.
    final sel = selected;
    if (sel != null && sel.front == front) {
      _region(
        canvas,
        sel,
        Paint()
          ..color = ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
    }

    // Record pins with a count.
    for (final e in pinned.entries) {
      final c = e.key.center;
      final color = vaultTypeColor(e.value.first.type);
      canvas.drawCircle(c, 4.2, Paint()..color = Colors.white);
      canvas.drawCircle(c, 3.4, Paint()..color = color);
      if (e.value.length > 1) {
        final tp = TextPainter(
          text: TextSpan(
            text: '${e.value.length}',
            style: const TextStyle(fontSize: 4.2, fontWeight: FontWeight.w800, color: Colors.white),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
      }
    }
    canvas.restore();
  }

  void _region(Canvas canvas, BodyRegion r, Paint paint) {
    if (r.oval) {
      canvas.drawOval(r.rect, paint);
    } else {
      canvas.drawRRect(RRect.fromRectAndRadius(r.rect, const Radius.circular(4)), paint);
    }
  }

  @override
  bool shouldRepaint(_BodyPainter old) =>
      old.front != front || old.pain != pain || old.pinned != pinned || old.selected != selected || old.skin != skin;
}
