/// Morning briefing: one opt-in daily notification that brings people
/// back to see today's charge, plan and step goal.
library;

import 'package:material_ui/material_ui.dart';

import '../core/nudges/nudge_planner.dart';
import '../core/nudges/nudge_service.dart';
import '../theme/hux_page.dart';
import '../theme/hux_tokens.dart';

class BriefingScreen extends StatefulWidget {
  final NudgeService nudges;

  /// iPhone only: "As soon as last night arrives" (HealthKit background
  /// delivery). Null hides the option.
  final Future<bool> Function()? arrivalNote;
  final Future<bool> Function(bool on)? setArrivalNote;

  const BriefingScreen({super.key, required this.nudges, this.arrivalNote, this.setArrivalNote});

  @override
  State<BriefingScreen> createState() => _BriefingScreenState();
}

class _BriefingScreenState extends State<BriefingScreen> {
  BriefingSettings? _s;
  bool _saving = false;
  bool _denied = false;
  bool _arrival = false;

  @override
  void initState() {
    super.initState();
    widget.arrivalNote?.call().then((on) {
      if (mounted) setState(() => _arrival = on);
    });
    widget.nudges
        .briefingSettings()
        .catchError((Object _) => BriefingSettings.defaults)
        .then((s) {
      if (mounted) setState(() => _s = s);
    });
  }

  /// The two are one or the other: a fixed time, or when the night lands.
  Future<void> _setArrival(BriefingSettings s, bool on) async {
    setState(() => _saving = true);
    final now = await widget.setArrivalNote!(on);
    if (!mounted) return;
    setState(() {
      _arrival = now;
      _denied = on && !now;
      _saving = false;
    });
    if (now && s.enabled) await _save(s.copyWith(enabled: false));
  }

  Future<void> _save(BriefingSettings next) async {
    if (next.enabled && _arrival && widget.setArrivalNote != null) {
      final off = await widget.setArrivalNote!(false);
      if (mounted) setState(() => _arrival = off);
    }
    setState(() {
      _s = next;
      _saving = true;
    });
    try {
      final ok = await widget.nudges.saveBriefingSettings(next);
      final saved = await widget.nudges.briefingSettings();
      if (!mounted) return;
      setState(() {
        _s = saved;
        _denied = !ok && next.enabled;
      });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text("Couldn't update the briefing — try again.")));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _pickTime(BriefingSettings s) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: s.at.hour, minute: s.at.minute),
    );
    if (picked != null) await _save(s.copyWith(at: TimeOfDayHm(picked.hour, picked.minute)));
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final s = _s;
    const color = HuxColors.ringHabit;
    return Scaffold(
      appBar: AppBar(title: const Text('Morning briefing')),
      body: s == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(HuxSpacing.lg, HuxSpacing.sm, HuxSpacing.lg, HuxSpacing.xxl),
              children: [
                HuxHeroCard(
                  icon: Icons.wb_sunny_rounded,
                  color: color,
                  eyebrow: _arrival
                      ? 'On · when last night arrives'
                      : s.enabled
                          ? 'On · ${s.at.label}'
                          : 'Off',
                  title: 'Start each day with HUX',
                  subtitle: 'One gentle notification each morning: your charge, today\'s plan and step '
                      'goal are ready. Nothing else, and never at night.',
                ),
                const SizedBox(height: HuxSpacing.md),
                HuxCard(
                  padding: const EdgeInsets.symmetric(horizontal: HuxSpacing.md, vertical: HuxSpacing.xs),
                  child: Column(
                    children: [
                      HuxListRow(
                        icon: Icons.notifications_active_outlined,
                        color: color,
                        title: 'Send my morning briefing',
                        trailing: Switch(
                          value: s.enabled,
                          onChanged: _saving ? null : (v) => _save(s.copyWith(enabled: v)),
                        ),
                      ),
                      Divider(height: 1, color: HuxColors.hairline),
                      HuxListRow(
                        icon: Icons.schedule_rounded,
                        color: HuxColors.ringSleep,
                        title: 'Time',
                        trailing: HuxPill(label: s.at.label, color: HuxColors.ringSleep),
                        onTap: s.enabled && !_saving ? () => _pickTime(s) : null,
                      ),
                      if (widget.setArrivalNote != null) ...[
                        Divider(height: 1, color: HuxColors.hairline),
                        HuxListRow(
                          icon: Icons.bedtime_outlined,
                          color: HuxColors.ringSleep,
                          title: 'As soon as last night arrives',
                          subtitle: 'Instead of a fixed time: when your watch or ring shares the night '
                              '(4 AM to noon). Once a day, never with numbers.',
                          trailing: Switch(
                            value: _arrival,
                            onChanged: _saving ? null : (v) => _setArrival(s, v),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (_denied) ...[
                  const SizedBox(height: HuxSpacing.sm),
                  Text(
                    'Notifications are off for HUX. Turn them on in your phone\'s Settings, then try again.',
                    style: text.bodySmall?.copyWith(color: HuxColors.stretched),
                  ),
                ],
              ],
            ),
    );
  }
}
