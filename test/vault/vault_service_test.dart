/// The Vault: encrypted at rest, reminders follow the records, wipe
/// leaves nothing readable.
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/nudges/notifier.dart';
import 'package:hux_app/core/nudges/nudge_planner.dart';
import 'package:hux_app/core/nudges/sit_planner.dart';
import 'package:hux_app/core/storage/sqlite_health_store.dart';
import 'package:hux_app/core/vault/vault_crypto.dart';
import 'package:hux_app/core/vault/vault_models.dart';
import 'package:hux_app/core/vault/vault_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _FakeNotifier implements Notifier {
  final daily = <int, DailyNudge>{};
  final once = <int, DateTime>{};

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
    once[id] = at;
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
  final key = List<int>.generate(32, (i) => i);
  final now = DateTime(2026, 11, 17, 7);

  VaultDoc rx(String id) => VaultDoc(
        id: id,
        type: VaultDocType.prescription,
        title: 'Prescription',
        date: DateTime(2026, 11, 17),
        medicines: [
          Medicine(name: 'Telmisartan 40', dose: const {DoseSlot.morning: 1}, start: DateTime(2026, 11, 17)),
        ],
        savedAt: now,
      );

  VaultDoc lab(String id, DateTime date, double hb) => VaultDoc(
        id: id,
        type: VaultDocType.lab,
        title: 'Lab report',
        date: date,
        labs: [
          LabValue(test: 'Haemoglobin', value: hb, unit: 'g/dL', low: 13, high: 17),
          const LabValue(test: 'TSH', value: 2.1, unit: 'µIU/mL', low: 0.4, high: 4),
        ],
        savedAt: now,
      );

  late SqliteHealthStore store;
  late MemoryVaultFiles files;
  late _FakeNotifier notifier;
  VaultService service({List<int>? withKey}) => VaultService(
        store,
        AesGcmVaultCipher.withKey(withKey ?? key),
        files,
        notifier: notifier,
        now: () => now,
      );

  setUp(() async {
    store = await SqliteHealthStore.open(inMemoryDatabasePath, factory: databaseFactoryFfi);
    files = MemoryVaultFiles();
    notifier = _FakeNotifier();
  });

  tearDown(() => store.close());

  test('records and pages are encrypted at rest and read back', () async {
    final page = Uint8List.fromList(List.generate(500, (i) => i % 251));
    await service().save(rx('a1b2c3d4'), pages: [page]);

    final blob = await store.readSetting(VaultService.blobKey);
    expect(blob, isNotEmpty);
    expect(utf8.decode(base64Decode(blob!), allowMalformed: true), isNot(contains('Telmisartan')));
    expect(files.files.values.single, isNot(equals(page)));

    final fresh = service();
    final doc = (await fresh.load()).docs.single;
    expect(doc.medicines.single.name, 'Telmisartan 40');
    expect(await fresh.page(doc.imageIds.single), page);
  });

  test('a different key cannot open the vault', () async {
    await service().save(rx('a1b2c3d4'));
    expect(() => service(withKey: List<int>.filled(32, 7)).load(), throwsA(isA<VaultLockedOut>()));
  });

  test('reminders only after consent, and follow saved records', () async {
    final v = service();
    await v.save(rx('a1b2c3d4'));
    expect(notifier.daily, isEmpty);

    await v.saveConsent(VaultConsent(at: now));
    await v.syncReminders();
    expect(notifier.daily.keys, [1801]);

    await v.delete('a1b2c3d4');
    expect(notifier.daily, isEmpty);
  });

  test('ticks are kept per day', () async {
    final v = service();
    final doc = await v.save(rx('a1b2c3d4'));
    final m = doc.medicines.single;
    await v.setTaken(m, DoseSlot.morning, now, true);
    expect((await v.load()).isTaken(m, DoseSlot.morning, now), isTrue);
    expect((await v.load()).isTaken(m, DoseSlot.morning, now.add(const Duration(days: 1))), isFalse);
    await v.setTaken(m, DoseSlot.morning, now, false);
    expect((await v.load()).isTaken(m, DoseSlot.morning, now), isFalse);
  });

  test('lab trends: one line per test, out-of-range first', () async {
    final v = service();
    await v.save(lab('lab00001', DateTime(2026, 6, 1), 13.8));
    await v.save(lab('lab00002', DateTime(2026, 11, 1), 12.4));
    final series = (await v.load()).labSeries;
    expect(series.map((s) => s.test), ['Haemoglobin', 'TSH']);
    expect(series.first.points.map((p) => p.value.value), [13.8, 12.4]);
    expect(series.first.change, closeTo(-1.4, 1e-9));
  });

  test('wipe removes records, pages and reminders', () async {
    final v = service();
    await v.saveConsent(VaultConsent(at: now));
    await v.save(rx('a1b2c3d4'), pages: [Uint8List.fromList([1, 2, 3])]);
    expect(notifier.daily, isNotEmpty);

    await v.wipe();
    expect(files.files, isEmpty);
    expect(notifier.daily, isEmpty);
    expect(await store.readSetting(VaultService.blobKey), '');
    expect((await v.load()).docs, isEmpty);
  });

  test('withdrawing consent deletes the vault', () async {
    final v = service();
    await v.saveConsent(VaultConsent(at: now, aiHelp: true));
    expect((await v.consent())!.aiHelp, isTrue);
    await v.save(rx('a1b2c3d4'));
    await v.withdraw();
    expect(await v.consent(), isNull);
    expect((await v.load()).docs, isEmpty);
  });

  test('export is readable and has no images', () async {
    final v = service();
    await v.save(rx('a1b2c3d4'), pages: [Uint8List.fromList([1, 2, 3])]);
    final out = await v.export();
    final records = out['records']! as List;
    expect((records.single as Map)['title'], 'Prescription');
    expect((records.single as Map).containsKey('images'), isFalse);
  });
}
