/// Body Map: taps land on the right part and side; pain and records
/// line up per part.
import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/storage/sqlite_health_store.dart';
import 'package:hux_app/core/vault/body_map_layout.dart';
import 'package:hux_app/core/vault/vault_crypto.dart';
import 'package:hux_app/core/vault/vault_models.dart';
import 'package:hux_app/core/vault/vault_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  group('layout', () {
    test('front view: the person faces you (their right is on your left)', () {
      final r = BodyMapLayout.hit(const Offset(43, 135), front: true)!;
      expect(r.part, BodyPart.knee);
      expect(r.side, BodySide.right);
      expect(r.label, 'Right knee');
      expect(BodyMapLayout.hit(const Offset(57, 135), front: true)!.side, BodySide.left);
    });

    test('back view: their left is on your left', () {
      expect(BodyMapLayout.hit(const Offset(43, 135), front: false)!.side, BodySide.left);
    });

    test('smallest part wins: nose over face, spine over back', () {
      expect(BodyMapLayout.hit(const Offset(50, 20), front: true)!.part, BodyPart.nose);
      expect(BodyMapLayout.hit(const Offset(42, 28), front: true)!.part, BodyPart.face);
      expect(BodyMapLayout.hit(const Offset(50, 70), front: false)!.part, BodyPart.spine);
      expect(BodyMapLayout.hit(const Offset(40, 70), front: false)!.part, BodyPart.lowerBack);
      expect(BodyMapLayout.hit(const Offset(54, 50), front: true)!.part, BodyPart.heart);
    });

    test('empty space is not a part', () {
      expect(BodyMapLayout.hit(const Offset(5, 5), front: true), isNull);
      expect(BodyMapLayout.hit(const Offset(50, 115), front: true), isNull);
    });

    test('every part has a place on the figure or in the list', () {
      final drawn = {for (final r in BodyMapLayout.regions) r.part};
      for (final p in BodyPart.values) {
        expect(drawn.contains(p) || BodyMapLayout.offFigure.contains(p), isTrue, reason: p.name);
      }
    });

    test('paired parts appear on both sides of both views', () {
      for (final front in [true, false]) {
        expect(BodyMapLayout.find(BodyPart.wrist, BodySide.left, front: front)!.side, BodySide.left);
        expect(BodyMapLayout.find(BodyPart.wrist, BodySide.right, front: front)!.side, BodySide.right);
      }
      expect(BodyMapLayout.find(BodyPart.lowerBack, null, front: true), isNull);
      expect(BodyMapLayout.find(BodyPart.lowerBack, null, front: false), isNotNull);
    });
  });

  group('pain and records', () {
    sqfliteFfiInit();
    var clock = DateTime(2026, 11, 10, 9);

    // The in-memory database is shared between opens in one test run,
    // so each test starts by clearing it.
    Future<VaultService> open() async {
      final store = await SqliteHealthStore.open(inMemoryDatabasePath, factory: databaseFactoryFfi);
      await store.deleteAllData();
      return VaultService(store, AesGcmVaultCipher.withKey(List<int>.filled(32, 3)), MemoryVaultFiles(), now: () => clock);
    }

    test('pain is logged per part and side, newest first', () async {
      final v = await open();
      await v.logPain(BodyPart.knee, BodySide.left, 6);
      clock = DateTime(2026, 11, 12, 9);
      await v.logPain(BodyPart.knee, BodySide.left, 3);
      await v.logPain(BodyPart.knee, BodySide.right, 1);
      await v.logPain(BodyPart.neck, BodySide.left, 12); // side dropped, level capped

      final data = await v.load();
      expect(data.painFor(BodyPart.knee, BodySide.left).map((p) => p.level), [3, 6]);
      expect(data.painFor(BodyPart.neck).single.level, 10);
      expect(data.painFor(BodyPart.neck).single.side, isNull);
      // Latest per place only.
      expect(data.recentPain(clock).length, 3);
      expect(data.recentPain(clock.add(const Duration(days: 30))), isEmpty);
    });

    test('a record with no side counts for either side', () async {
      final v = await open();
      await v.save(VaultDoc(
        id: 'kneexray',
        type: VaultDocType.imaging,
        title: 'Knee X-ray',
        date: DateTime(2026, 11, 1),
        part: BodyPart.knee,
        side: BodySide.left,
        savedAt: clock,
      ));
      await v.save(VaultDoc(
        id: 'kneemri1',
        type: VaultDocType.imaging,
        title: 'Knee MRI',
        date: DateTime(2026, 11, 5),
        part: BodyPart.knee,
        savedAt: clock,
      ));
      final data = await v.load();
      expect(data.recordsFor(BodyPart.knee, BodySide.left).map((d) => d.title), ['Knee MRI', 'Knee X-ray']);
      expect(data.recordsFor(BodyPart.knee, BodySide.right).map((d) => d.title), ['Knee MRI']);
    });

    test('pain survives saving records and is wiped with the vault', () async {
      final v = await open();
      await v.logPain(BodyPart.lowerBack, null, 5);
      await v.save(VaultDoc(id: 'backnote', type: VaultDocType.other, title: 'Note', date: clock, savedAt: clock));
      expect((await v.load()).pain.length, 1);
      await v.wipe();
      expect((await v.load()).pain, isEmpty);
    });
  });
}
