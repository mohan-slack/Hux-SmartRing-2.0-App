/// Encryption for the Health Vault: AES-256-GCM with a random key kept in
/// the phone's secure key store (Keychain on iPhone, Keystore-backed on
/// Android). The key never leaves the phone and is not backed up, so a
/// copy of the database or the image files alone is unreadable.
///
/// Sealed format: 1 version byte, 12-byte nonce, ciphertext, 16-byte tag.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract class VaultCipher {
  Future<Uint8List> seal(List<int> plain);
  Future<Uint8List> open(List<int> sealed);

  /// Forget the key (crypto-shredding on "delete my data").
  Future<void> forget();
}

class VaultCryptoException implements Exception {
  final String message;
  const VaultCryptoException(this.message);
  @override
  String toString() => 'VaultCryptoException: $message';
}

class AesGcmVaultCipher implements VaultCipher {
  static const _version = 1;
  static final _algo = AesGcm.with256bits();

  final Future<List<int>> Function() _loadKey;
  final Future<void> Function()? _deleteKey;
  SecretKey? _key;

  AesGcmVaultCipher(this._loadKey, {Future<void> Function()? deleteKey}) : _deleteKey = deleteKey;

  /// Test helper: a fixed in-memory key.
  factory AesGcmVaultCipher.withKey(List<int> key) => AesGcmVaultCipher(() async => key);

  /// The app's cipher: key from the secure key store, created on first use.
  factory AesGcmVaultCipher.device() {
    final store = VaultKeyStore();
    return AesGcmVaultCipher(store.loadOrCreate, deleteKey: store.delete);
  }

  Future<SecretKey> _secret() async => _key ??= SecretKey(await _loadKey());

  @override
  Future<Uint8List> seal(List<int> plain) async {
    final box = await _algo.encrypt(plain, secretKey: await _secret(), nonce: _algo.newNonce());
    final body = box.concatenation();
    return Uint8List(1 + body.length)
      ..[0] = _version
      ..setRange(1, 1 + body.length, body);
  }

  @override
  Future<Uint8List> open(List<int> sealed) async {
    if (sealed.length < 1 + 12 + 16 || sealed[0] != _version) {
      throw const VaultCryptoException('Not a HUX vault record');
    }
    final box = SecretBox.fromConcatenation(sealed.sublist(1), nonceLength: 12, macLength: 16);
    try {
      return Uint8List.fromList(await _algo.decrypt(box, secretKey: await _secret()));
    } on SecretBoxAuthenticationError {
      throw const VaultCryptoException('Wrong key or damaged record');
    }
  }

  @override
  Future<void> forget() async {
    _key = null;
    await _deleteKey?.call();
  }
}

/// The vault key in the secure key store.
class VaultKeyStore {
  static const _name = 'hux_vault_key_v1';

  // This device only, never synced to iCloud Keychain, readable after
  // the first unlock (so reminders can be re-planned in the background).
  static const _storage = FlutterSecureStorage(
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device),
  );

  Future<List<int>> loadOrCreate() async {
    final existing = await _storage.read(key: _name);
    if (existing != null && existing.isNotEmpty) return base64Decode(existing);
    final rnd = Random.secure();
    final key = List<int>.generate(32, (_) => rnd.nextInt(256));
    await _storage.write(key: _name, value: base64Encode(key));
    return key;
  }

  Future<void> delete() => _storage.delete(key: _name);
}

/// Encrypted page images, one file per page.
abstract class VaultFiles {
  Future<void> write(String id, Uint8List sealed);
  Future<Uint8List?> read(String id);
  Future<void> delete(String id);
  Future<void> deleteAll();
}

class MemoryVaultFiles implements VaultFiles {
  final Map<String, Uint8List> files = {};

  @override
  Future<void> write(String id, Uint8List sealed) async {
    files[id] = sealed;
  }

  @override
  Future<Uint8List?> read(String id) async => files[id];

  @override
  Future<void> delete(String id) async {
    files.remove(id);
  }

  @override
  Future<void> deleteAll() async {
    files.clear();
  }
}

/// Files in a private folder next to the HUX database (kept out of
/// phone backups — see storage/db_location.dart).
class DirVaultFiles implements VaultFiles {
  final Future<Directory> Function() _dir;
  DirVaultFiles(this._dir);

  static final _safe = RegExp(r'^[a-z0-9_-]{4,64}$');

  Future<File> _file(String id) async {
    if (!_safe.hasMatch(id)) throw ArgumentError.value(id, 'id');
    final dir = await _dir();
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return File('${dir.path}/$id.hux');
  }

  @override
  Future<void> write(String id, Uint8List sealed) async {
    await (await _file(id)).writeAsBytes(sealed, flush: true);
  }

  @override
  Future<Uint8List?> read(String id) async {
    final f = await _file(id);
    return f.existsSync() ? f.readAsBytes() : null;
  }

  @override
  Future<void> delete(String id) async {
    final f = await _file(id);
    if (f.existsSync()) await f.delete();
  }

  @override
  Future<void> deleteAll() async {
    final dir = await _dir();
    if (dir.existsSync()) await dir.delete(recursive: true);
  }
}
