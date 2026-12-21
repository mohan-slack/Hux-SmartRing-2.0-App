/// "Your day": one day in order, with a strip to step back a week.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/journal/journal.dart';
import '../../core/timeline/day_timeline.dart';
import '../../core/timeline/timeline_loader.dart';
import '../../theme/hux_tokens.dart';
import '../../widgets/hux/hux_kit.dart';

class TimelineScreen extends StatefulWidget {
  final TimelineLoader loader;

  const TimelineScreen({super.key, required this.loader});

  @override
  State<TimelineScreen> createState() => _TimelineScreenState();
}

class _TimelineScreenState extends State<TimelineScreen> {
  static const _days = 7;
  static const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  int _ago = 0;
  DayTimeline? _day;

  DateTime get _today {
    final t = widget.loader.now().toLocal();
    return DateTime(t.year, t.month, t.day);
  }

  DateTime _dayFor(int ago) => DateTime(_today.year, _today.month, _today.day - ago);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final day = await widget.loader.load(_dayFor(_ago));
    if (mounted) setState(() => _day = day);
  }

  String _chip(int ago) {
    if (ago == 0) return 'Today';
    if (ago == 1) return 'Yesterday';
    final d = _dayFor(ago);
    return '${_weekdays[d.weekday - 1]} ${d.day}';
  }

  static IconData _icon(TimelineKind k) => switch (k) {
        TimelineKind.sleep => Icons.bedtime_rounded,
        TimelineKind.meal => Icons.restaurant_rounded,
        TimelineKind.gym => Icons.fitness_center_rounded,
        TimelineKind.workout => Icons.directions_run_rounded,
      };

  Future<void> _add(JournalTag tag) async {
    await widget.loader.addTag(_dayFor(_ago), tag);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final day = _day;
    return Scaffold(
      appBar: AppBar(title: const Text('Your day')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(HuxSpacing.lg, HuxSpacing.sm, HuxSpacing.lg, HuxSpacing.xxl),
        children: [
          SizedBox(
            height: 44,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _days,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, i) => ChoiceChip(
                label: Text(_chip(i)),
                selected: _ago == i,
                onSelected: (_) {
                  setState(() {
                    _ago = i;
                    _day = null;
                  });
                  _load();
                },
              ),
            ),
          ),
          const SizedBox(height: HuxSpacing.md),
          if (day == null)
            const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
          else if (day.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 32),
              child: Text('Nothing logged on this day yet. Meals, workouts and journal tags show up here.',
                  style: TextStyle(fontSize: 15, color: huxMuted)),
            )
          else ...[
            for (final e in day.events)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 74,
                      child: Text(LifestyleTimeline.clock(e.at),
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: huxMuted)),
                    ),
                    Icon(_icon(e.kind), size: 20, color: huxInk),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(e.title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: huxInk)),
                          Text(e.detail, style: TextStyle(fontSize: 13, color: huxMuted)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            if (day.walkPlanDone || day.waterGlasses > 0) ...[
              const SizedBox(height: 4),
              Text('Also', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: huxInk)),
              if (day.walkPlanDone) Text('A guided walk session', style: TextStyle(fontSize: 14, color: huxInk)),
              if (day.waterGlasses > 0)
                Text('${day.waterGlasses} glass${day.waterGlasses == 1 ? '' : 'es'} of water',
                    style: TextStyle(fontSize: 14, color: huxInk)),
            ],
            if (day.tags.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text('Journal', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: huxInk)),
              const SizedBox(height: 6),
              Wrap(spacing: 8, runSpacing: 8, children: [for (final t in day.tags) Chip(label: Text(t.label))]),
            ],
            if (day.suggested.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text('From your logs', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: huxInk)),
              Text('Add to the journal so habit insights can use them.',
                  style: TextStyle(fontSize: 13, color: huxMuted)),
              const SizedBox(height: 6),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final t in day.suggested)
                  ActionChip(avatar: const Icon(Icons.add_rounded, size: 18), label: Text(t.label), onPressed: () => _add(t)),
              ]),
            ],
          ],
        ],
      ),
    );
  }
}
