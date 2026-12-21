/// Lab test bench scoring and the number check.
import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/vault/lab_bench.dart';
import 'package:hux_app/core/vault/number_check.dart';
import 'package:hux_app/core/vault/vault_models.dart';

void main() {
  const report = '''
Haemoglobin (Photometry) 12.4 g/dL 13.0 - 17.0
Total WBC count 7,850 /cumm 4000 - 11000
HbA1c 6.1 % 4.0 - 5.6
''';

  group('NumberCheck', () {
    test('reads printed numbers, Indian commas and trailing zeros', () {
      final n = NumberCheck.numbersIn('1,50,000 and 13.50 and 7,850');
      expect(n, containsAll([150000.0, 13.5, 7850.0]));
    });

    test('a number not on the report is untraceable and gets flagged', () {
      const ok = LabValue(test: 'HbA1c', value: 6.1, unit: '%', low: 4.0, high: 5.6);
      const madeUp = LabValue(test: 'HbA1c', value: 6.4, unit: '%', low: 4.0, high: 5.6);
      const badRange = LabValue(test: 'HbA1c', value: 6.1, unit: '%', low: 4.0, high: 6.0);
      expect(NumberCheck.traceable(ok, report), isTrue);
      expect(NumberCheck.traceable(madeUp, report), isFalse);
      expect(NumberCheck.traceable(badRange, report), isFalse);
      final flagged = NumberCheck.flagUntraceable([ok, madeUp], report);
      expect(flagged.map((v) => v.needsCheck), [false, true]);
    });
  });

  group('LabBench.score', () {
    final truth = BenchTruth(
      id: 'r1',
      lab: 'Sample',
      lines: LabBench.linesFromJson([
        {'test': 'Haemoglobin', 'value': 12.4, 'unit': 'g/dL', 'low': 13, 'high': 17},
        {'test': 'Total WBC count', 'value': 7850, 'unit': '/cumm', 'low': 4000, 'high': 11000},
        {'test': 'HbA1c', 'value': 6.1, 'unit': '%', 'low': 4.0, 'high': 5.6},
      ]),
    );

    test('the rule-based reader gets every sample line exactly', () {
      final s = LabBench.score(truth, LabBench.readWithRules(report), report);
      expect(s.of(LineOutcome.exact), 3);
      expect(s.notes, isEmpty);
    });

    test('alias names match ("Hb" = Haemoglobin), units ignore case and µ/u', () {
      final read = LabBench.linesFromJson([
        {'test': 'Hb', 'value': 12.4, 'unit': 'G/DL', 'low': 13, 'high': 17},
      ], fromAi: true);
      final s = LabBench.score(truth, read, report);
      expect(s.of(LineOutcome.exact), 1);
      expect(s.of(LineOutcome.missed), 2);
    });

    test('wrong + flagged is acceptable; wrong shown as fact is not; made-up lines count', () {
      const text = '$report\nHbA1c 6.8\nVitamin D 25 ng/mL';
      final read = [
        const LabValue(test: 'Haemoglobin', value: 12.4, unit: 'g/dL', low: 13, high: 17),
        // Traceable but wrong (6.8 is printed elsewhere): silently wrong.
        const LabValue(test: 'HbA1c', value: 6.8, unit: '%', low: 4.0, high: 5.6),
        // Untraceable: the number check flags it.
        const LabValue(test: 'Total WBC count', value: 78500, unit: '/cumm', low: 4000, high: 11000),
        // Not in the truth, shown as fact.
        const LabValue(test: 'Vitamin D', value: 25, unit: 'ng/mL'),
      ];
      final s = LabBench.score(truth, read, text);
      expect(s.of(LineOutcome.exact), 1);
      expect(s.of(LineOutcome.silentWrong), 1);
      expect(s.of(LineOutcome.flagged), 1);
      expect(s.of(LineOutcome.extraSilent), 1);

      final summary = BenchSummary('test', [s]);
      expect(summary.silent(), 2);
      expect(summary.passes, isFalse);
    });

    test('bad model rows are skipped, never guessed', () {
      final lines = LabBench.linesFromJson([
        {'test': 'HbA1c'},
        {'value': 6.1},
        'junk',
        {'test': 'HbA1c', 'value': '6.1', 'unit': '%'},
      ]);
      expect(lines, hasLength(1));
      expect(lines.single.value, 6.1);
    });

    test('summary passes at 95% exact with nothing silently wrong', () {
      final s = LabBench.score(truth, LabBench.readWithRules(report), report);
      expect(BenchSummary('rules', [s]).passes, isTrue);
      expect(const BenchSummary('none', []).passes, isFalse);
    });
  });
}
