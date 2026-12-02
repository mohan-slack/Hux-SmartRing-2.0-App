/// Family members: separate records, separate reminders, clean removal.
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/nudges/notifier.dart';
import 'package:hux_app/core/nudges/nudge_planner.dart';
import 'package:hux_app/core/nudges/sit_planner.dart';
import 'package:hux_app/core/storage/sqlite_health_store.dart';
import 'package:hux_app/core/vault/med_schedule.dart';
import 'package:hux_app/core/vault/vault_crypto.dart';
import 'package:hux_app/core/vault/vault_models.dart';
import 'package:hux_app/core/vault/vault_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _Notifier implements Notifier {
  final daily = <int, DailyNudge>{};
  final once = <int, String>{};
  @override
  Future<void> init() async {}
  @override
  Future<bool> requestPermission() async => true;
  @override
  Future<void> scheduleDaily(DailyNudge nudge) async {
    daily[nudge.id] = nudge;
  }

  @override
  Future<void> scheduleWeekly(WeeklyNudge nudge) async {}
  @override
  Future<void> scheduleOnce({required int id, required DateTime at, required String title, required String body}) async {
    once[id] = title;
  }

  @override
  Future<void> cancel(int id) async {
    daily.remove(id);
    once.remove(id);
  }

  @override
  Future<void> cancelAll() async {
    daily.clear();
    once.clear();
  }
}

void main() {
  sqfliteFfiInit();
  final now = DateTime(2026, 11, 27, 7);

  VaultDoc rx(String id, String med, {String? person, int? days}) => VaultDoc(
        id: id,
        type: VaultDocType.prescription,
        title: 'Prescription',
        date: DateTime(2026, 11, 27),
        medicines: [Medicine(name: med, dose: const {DoseSlot.morning: 1}, days: days, start: DateTime(2026, 11, 27))],
        savedAt: now,
        personId: person,
      );

  test('family ids never clash with the user\'s, and all count as medicine', () {
    final ids = MedReminderPlan.allIds;
    expect(ids.toSet().length, ids.length);
    expect(ids.every(NudgeIds.isMedicine), isTrue);
  });

  test('each person gets their own named reminders; removing them clears everything', () async {
    final store = await SqliteHealthStore.open(inMemoryDatabasePath, factory: databaseFactoryFfi);
    await store.deleteAllData();
    final files = MemoryVaultFiles();
    final notifier = _Notifier();
    final v = VaultService(store, AesGcmVaultCipher.withKey(List<int>.filled(32, 4)), files, notifier: notifier, now: () => now);
    await v.saveConsent(VaultConsent(at: now));

    final amma = await v.addPerson('Amma', relation: 'Mother');
    await v.save(rx('mine0001', 'Telma 40'));
    await v.save(rx('amma0001', 'Glycomet 500', person: amma.id), pages: [Uint8List.fromList([1, 2, 3])]);
    await v.save(rx('amma0002', 'Augmentin 625', person: amma.id, days: 5));

    final data = await v.load();
    expect(data.of(null).medicines.map((m) => m.name), ['Telma 40']);
    expect(data.of(amma.id).medicines.map((m) => m.name), ['Glycomet 500', 'Augmentin 625']);

    expect(notifier.daily[1801]!.title, 'Morning medicines');
    expect(notifier.daily[MedSchedule.dailyId(DoseSlot.morning, person: 1)]!.title, 'Morning medicines for Amma');
    expect(notifier.daily[MedSchedule.dailyId(DoseSlot.morning, person: 1)]!.body, contains("Amma's"));
    // Nothing on the lock screen names a medicine.
    for (final n in notifier.daily.values) {
      expect('${n.title} ${n.body}', isNot(contains('Glycomet')));
    }

    await v.removePerson(amma.id);
    final after = await v.load();
    expect(after.people, isEmpty);
    expect(after.docs.map((d) => d.id), ['mine0001']);
    expect(files.files, isEmpty);
    expect(notifier.daily.keys, [1801]);
    await store.close();
  });

  test('up to three family members', () async {
    final store = await SqliteHealthStore.open(inMemoryDatabasePath, factory: databaseFactoryFfi);
    await store.deleteAllData();
    final v = VaultService(store, AesGcmVaultCipher.withKey(List<int>.filled(32, 4)), MemoryVaultFiles(), now: () => now);
    for (final n in ['A', 'B', 'C']) {
      await v.addPerson(n);
    }
    expect(() => v.addPerson('D'), throwsStateError);
    await store.close();
  });
}
