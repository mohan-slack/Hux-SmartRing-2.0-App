/// Lab report rows, the range always from the report itself.
import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/vault/lab_parser.dart';
import 'package:hux_app/core/vault/vault_models.dart';

void main() {
  test('value, unit and range', () {
    final v = LabParser.parseLine('Haemoglobin   13.5   g/dL   13.0 - 17.0')!;
    expect(v.test, 'Haemoglobin');
    expect(v.value, 13.5);
    expect(v.unit, 'g/dL');
    expect(v.low, 13.0);
    expect(v.high, 17.0);
    expect(v.flag, LabFlag.normal);
    expect(v.needsCheck, isFalse);
  });

  test('HbA1c is not read as haemoglobin; above range', () {
    final v = LabParser.parseLine('HbA1c 7.2 % 4.0-5.6')!;
    expect(v.test, 'HbA1c');
    expect(v.unit, '%');
    expect(v.flag, LabFlag.high);
  });

  test('Indian digit grouping', () {
    final v = LabParser.parseLine('Platelet Count 2,50,000 /cumm 1,50,000 - 4,50,000')!;
    expect(v.test, 'Platelet count');
    expect(v.value, 250000);
    expect(v.low, 150000);
    expect(v.high, 450000);
  });

  test('method in brackets is skipped', () {
    final v = LabParser.parseLine('Vitamin D (25-OH) 18.4 ng/mL 30 - 100')!;
    expect(v.test, 'Vitamin D');
    expect(v.value, 18.4);
    expect(v.flag, LabFlag.low);
  });

  test('"Cholesterol - HDL" is HDL, with a lower limit only', () {
    final v = LabParser.parseLine('Cholesterol - HDL 45 mg/dL > 40')!;
    expect(v.test, 'HDL cholesterol');
    expect(v.low, 40);
    expect(v.high, isNull);
    expect(v.flag, LabFlag.normal);
  });

  test('a value shown as "< 0.5" is kept but must be checked', () {
    final v = LabParser.parseLine('CRP < 0.5 mg/L < 6')!;
    expect(v.test, 'CRP');
    expect(v.value, 0.5);
    expect(v.high, 6);
    expect(v.needsCheck, isTrue);
  });

  test('unknown test needs a unit and a range, and is flagged', () {
    final v = LabParser.parseLine('Homocysteine 12.1 µmol/L 5 - 15')!;
    expect(v.test, 'Homocysteine');
    expect(v.needsCheck, isTrue);
    expect(LabParser.parseLine('Sample collected on 12/11/2026'), isNull);
    expect(LabParser.parseLine('Page 1 of 2'), isNull);
    expect(LabParser.parseLine('Test Name Result Unit Reference Range'), isNull);
  });

  test('ratios are not the test itself', () {
    expect(LabParser.parseLine('SGOT/SGPT Ratio 1.2'), isNull);
  });

  test('no range on the report: HUX does not invent one', () {
    final v = LabParser.parseLine('TSH 3.1 µIU/mL')!;
    expect(v.flag, LabFlag.unknown);
    expect(v.rangeLabel, isNull);
  });

  test('whole report, duplicates dropped', () {
    final values = LabParser.parse('Haemoglobin 12.1 g/dL 13 - 17\nTSH 3.1 µIU/mL 0.4 - 4.0\nHaemoglobin 12.1 g/dL 13 - 17');
    expect(values.map((v) => v.test), ['Haemoglobin', 'TSH']);
    expect(values.first.flag, LabFlag.low);
  });
}
