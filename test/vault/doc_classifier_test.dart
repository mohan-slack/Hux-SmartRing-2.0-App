/// Type, date, body part and the doctor's own words, by rules on the phone.
import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/vault/doc_classifier.dart';
import 'package:hux_app/core/vault/ocr_layout.dart';
import 'package:hux_app/core/vault/vault_models.dart';

void main() {
  test('guesses the document type', () {
    expect(DocClassifier.guess('Rx\nTab Pan 40 1-0-0\nCap Becosules 0-1-0 x 10 days after food'), VaultDocType.prescription);
    expect(DocClassifier.guess('Test Name   Result   Unit   Biological Ref. Interval\nHaemoglobin   13.5   g/dL   13 - 17'),
        VaultDocType.lab);
    expect(DocClassifier.guess('X-RAY NASAL BONE LATERAL VIEW\nIMPRESSION: Fracture of nasal bone.'), VaultDocType.imaging);
    expect(DocClassifier.guess('hello world'), VaultDocType.other);
  });

  test('body part and side, any part of the body', () {
    expect(DocClassifier.bodyPart('X-RAY NASAL BONE LATERAL VIEW'), (BodyPart.nose, null));
    expect(DocClassifier.bodyPart('X-ray LEFT knee AP and lateral views'), (BodyPart.knee, BodySide.left));
    expect(DocClassifier.bodyPart('MRI LS spine'), (BodyPart.lowerBack, null));
    expect(DocClassifier.bodyPart('X-ray chest PA view'), (BodyPart.chest, null));
    expect(DocClassifier.bodyPart('Rt wrist scaphoid view'), (BodyPart.wrist, BodySide.right));
    expect(DocClassifier.modality('NCCT brain'), 'CT');
  });

  test('document date: labelled first, never a birth date', () {
    final now = DateTime(2026, 11, 17);
    expect(DocClassifier.date('Reported on: 12/11/2026', now: now), DateTime(2026, 11, 12));
    expect(DocClassifier.date('DOB: 01/02/1980\nDate: 05-11-2026', now: now), DateTime(2026, 11, 5));
    expect(DocClassifier.date('Date: 3rd Nov 2026', now: now), DateTime(2026, 11, 3));
    expect(DocClassifier.date('Date: 05/11/2030', now: now), isNull);
  });

  test('follow-up', () {
    expect(DocClassifier.followUp('Review after 2 weeks', from: DateTime(2026, 11, 10)), DateTime(2026, 11, 24));
    expect(DocClassifier.followUp('no plan', from: DateTime(2026, 11, 10)), isNull);
  });

  test("the doctor's impression, without the signature", () {
    const report = 'FINDINGS: The nasal bone shows a linear lucency.\n'
        'IMPRESSION: Undisplaced fracture of nasal bone.\n'
        'Dr. A Rao, Radiologist';
    expect(DocClassifier.findings(report), 'Undisplaced fracture of nasal bone.');
  });

  test('table columns are joined back into rows', () {
    final rows = OcrLayout.rows(const [
      OcrLine('WBC', left: 10, top: 140, right: 60, bottom: 160),
      OcrLine('13.5', left: 200, top: 102, right: 240, bottom: 121),
      OcrLine('Haemoglobin', left: 10, top: 100, right: 120, bottom: 120),
      OcrLine('7200', left: 200, top: 141, right: 240, bottom: 160),
      OcrLine('g/dL', left: 300, top: 101, right: 340, bottom: 119),
    ]);
    expect(rows, 'Haemoglobin   13.5   g/dL\nWBC   7200');
  });
}
