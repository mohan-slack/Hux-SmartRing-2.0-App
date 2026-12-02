/// Follow-up reminders and the coach's short Vault summary.
import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/storage/sqlite_health_store.dart';
import 'package:hux_app/core/vault/vault_crypto.dart';
import 'package:hux_app/core/vault/vault_extras.dart';
import 'package:hux_app/core/vault/vault_models.dart';
import 'package:hux_app/core/vault/vault_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  final now = DateTime(2026, 11, 27, 9);

  VaultDoc doc(String id, {DateTime? followUp, VaultDocType type = VaultDocType.imaging, BodyPart? part, BodySide? side}) => VaultDoc(
        id: id,
        type: type,
        title: 'Report $id',
        date: DateTime(2026, 11, 20),
        part: part,
        side: side,
        followUp: followUp,
        savedAt: now,
      );

  test('follow-up: evening before, soonest five, nothing in the past', () {
    final plan = FollowUpReminders.plan([
      doc('a', followUp: DateTime(2026, 12, 5)),
      doc('b', followUp: DateTime(2026, 11, 27)), // today: the evening before has passed
      doc('c', followUp: DateTime(2026, 12, 1)),
      doc('d', followUp: DateTime(2026, 12, 5)), // same day as a: one reminder
    ], now);
    expect(plan.map((o) => o.at), [DateTime(2026, 11, 30, 18), DateTime(2026, 12, 4, 18)]);
    expect(plan.map((o) => o.id), [1821, 1822]);
    expect(plan.first.body, isNot(contains('Report')));
  });

  test('coach lines: short, only what was confirmed', () {
    final data = VaultData(
      docs: [
        doc('x', part: BodyPart.knee, side: BodySide.left, followUp: DateTime(2026, 12, 3)),
        VaultDoc(
          id: 'rx',
          type: VaultDocType.prescription,
          title: 'Prescription',
          date: DateTime(2026, 11, 1),
          medicines: [
            Medicine(name: 'Telma 40', dose: const {DoseSlot.morning: 1}, start: DateTime(2026, 11, 1)),
            Medicine(name: 'Crocin', asNeeded: true, start: DateTime(2026, 11, 1)),
          ],
          savedAt: now,
        ),
        VaultDoc(
          id: 'lab',
          type: VaultDocType.lab,
          title: 'Lab',
          date: DateTime(2026, 11, 2),
          labs: const [
            LabValue(test: 'HbA1c', value: 6.4, unit: '%', low: 4, high: 5.6),
            LabValue(test: 'TSH', value: 2, unit: 'mIU/L', low: 0.4, high: 4),
          ],
          savedAt: now,
        ),
      ],
      pain: [PainEntry(part: BodyPart.knee, side: BodySide.left, level: 6, at: DateTime(2026, 11, 26))],
    );
    final lines = VaultCoachSummary.lines(data, now);
    expect(lines, [
      'Takes: Telma 40, Crocin (if needed)',
      'Lab results outside the report range: HbA1c above range (Nov 2026)',
      'Scan or hospital records about: left knee (Nov 2026)',
      'Recent pain: left knee 6/10',
      'Next follow-up visit: 3 Dec 2026',
    ]);
    expect(lines.every((l) => l.length <= VaultCoachSummary.maxChars), isTrue);
  });

  test('coach sees nothing unless allowed', () async {
    sqfliteFfiInit();
    final store = await SqliteHealthStore.open(inMemoryDatabasePath, factory: databaseFactoryFfi);
    await store.deleteAllData();
    final v = VaultService(store, AesGcmVaultCipher.withKey(List<int>.filled(32, 5)), MemoryVaultFiles(), now: () => now);
    await v.save(VaultDoc(
      id: 'rx',
      type: VaultDocType.prescription,
      title: 'Prescription',
      date: DateTime(2026, 11, 1),
      medicines: [Medicine(name: 'Telma 40', dose: const {DoseSlot.morning: 1}, start: DateTime(2026, 11, 1))],
      savedAt: now,
    ));
    expect(await v.coachLines(), isEmpty);
    await v.saveConsent(VaultConsent(at: now));
    expect(await v.coachLines(), isEmpty);
    await v.saveConsent(VaultConsent(at: now, coach: true));
    expect(await v.coachLines(), ['Takes: Telma 40']);
    await store.close();
  });
}
