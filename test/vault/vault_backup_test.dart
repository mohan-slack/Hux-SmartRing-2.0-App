import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/storage/sqlite_health_store.dart';
import 'package:hux_app/core/vault/recovery.dart';
import 'package:hux_app/core/vault/vault_backup.dart';
import 'package:hux_app/core/vault/vault_crypto.dart';
import 'package:hux_app/core/vault/vault_models.dart';
import 'package:hux_app/core/vault/vault_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  final now = DateTime(2026, 12, 4, 9);
  const fast = 2000; // PBKDF2 rounds for tests only

  VaultDoc rx(String id, String med) => VaultDoc(
        id: id,
        type: VaultDocType.prescription,
        title: 'Prescription',
        date: DateTime(2026, 12, 1),
        medicines: [Medicine(name: med, dose: const {DoseSlot.morning: 1}, start: DateTime(2026, 12, 1))],
        savedAt: now,
      );

  Future<VaultService> phone(int keyByte) async {
    final store = await SqliteHealthStore.open(inMemoryDatabasePath, factory: databaseFactoryFfi);
    await store.deleteAllData();
    return VaultService(store, AesGcmVaultCipher.withKey(List<int>.filled(32, keyByte)), MemoryVaultFiles(),
        now: () => now);
  }

  group('VaultBackup file', () {
    final payload = VaultBackupPayload(
      made: now,
      vault: const {'v': 1, 'docs': []},
      images: {'abcd1234': Uint8List.fromList([1, 2, 3, 4])},
    );

    test('round-trips with the right password', () async {
      final bytes = await VaultBackup.seal(payload, 'correct horse', iterations: fast, random: Random(1));
      expect(VaultBackup.looksLikeBackup(bytes), isTrue);
      final back = await VaultBackup.open(bytes, 'correct horse');
      expect(back.images['abcd1234'], [1, 2, 3, 4]);
      expect(back.made, now);
    });

    test('a wrong password is refused and says so', () async {
      final bytes = await VaultBackup.seal(payload, 'correct horse', iterations: fast);
      expect(
        () => VaultBackup.open(bytes, 'wrong horse'),
        throwsA(isA<VaultBackupException>().having((e) => e.wrongPassword, 'wrongPassword', isTrue)),
      );
    });

    test('a changed byte is refused', () async {
      final bytes = await VaultBackup.seal(payload, 'correct horse', iterations: fast);
      bytes[bytes.length - 20] ^= 0xFF;
      expect(() => VaultBackup.open(bytes, 'correct horse'), throwsA(isA<VaultBackupException>()));
    });

    test('other files and short passwords are refused', () async {
      expect(VaultBackup.looksLikeBackup([1, 2, 3]), isFalse);
      expect(() => VaultBackup.open(Uint8List(100), 'correct horse'), throwsA(isA<VaultBackupException>()));
      expect(() => VaultBackup.seal(payload, 'short', iterations: fast), throwsA(isA<VaultBackupException>()));
    });

    test('the password is not stored in the file', () async {
      final bytes = await VaultBackup.seal(payload, 'correct horse', iterations: fast);
      expect(String.fromCharCodes(bytes).contains('correct horse'), isFalse);
    });
  });

  test('a backup from one phone restores records, pages and photos on another', () async {
    final oldPhone = await phone(5);
    await oldPhone.save(rx('doc00001', 'Telma 40'), pages: [Uint8List.fromList([9, 8, 7])]);
    final photo = await oldPhone.savePhoto(Uint8List.fromList([4, 5, 6]));
    await oldPhone.addRecovery([
      RecoveryEntry(kind: RecoveryKind.ankleGirth, side: BodySide.left, value: 24.5, at: now, photoId: photo),
    ]);

    final bytes = await oldPhone.makeBackup('my backup pw', iterations: fast);
    expect(await oldPhone.lastBackup(), now);

    // New phone: a different device key, an empty Vault.
    final newPhone = await phone(6);
    final backup = await newPhone.readBackup(bytes, 'my backup pw');
    expect(backup.recordCount, 1);
    expect(await newPhone.restoreBackup(backup), 1);

    final data = await newPhone.load();
    expect(data.docs.single.medicines.single.name, 'Telma 40');
    expect(await newPhone.page(data.docs.single.imageIds.single), [9, 8, 7]);
    expect(data.recovery.single.photoId, photo);
    expect(await newPhone.page(photo), [4, 5, 6]);
  });

  test('restoring replaces what was on the phone and drops its old pages', () async {
    final a = await phone(7);
    await a.save(rx('doc00001', 'Telma 40'));
    final bytes = await a.makeBackup('my backup pw', iterations: fast);

    final b = await phone(8);
    await b.save(rx('doc00002', 'Dolo 650'), pages: [Uint8List.fromList([1])]);
    final oldPage = (await b.load()).docs.single.imageIds.single;
    await b.restoreBackup(await b.readBackup(bytes, 'my backup pw'));

    final data = await b.load();
    expect(data.docs.map((d) => d.id), ['doc00001']);
    expect(await b.page(oldPage), isNull);
  });
}
