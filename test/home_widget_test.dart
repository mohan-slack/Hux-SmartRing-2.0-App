/// Home-screen widget snapshot: Charge and today's session only.
import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/home/home_widget_bridge.dart';
import 'package:hux_app/core/meaning/hux_charge.dart';
import 'package:hux_app/core/plans/today_verdict.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final now = DateTime.utc(2026, 12, 15, 8);

  test('Charge, headline and session; light days say so', () {
    const charge = HuxCharge(value: 38, morningCharge: 38, level: ChargeLevel.low, label: '');
    const verdict = TodayVerdict('Go easy today', 'Charge 38.',
        TodaySession(TodayKind.gym, 'Full body B', 'Lighter today', light: true));
    final s = WidgetSnapshot.from(charge: charge, verdict: verdict, now: now);
    expect(s.toJson(), {
      'charge': '38',
      'headline': 'Go easy today',
      'session': 'Full body B · Light',
      'demo': false,
      'at': '2026-12-15T08:00:00.000Z',
    });
  });

  test('no Charge yet shows a dash; nothing beyond these five fields is ever sent', () {
    const verdict = TodayVerdict('Today', '', TodaySession(TodayKind.startSomething, 'Pick a plan', ''));
    final s = WidgetSnapshot.from(verdict: verdict, demo: true, now: now);
    expect(s.charge, '—');
    expect(s.session, 'Pick a plan');
    expect(s.toJson().keys, ['charge', 'headline', 'session', 'demo', 'at']);
  });

  test('publishing without a widget never throws', () async {
    const verdict = TodayVerdict('Today', '', TodaySession(TodayKind.done, 'Done', ''));
    await HomeWidgetBridge.publish(WidgetSnapshot.from(verdict: verdict, now: now));
  });
}
