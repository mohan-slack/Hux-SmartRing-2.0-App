/// "Reminder check": how many reminders HUX has set, against the phone's
/// limit, and whether any had to be left out (medicines first).
library;

import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../core/nudges/battery_guide.dart';
import '../core/nudges/notification_budget.dart';
import '../core/nudges/notifier.dart';
import '../core/nudges/nudge_planner.dart';
import '../core/storage/health_store.dart';
import '../theme/hux_tokens.dart';
import '../widgets/hux/hux_kit.dart';

class ReminderHealthScreen extends StatefulWidget {
  final HealthStore store;

  /// The phone's notification system; null in widget tests.
  final LocalNotifier? notifier;
  const ReminderHealthScreen({super.key, required this.store, this.notifier});

  @override
  State<ReminderHealthScreen> createState() => _ReminderHealthScreenState();
}

class _ReminderHealthScreenState extends State<ReminderHealthScreen> {
  ReminderHealth? _h;

  /// Android: "Alarms & reminders" allowed (medicines on the minute).
  bool? _onTime;

  /// Android: phone maker, and whether battery optimisation is off for HUX.
  (PhoneMaker, bool)? _battery;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final h = await BudgetNotifier.healthIn(widget.store);
    final onTime = Platform.isAndroid ? await widget.notifier?.canDeliverOnTime() : null;
    final battery = widget.notifier == null ? null : await BatteryGuide.check();
    if (mounted) {
      setState(() {
        _h = h;
        _onTime = onTime;
        _battery = battery;
      });
    }
  }

  Future<void> _allowOnTime() async {
    final ok = await widget.notifier?.requestOnTime();
    if (mounted) setState(() => _onTime = ok);
  }

  /// A real reminder in 10 seconds, through the same channel as medicines.
  Future<void> _test() async {
    final n = widget.notifier;
    if (n == null) return;
    await n.requestPermission();
    await n.scheduleOnce(
      id: NudgeIds.testReminder,
      at: DateTime.now().add(const Duration(seconds: 10)),
      title: 'HUX test reminder',
      body: 'Reminders are reaching you. You can close this.',
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('A test reminder will arrive in 10 seconds. Lock the phone to check it shows on the lock screen.'),
    ));
  }

  Future<void> _clear() async {
    await BudgetNotifier.clearDroppedIn(widget.store);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final h = _h;
    return Scaffold(
      appBar: AppBar(title: const Text('Reminder check')),
      body: h == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(HuxSpacing.lg, HuxSpacing.sm, HuxSpacing.lg, HuxSpacing.xxl),
              children: [
                HuxTile(
                  child: Row(
                    children: [
                      Icon(h.ok ? Icons.check_circle_rounded : Icons.error_outline_rounded,
                          color: h.ok ? HuxColors.recharged : HuxColors.stretched, size: 28),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          h.ok ? 'All your reminders are set.' : 'Some reminders could not be set.',
                          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: huxInk),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  '${h.pending} of ${BudgetNotifier.maxPending} reminder slots in use.'
                  '${Platform.isIOS ? ' iPhone allows 64 per app.' : ''}',
                  style: TextStyle(fontSize: 15, color: huxInk),
                ),
                if (!h.ok) ...[
                  const SizedBox(height: 12),
                  if (h.droppedMedicines > 0)
                    Text(
                      '${h.droppedMedicines} medicine reminder${h.droppedMedicines == 1 ? '' : 's'} '
                      'far in the future had to wait. HUX sets them as their day comes closer — open HUX once a day.',
                      style: TextStyle(fontSize: 15, height: 1.4, color: huxInk),
                    ),
                  if (h.droppedOther > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        '${h.droppedOther} other nudge${h.droppedOther == 1 ? '' : 's'} (walks, tips) left out to make room for medicines.',
                        style: TextStyle(fontSize: 15, height: 1.4, color: huxInk),
                      ),
                    ),
                  const SizedBox(height: 8),
                  Text(
                    'To free up room: fewer daily nudges, or end medicine courses that are finished in Health Records.',
                    style: TextStyle(fontSize: 13, height: 1.35, color: huxMuted),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(onPressed: _clear, child: const Text('Got it')),
                ],
                if (_onTime == false) ...[
                  const SizedBox(height: 16),
                  HuxTile(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Medicine reminders may arrive late',
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: huxInk)),
                        const SizedBox(height: 4),
                        Text(
                          'Android needs "Alarms & reminders" switched on for HUX to remind you on the minute. '
                          'Without it, the phone can hold reminders back to save battery.',
                          style: TextStyle(fontSize: 14, height: 1.4, color: huxMuted),
                        ),
                        const SizedBox(height: 8),
                        FilledButton(onPressed: _allowOnTime, child: const Text('Allow on-time reminders')),
                      ],
                    ),
                  ),
                ],
                if (_battery case (final maker, final free)) ...[
                  const SizedBox(height: 16),
                  HuxTile(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          free ? 'Battery saver: HUX is allowed to run' : 'Battery saver may stop your reminders',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: huxInk),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'On ${BatteryGuide.brandName(maker)} phones, also check these (names can differ a little by version):',
                          style: TextStyle(fontSize: 14, height: 1.4, color: huxMuted),
                        ),
                        const SizedBox(height: 6),
                        for (final (i, step) in BatteryGuide.steps(maker).indexed)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text('${i + 1}. $step', style: TextStyle(fontSize: 14, height: 1.4, color: huxInk)),
                          ),
                        if (!free) ...[
                          const SizedBox(height: 6),
                          FilledButton(
                            onPressed: () async {
                              await BatteryGuide.openSettings();
                              await _load();
                            },
                            child: const Text('Open battery settings'),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                if (widget.notifier != null) ...[
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    onPressed: _test,
                    icon: const Icon(Icons.notifications_active_outlined),
                    label: const Text('Send a test reminder'),
                  ),
                ],
                const SizedBox(height: 16),
                Text(
                  Platform.isIOS
                      ? 'Not getting any reminders? Settings → Notifications → HUX → Allow Notifications.'
                      : 'Not getting any reminders? Settings → Apps → HUX → Notifications → allow, and make sure '
                          'the Medicines channel is on.',
                  style: TextStyle(fontSize: 13, height: 1.35, color: huxMuted),
                ),
              ],
            ),
    );
  }
}
