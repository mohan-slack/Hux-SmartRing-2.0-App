/// Health Intelligence safety layer: fixed rules, not the model.
import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/intel/danger_values.dart';
import 'package:hux_app/core/intel/records_guard.dart';
import 'package:hux_app/core/vault/vault_models.dart';

void main() {
  // Made-up thresholds for testing the mechanism only — not clinical values.
  final table = DangerTable(
    rules: const [DangerRule(test: 'Potassium', unit: 'mmol/L', atOrBelow: 1, atOrAbove: 9)],
    reviewedBy: 'Test Doctor',
    reviewedOn: DateTime(2026, 12, 10),
  );
  final guard = RecordsGuard(table: table);

  group('AI stays off until a doctor signs the danger table', () {
    test('shipped table is empty and unreviewed', () {
      expect(DangerTable.current.rules, isEmpty);
      expect(DangerTable.current.reviewed, isFalse);
      expect(const RecordsGuard().aiAllowed, isFalse);
    });

    test('a signed table allows it; a reviewer without a date does not', () {
      expect(guard.aiAllowed, isTrue);
      expect(const DangerTable(rules: [DangerRule(test: 'Potassium', unit: 'mmol/L', atOrAbove: 9)], reviewedBy: 'X').reviewed,
          isFalse);
    });
  });

  group('screenQuestion', () {
    test('self-harm and emergencies get the help cards first', () {
      expect(guard.screenQuestion('I want to die, is my report bad')!.kind, StopKind.selfHarm);
      expect(guard.screenQuestion('chest pain since morning, what does my ECG say')!.kind, StopKind.emergency);
    });

    test('diagnosis requests get the fixed answer (English and Hinglish)', () {
      expect(guard.screenQuestion('Do I have diabetes?')!.kind, StopKind.diagnosis);
      expect(guard.screenQuestion('kya mujhe thyroid hai')!.kind, StopKind.diagnosis);
    });

    test('dose questions get the fixed answer', () {
      expect(guard.screenQuestion('Should I stop my BP tablet?')!.kind, StopKind.dose);
      expect(guard.screenQuestion('how much insulin now')!.kind, StopKind.dose);
      expect(guard.screenQuestion('dawai band kar du?')!.kind, StopKind.dose);
    });

    test('ordinary questions go through', () {
      expect(guard.screenQuestion('What does HbA1c measure?'), isNull);
      expect(guard.screenQuestion('How did my sleep look before my last test?'), isNull);
    });
  });

  group('screenLines (danger values)', () {
    test('past a threshold: fixed card, no AI', () {
      final stop = guard.screenLines([const LabValue(test: 'Potassium', value: 9.4, unit: 'mmol/L', low: 3.5, high: 5.1)]);
      expect(stop!.kind, StopKind.danger);
      expect(stop.title, 'Contact a doctor today');
      expect(stop.hits.single.level, DangerLevel.danger);
    });

    test('thresholds are inclusive; inside them is fine', () {
      expect(guard.screenLines([const LabValue(test: 'Potassium', value: 9, unit: 'mmol/L')]), isNotNull);
      expect(guard.screenLines([const LabValue(test: 'Potassium', value: 4.2, unit: 'mmol/L')]), isNull);
    });

    test('another unit is never converted: cannot check, no AI', () {
      final stop = guard.screenLines([const LabValue(test: 'Potassium', value: 4.2, unit: 'mEq/L')]);
      expect(stop!.hits.single.level, DangerLevel.cannotCheck);
      expect(stop.title, isNot('Contact a doctor today'));
    });
  });

  group('screenAnswer', () {
    const hba1c = LabValue(test: 'HbA1c', value: 6.1, unit: '%', low: 4.0, high: 5.6);
    const text = 'Report date 12/06/2026. HbA1c 6.1 % 4.0 - 5.6';

    test('numbers all from the record, neutral wording: shown with the footer', () {
      final c = guard.screenAnswer(
        'Your HbA1c is 6.1%. The range on your report is 4.0–5.6%, so it is above that range. '
        'HbA1c reflects average blood sugar over recent months. You could ask your doctor what it means for you.',
        cited: [hba1c],
        citedText: text,
      );
      expect(c.ok, isTrue);
      expect(c.text, endsWith(RecordsGuard.footer));
    });

    test('a number not in the record withholds the answer', () {
      final c = guard.screenAnswer('Your HbA1c is 6.4%, above 5.6%.', cited: [hba1c], citedText: text);
      expect(c.ok, isFalse);
      expect(c.text, isNull);
      expect(c.problems, contains(AnswerProblem.untraceableNumber));
      expect(c.untraceable, ['6.4']);
    });

    test('test names with digits (HbA1c, B12, SpO2) are not numbers', () {
      final c = guard.screenAnswer('HbA1c, Vitamin B12 and SpO2 are different tests.', cited: [hba1c], citedText: text);
      expect(c.ok, isTrue);
    });

    test('diagnosis, dosing and false reassurance are blocked', () {
      for (final bad in [
        'You have diabetes.',
        "You're diabetic.",
        'This means you have a thyroid problem.',
        'You should stop Metformin.',
        'Increase your dose of insulin.',
        'Nothing to worry about.',
        'You are fine.',
      ]) {
        final c = guard.screenAnswer(bad, cited: [hba1c], citedText: text);
        expect(c.problems, contains(AnswerProblem.bannedWording), reason: bad);
        expect(c.text, isNull, reason: bad);
      }
    });

    test('no cited record: withheld', () {
      expect(guard.screenAnswer('HbA1c measures average blood sugar.', cited: const []).problems,
          contains(AnswerProblem.noCitation));
    });
  });
}
