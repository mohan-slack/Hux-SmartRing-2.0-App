/// Doctor summary: only confirmed records, nothing added; the PDF builds.
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:hux_app/core/vault/doctor_summary.dart';
import 'package:hux_app/core/vault/doctor_summary_pdf.dart';
import 'package:hux_app/core/vault/recovery.dart';
import 'package:hux_app/core/vault/vault_models.dart';
import 'package:hux_app/core/vault/vault_service.dart';

void main() {
  final now = DateTime(2026, 11, 27);
  final data = VaultData(
    docs: [
      VaultDoc(
        id: 'rx1',
        type: VaultDocType.prescription,
        title: 'Prescription',
        date: DateTime(2026, 11, 20),
        medicines: [
          Medicine(name: 'Telma 40', dose: const {DoseSlot.morning: 1}, start: DateTime(2026, 10, 1)),
          Medicine(name: 'Augmentin 625', dose: const {DoseSlot.morning: 1, DoseSlot.night: 1}, days: 5, start: DateTime(2026, 11, 10)),
          Medicine(name: 'Crocin', asNeeded: true, start: DateTime(2026, 11, 20)),
        ],
        savedAt: now,
      ),
      VaultDoc(
        id: 'lab1',
        type: VaultDocType.lab,
        title: 'Lab report',
        date: DateTime(2026, 6, 1),
        labs: const [LabValue(test: 'HbA1c', value: 6.1, unit: '%', low: 4, high: 5.6)],
        savedAt: now,
      ),
      VaultDoc(
        id: 'lab2',
        type: VaultDocType.lab,
        title: 'Lab report',
        date: DateTime(2026, 11, 1),
        labs: const [LabValue(test: 'HbA1c', value: 5.8, unit: '%', low: 4, high: 5.6)],
        savedAt: now,
      ),
      VaultDoc(
        id: 'xr1',
        type: VaultDocType.imaging,
        title: 'Nose X-ray',
        date: DateTime(2026, 11, 5),
        part: BodyPart.nose,
        findings: 'Undisplaced fracture of nasal bone.',
        followUp: DateTime(2026, 12, 5),
        savedAt: now,
      ),
    ],
    pain: [PainEntry(part: BodyPart.knee, side: BodySide.left, level: 5, at: DateTime(2026, 11, 25))],
    recovery: [
      RecoveryEntry(kind: RecoveryKind.kneeBend, side: BodySide.left, value: 90, at: DateTime(2026, 11, 1)),
      RecoveryEntry(kind: RecoveryKind.kneeBend, side: BodySide.left, value: 110, at: DateTime(2026, 11, 22)),
    ],
  );

  SummaryTable table(DoctorSummary s, String title) => s.tables.firstWhere((t) => t.title == title);

  test('medicines: current and recently finished, doses as written', () {
    final s = DoctorSummary.build(data, now: now, name: 'Mohan');
    final current = table(s, 'Current medicines');
    expect(current.rows.map((r) => r[0]), ['Telma 40', 'Crocin']);
    expect(current.rows.first[1], '1-0-0');
    expect(current.rows.first[4], 'Ongoing');
    expect(current.rows.last[1], 'Only if needed');
    expect(table(s, 'Finished in the last 30 days').rows.single[0], 'Augmentin 625');
    expect(s.name, 'Mohan');
  });

  test('labs: latest with the previous value, flagged against the report range', () {
    final s = DoctorSummary.build(data, now: now);
    final labs = table(s, 'Latest lab results');
    expect(labs.rows.single, ['HbA1c', '5.8 %', '4–5.6', 'Above', '1 Nov 2026', '6.1 % (1 Jun 2026)']);
    expect(labs.flagged, {0});
  });

  test("reports in the doctor's words, pain, recovery and follow-ups", () {
    final s = DoctorSummary.build(data, now: now);
    expect(table(s, 'Scan and visit reports').rows.single, ['5 Nov 2026', 'Nose X-ray', 'Nose and sinuses', 'Undisplaced fracture of nasal bone.']);
    expect(table(s, 'Pain in the last 30 days').rows.single, ['Left knee', '5/10', '25 Nov 2026']);
    expect(table(s, 'Recovery check-ins').rows.single.last, '+20°');
    expect(table(s, 'Upcoming follow-ups').rows.single, ['5 Dec 2026', 'Nose X-ray']);
  });

  test('sections can be left out; old results drop off with 12 months', () {
    final s = DoctorSummary.build(data, now: now, sections: {SummarySection.labs}, months: 3);
    expect(s.tables.map((t) => t.title), ['Latest lab results']);
    expect(table(s, 'Latest lab results').rows.single[5], ''); // June result is outside 3 months
    expect(DoctorSummary.build(VaultData.empty, now: now).isEmpty, isTrue);
  });

  test('PDF text stays in the built-in font', () {
    expect(DoctorSummaryPdf.clean('4–5.6 µIU/mL · ok…'), '4-5.6 uIU/mL  -  ok...');
    expect(DoctorSummaryPdf.clean('రవి'), '???');
  });

  test('Indian-script text is drawn by the phone, Latin stays text', () async {
    final asked = <String>[];
    final png = Uint8List.fromList(img.encodePng(img.Image(width: 8, height: 4)));
    Future<({Uint8List png, double width, double height})> fake(String t,
        {required double fontSize, required bool bold, required double maxWidth}) async {
      asked.add(t);
      return (png: png, width: 20.0, height: 10.0);
    }

    final bytes = await DoctorSummaryPdf.render(DoctorSummary.build(data, now: now, name: 'రవి కుమార్'), rasterize: fake);
    expect(asked, ['రవి కుమార్']);
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(DoctorSummaryPdf.needsShaping('मोहन'), isTrue);
    expect(DoctorSummaryPdf.needsShaping('4–5.6 µIU/mL'), isFalse);
  });

  test('the PDF builds', () async {
    final bytes = await DoctorSummaryPdf.render(DoctorSummary.build(data, now: now, name: 'Mohan'));
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(bytes.length, greaterThan(1000));
  });
}
