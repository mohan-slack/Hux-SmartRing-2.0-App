/// Prescriptions as Indian doctors write them.
import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/vault/rx_parser.dart';
import 'package:hux_app/core/vault/vault_models.dart';

void main() {
  final start = DateTime(2026, 11, 10);

  test('Tab. Pan 40 1-0-0 x 5 days before food', () {
    final m = RxParser.parse('Tab. Pan 40 1-0-0 x 5 days before food', start: start).single;
    expect(m.name, 'Pan 40');
    expect(m.unit, 'tablet');
    expect(m.dose, {DoseSlot.morning: 1.0});
    expect(m.food, FoodTiming.before);
    expect(m.days, 5);
    expect(m.lastDay, DateTime(2026, 11, 14));
    expect(m.needsCheck, isFalse);
    expect(m.remind, isTrue);
    expect(m.scheduleLabel, '1-0-0 · Before food · 5 days');
  });

  test('Cap Amoxycillin 500mg TDS 5d', () {
    final m = RxParser.parse('Cap Amoxycillin 500mg TDS 5d', start: start).single;
    expect(m.name, 'Amoxycillin 500mg');
    expect(m.unit, 'capsule');
    expect(m.pattern, '1-1-1');
    expect(m.days, 5);
  });

  test('BD with a count, ongoing', () {
    final m = RxParser.parse('Tab Metformin 500 mg 1 tab BD after food', start: start).single;
    expect(m.name, 'Metformin 500 mg');
    expect(m.pattern, '1-0-1');
    expect(m.food, FoodTiming.after);
    expect(m.days, isNull);
    expect(m.ongoing, isTrue);
  });

  test('syrup only if needed is never reminded', () {
    final m = RxParser.parse('Syp. Crocin 5 ml SOS', start: start).single;
    expect(m.name, 'Crocin');
    expect(m.unit, 'ml');
    expect(m.asNeeded, isTrue);
    expect(m.dose, isEmpty);
    expect(m.remind, isFalse);
    expect(m.scheduleLabel, 'Only if needed');
  });

  test('schedule on the line under the name', () {
    final m = RxParser.parse('Tab Dolo 650\n1-0-1 after food x 3 days', start: start).single;
    expect(m.name, 'Dolo 650');
    expect(m.pattern, '1-0-1');
    expect(m.food, FoodTiming.after);
    expect(m.days, 3);
  });

  test('T. prefix and a night-only dose', () {
    final m = RxParser.parse('T. Montair LC 0-0-1', start: start).single;
    expect(m.name, 'Montair LC');
    expect(m.dose, {DoseSlot.night: 1.0});
  });

  test('no Tab/Cap word: kept, but the user must check it', () {
    final m = RxParser.parse('Dolo 650 1-0-1 x 3 days', start: start).single;
    expect(m.name, 'Dolo 650');
    expect(m.needsCheck, isTrue);
  });

  test('advice, reviews and vitals are not medicines', () {
    expect(
      RxParser.parse('Adv: drink plenty of water\nReview after 1 week\nBP 130/80\nRx', start: start),
      isEmpty,
    );
  });

  test('json round trip', () {
    final m = RxParser.parse('Tab. Pan 40 1-0-0 x 5 days before food', start: start).single;
    final back = Medicine.fromJson(m.toJson());
    expect(back.name, m.name);
    expect(back.dose, m.dose);
    expect(back.food, m.food);
    expect(back.days, m.days);
    expect(back.start, m.start);
    expect(back.key, m.key);
  });
}
