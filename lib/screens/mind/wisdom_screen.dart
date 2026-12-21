/// Daily Wisdom: today's verse of the Bhagavad Gita (Devanagari, IAST and
/// a plain meaning), HUX's suggestion for the day shown apart from the
/// verse, an "I lived it" tick, and "How are you feeling?".
library;

import 'package:material_ui/material_ui.dart';

import '../../core/mind/daily_wisdom.dart';
import '../../core/mind/gita_verses.dart';
import '../../theme/hux_tokens.dart';
import '../../widgets/hux/hux_kit.dart';

class WisdomScreen extends StatefulWidget {
  final WisdomLog log;

  /// Low Charge or a short night: a gentler verse.
  final bool lowDay;
  final Future<void> Function() onBreathe;
  final Future<void> Function() onPlans;
  final Future<void> Function() onWindDown;

  /// For tests; null = the phone's clock.
  final DateTime Function()? now;

  const WisdomScreen({
    super.key,
    required this.log,
    required this.onBreathe,
    required this.onPlans,
    required this.onWindDown,
    this.lowDay = false,
    this.now,
  });

  @override
  State<WisdomScreen> createState() => _WisdomScreenState();
}

class _WisdomScreenState extends State<WisdomScreen> {
  late final DateTime _today = (widget.now ?? DateTime.now)();
  late final GitaVerse _verse = DailyWisdom.forDay(_today, lowDay: widget.lowDay);
  bool _lived = false;
  int _week = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final lived = await widget.log.livedOn(_today);
    final week = await widget.log.livedCount(_today);
    if (mounted) {
      setState(() {
        _lived = lived;
        _week = week;
      });
    }
  }

  Future<void> _setLived(bool v) async {
    await widget.log.setLived(_today, _verse, v);
    await _load();
  }

  Future<void> _go(WisdomLink link) => switch (link) {
        WisdomLink.breathing => widget.onBreathe(),
        WisdomLink.plans => widget.onPlans(),
        WisdomLink.bedtime => widget.onWindDown(),
        WisdomLink.none => Future<void>.value(),
      };

  static String _button(WisdomLink link) => switch (link) {
        WisdomLink.breathing => 'Breathe 2 minutes',
        WisdomLink.plans => "Today's session",
        WisdomLink.bedtime => 'Wind-down',
        WisdomLink.none => '',
      };

  Future<void> _feeling(Feeling f) async {
    final v = DailyWisdom.forFeeling(f);
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(HuxSpacing.lg, 0, HuxSpacing.lg, HuxSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(f.label, style: huxDisplay(22)),
              const SizedBox(height: 12),
              _VerseCard(verse: v),
              const SizedBox(height: 16),
              Text('Then, from HUX', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: huxInk)),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: FilledButton(
                      onPressed: () {
                        Navigator.pop(sheet);
                        widget.onBreathe();
                      },
                      child: const Text('Breathe 2 min'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        Navigator.pop(sheet);
                        widget.onPlans();
                      },
                      child: const Text('Go for a walk'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final v = _verse;
    return Scaffold(
      appBar: AppBar(title: const Text('Daily Wisdom')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(HuxSpacing.lg, HuxSpacing.sm, HuxSpacing.lg, HuxSpacing.xxl),
        children: [
          _VerseCard(verse: v),
          const SizedBox(height: 16),
          HuxTile(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const HuxTileLabel("Today's action"),
                const SizedBox(height: 6),
                Text(v.action, style: TextStyle(fontSize: 16, height: 1.4, color: huxInk)),
                Text("HUX's suggestion, not part of the verse.", style: TextStyle(fontSize: 12, color: huxMuted)),
                if (v.link != WisdomLink.none) ...[
                  const SizedBox(height: 10),
                  FilledButton(onPressed: () => _go(v.link), child: Text(_button(v.link))),
                ],
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _lived,
                  onChanged: (x) => _setLived(x ?? false),
                  title: const Text('I lived it today'),
                  subtitle: Text('$_week of the last 7 days', style: TextStyle(fontSize: 13, color: huxMuted)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text('How are you feeling?', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: huxInk)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [for (final f in Feeling.values) ActionChip(label: Text(f.label), onPressed: () => _feeling(f))],
          ),
          const SizedBox(height: 20),
          Text(
            'Verses are quoted from the Bhagavad Gita as they stand. The English is a plain meaning '
            'written for HUX. If you are struggling, please talk to someone you trust or a professional.',
            style: TextStyle(fontSize: 12, height: 1.4, color: huxMuted),
          ),
        ],
      ),
    );
  }
}

class _VerseCard extends StatelessWidget {
  final GitaVerse verse;
  const _VerseCard({required this.verse});

  @override
  Widget build(BuildContext context) {
    return HuxTile(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          HuxTileLabel(verse.ref),
          const SizedBox(height: 8),
          Text(verse.devanagari, style: TextStyle(fontSize: 20, height: 1.6, color: huxInk)),
          const SizedBox(height: 8),
          Text(verse.iast, style: TextStyle(fontSize: 14, height: 1.5, fontStyle: FontStyle.italic, color: huxMuted)),
          const SizedBox(height: 12),
          Text(verse.meaning, style: TextStyle(fontSize: 16, height: 1.45, color: huxInk)),
        ],
      ),
    );
  }
}
