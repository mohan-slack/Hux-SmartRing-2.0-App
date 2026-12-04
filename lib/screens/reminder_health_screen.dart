/// "Reminder check": how many reminders HUX has set, against the phone's
/// limit, and whether any had to be left out (medicines first).
library;

import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../core/nudges/notification_budget.dart';
import '../core/storage/health_store.dart';
import '../theme/hux_tokens.dart';
import '../widgets/hux/hux_kit.dart';

class ReminderHealthScreen extends StatefulWidget {
  final HealthStore store;
  const ReminderHealthScreen({super.key, required this.store});

  @override
  State<ReminderHealthScreen> createState() => _ReminderHealthScreenState();
}

class _ReminderHealthScreenState extends State<ReminderHealthScreen> {
  ReminderHealth? _h;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final h = await BudgetNotifier.healthIn(widget.store);
    if (mounted) setState(() => _h = h);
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
                const SizedBox(height: 16),
                Text(
                  Platform.isIOS
                      ? 'Not getting any reminders? Settings → Notifications → HUX → Allow Notifications.'
                      : 'Not getting any reminders? Settings → Apps → HUX → Notifications, and turn off battery '
                          'saving for HUX (some phones delay reminders otherwise).',
                  style: TextStyle(fontSize: 13, height: 1.35, color: huxMuted),
                ),
              ],
            ),
    );
  }
}
