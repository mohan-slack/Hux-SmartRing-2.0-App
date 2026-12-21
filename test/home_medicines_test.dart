/// Home's "Your day": dose times from Health Records, no medicine names.
import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/home/home_extras.dart';
import 'package:hux_app/core/storage/sqlite_health_store.dart';
import 'package:hux_app/core/vault/vault_crypto.dart';
import 'package:hux_app/core/vault/vault_models.dart';
import 'package:hux_app/core/vault/vault_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  final now = DateTime(2026, 12, 4, 10);

  Future<(SqliteHealthStore, VaultService)> setUp() async {
    final store = await SqliteHealthStore.open(inMemoryDatabasePath, factory: databaseFactoryFfi);
    await store.deleteAllData();
    final v = VaultService(store, AesGcmVaultCipher.withKey(List<int>.filled(32, 11)), MemoryVaultFiles(), now: () => now);
    return (store, v);
  }

  final med = Medicine(
    name: 'Telma 40',
    dose: const {DoseSlot.morning: 1, DoseSlot.night: 1},
    start: DateTime(2026, 12, 1),
  );

  test('one entry per dose time, never the medicine name', () async {
    final (store, v) = await setUp();
    await v.saveConsent(VaultConsent(at: now));
    await v.save(VaultDoc(
      id: 'rx000001',
      type: VaultDocType.prescription,
      title: 'Prescription',
      date: DateTime(2026, 12, 1),
      medicines: [med],
      savedAt: now,
    ));
    await v.setTaken(med, DoseSlot.morning, now, true);

    final extras = await HomeExtrasLoader(store: store, vault: v, now: () => now).load();
    final meds = [for (final e in extras.agenda) if (e.kind == AgendaKind.medicine) e];
    expect(meds.map((e) => e.title), ['Morning medicines taken', 'Night medicines']);
    expect(meds.first.done, isTrue);
    expect(meds.last.detail, '1 to take · tap to tick off');
    for (final e in meds) {
      expect('${e.title} ${e.detail}', isNot(contains('Telma')));
    }
  });

  test('a dose time 30+ minutes past and not ticked shows as missed', () async {
    final (store, v) = await setUp();
    await v.saveConsent(VaultConsent(at: now));
    await v.save(VaultDoc(
      id: 'rx000002',
      type: VaultDocType.prescription,
      title: 'Prescription',
      date: DateTime(2026, 12, 1),
      medicines: [med],
      savedAt: now,
    ));
    var extras = await HomeExtrasLoader(store: store, vault: v, now: () => now).load();
    expect(extras.missedDose?.slot, DoseSlot.morning);
    expect(extras.missedDose?.count, 1);

    await v.setTaken(med, DoseSlot.morning, now, true);
    extras = await HomeExtrasLoader(store: store, vault: v, now: () => now).load();
    expect(extras.missedDose, isNull, reason: 'ticked; night dose not due yet');
  });

  test('Health Records off: no medicine entries', () async {
    final (store, v) = await setUp();
    final extras = await HomeExtrasLoader(store: store, vault: v, now: () => now).load();
    expect(extras.agenda.where((e) => e.kind == AgendaKind.medicine), isEmpty);
  });
}
