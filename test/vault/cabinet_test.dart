/// Medicine cabinet: expiry read from a pack; reminders a month before.
import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/nudges/nudge_planner.dart';
import 'package:hux_app/core/vault/medicine_cabinet.dart';

void main() {
  test('expiry formats on Indian packs', () {
    expect(ExpiryReader.find('B.No. AB123\nMFG 09/2025\nEXP 08/2027'), DateTime(2027, 8, 31));
    expect(ExpiryReader.find('Exp. Date: AUG 2027'), DateTime(2027, 8, 31));
    expect(ExpiryReader.find("Use before AUG'27"), DateTime(2027, 8, 31));
    expect(ExpiryReader.find('EXP.31.08.2027'), DateTime(2027, 8, 31));
    expect(ExpiryReader.find('Best before 03-28'), DateTime(2028, 3, 31));
    expect(ExpiryReader.find('Mfd: 02/2026  Exp: 01/2028'), DateTime(2028, 1, 31));
  });

  test('no label: latest date that is not the manufacturing date', () {
    expect(ExpiryReader.find('Mfg. Date 05/2025\n04/2027'), DateTime(2027, 4, 30));
    expect(ExpiryReader.find('Dolo 650 Tablets'), isNull);
  });

  test('name from the pack', () {
    expect(ExpiryReader.name('Dolo 650\nParacetamol Tablets IP\nEXP 08/2027'), 'Dolo 650');
    expect(ExpiryReader.name('EXP 08/2027\nCough syrup'), 'Cough syrup');
  });

  test('reminders: a month before and on the day, soonest five, no names', () {
    final now = DateTime(2026, 12, 2, 9);
    final items = [
      StockItem(id: 'a', name: 'Dolo 650', expiry: DateTime(2027, 1, 31), addedAt: now),
      StockItem(id: 'b', name: 'Crocin', expiry: DateTime(2026, 12, 10), addedAt: now), // month-before already passed
    ];
    final plan = CabinetReminders.plan(items, now);
    expect(plan.map((o) => o.at), [DateTime(2026, 12, 10, 10), DateTime(2027, 1, 1, 10), DateTime(2027, 1, 31, 10)]);
    expect(plan.map((o) => o.id), [1830, 1831, 1832]);
    for (final o in plan) {
      expect('${o.title} ${o.body}', isNot(contains('Dolo')));
    }
    expect(items[1].daysLeft(now), 8);
    expect(NudgeIds.cabinetBase, CabinetReminders.firstId);
  });
}
