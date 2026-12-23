/// Password-protected backup of the Health Vault, so a lost or new phone
/// doesn't lose every record.
///
/// The Vault's own key never leaves the phone (vault_crypto.dart), and its
/// files are kept out of phone backups on purpose. A backup is therefore a
/// separate file the user saves where they like (Files, iCloud Drive,
/// Google Drive, a chat with themselves), locked with a password only they
/// know. HUX never sees or stores the password.
///
/// File format (all integers big-endian):
///   8 bytes  magic "HUXVAULT"
///   1 byte   format version (1)
///   4 bytes  PBKDF2 iterations
///   16 bytes salt
///   12 bytes AES-GCM nonce
///   rest     ciphertext + 16-byte tag
/// Plaintext = gzip(utf8(json)) of {v, made, vault, images}. Images are
/// the decrypted page and photo bytes, base64, keyed by their Vault id.
///
/// Pure Dart: no Flutter imports, unit-tested.
library;

import 'dart:convert';
import 'dart:io' show gzip;
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

class VaultBackupException implements Exception {
  final String message;

  /// True when the file is a HUX backup but the password is wrong.
  final bool wrongPassword;

  const VaultBackupException(this.message, {this.wrongPassword = false});

  @override
  String toString() => message;
}

class VaultBackupPayload {
  final DateTime made;
  final Map<String, Object?> vault;
  final Map<String, Uint8List> images;

  const VaultBackupPayload({required this.made, required this.vault, this.images = const {}});

  int get recordCount => ((vault['docs'] as List?) ?? const []).length;
}

class VaultBackup {
  static const _magic = 'HUXVAULT';
  static const _version = 1;
  static const _saltLength = 16;
  static const _nonceLength = 12;
  static const _macLength = 16;
  static const _header = 8 + 1 + 4 + _saltLength + _nonceLength;

  /// PBKDF2-HMAC-SHA256 rounds for new backups. Slows a password guesser
  /// to a few guesses per second per phone-class CPU.
  static const defaultIterations = 210000;

  /// Old or tampered files can't force a phone to hang.
  static const _maxIterations = 5000000;
  static const _minIterations = 1000;

  /// Shortest password the app accepts for a backup.
  static const minPasswordLength = 8;

  /// File name the share sheet suggests.
  static String fileName(DateTime made) {
    String two(int n) => n.toString().padLeft(2, '0');
    return 'HUX-records-${made.year}-${two(made.month)}-${two(made.day)}.huxbackup';
  }

  static final _aes = AesGcm.with256bits();

  static Future<SecretKey> _derive(String password, List<int> salt, int iterations) => Pbkdf2(
        macAlgorithm: Hmac.sha256(),
        iterations: iterations,
        bits: 256,
      ).deriveKey(secretKey: SecretKey(utf8.encode(password)), nonce: salt);

  /// Encrypts [payload] with [password]. [random] is for tests.
  static Future<Uint8List> seal(
    VaultBackupPayload payload,
    String password, {
    int iterations = defaultIterations,
    Random? random,
  }) async {
    if (password.length < minPasswordLength) {
      throw const VaultBackupException('Use a password of at least $minPasswordLength characters.');
    }
    final rnd = random ?? Random.secure();
    final salt = List<int>.generate(_saltLength, (_) => rnd.nextInt(256));
    final nonce = List<int>.generate(_nonceLength, (_) => rnd.nextInt(256));
    final json = jsonEncode({
      'v': 1,
      'made': payload.made.toUtc().toIso8601String(),
      'vault': payload.vault,
      'images': {for (final e in payload.images.entries) e.key: base64Encode(e.value)},
    });
    final plain = gzip.encode(utf8.encode(json));
    final key = await _derive(password, salt, iterations);
    final box = await _aes.encrypt(plain, secretKey: key, nonce: nonce);

    final out = BytesBuilder(copy: false)
      ..add(ascii.encode(_magic))
      ..addByte(_version)
      ..add((ByteData(4)..setUint32(0, iterations)).buffer.asUint8List())
      ..add(salt)
      ..add(nonce)
      ..add(box.cipherText)
      ..add(box.mac.bytes);
    return out.toBytes();
  }

  /// True when [bytes] start like a HUX backup (says nothing about the password).
  static bool looksLikeBackup(List<int> bytes) =>
      bytes.length > _header + _macLength && ascii.decode(bytes.sublist(0, 8), allowInvalid: true) == _magic;

  /// Decrypts a backup. Throws [VaultBackupException] for a wrong password,
  /// a damaged file, or a file that isn't a HUX backup.
  static Future<VaultBackupPayload> open(List<int> bytes, String password) async {
    if (!looksLikeBackup(bytes)) {
      throw const VaultBackupException("This file isn't a HUX records backup.");
    }
    if (bytes[8] != _version) {
      throw const VaultBackupException('This backup was made by a newer HUX. Update the app and try again.');
    }
    final iterations = ByteData.sublistView(Uint8List.fromList(bytes.sublist(9, 13))).getUint32(0);
    if (iterations < _minIterations || iterations > _maxIterations) {
      throw const VaultBackupException('This backup file is damaged.');
    }
    final salt = bytes.sublist(13, 13 + _saltLength);
    final nonce = bytes.sublist(13 + _saltLength, _header);
    final cipherText = bytes.sublist(_header, bytes.length - _macLength);
    final mac = Mac(bytes.sublist(bytes.length - _macLength));

    final key = await _derive(password, salt, iterations);
    List<int> plain;
    try {
      plain = await _aes.decrypt(SecretBox(cipherText, nonce: nonce, mac: mac), secretKey: key);
    } on SecretBoxAuthenticationError {
      // GCM can't tell a wrong password from a changed byte; the wrong
      // password is far more likely, so say that.
      throw const VaultBackupException("That password doesn't open this backup.", wrongPassword: true);
    }

    try {
      final j = jsonDecode(utf8.decode(gzip.decode(plain))) as Map<String, Object?>;
      final vault = (j['vault'] as Map).cast<String, Object?>();
      final images = <String, Uint8List>{
        for (final e in ((j['images'] as Map?) ?? const {}).entries)
          if (e.key is String && e.value is String) e.key as String: base64Decode(e.value as String),
      };
      final made = DateTime.tryParse((j['made'] as String?) ?? '')?.toLocal() ?? DateTime.fromMillisecondsSinceEpoch(0);
      return VaultBackupPayload(made: made, vault: vault, images: images);
    } catch (_) {
      throw const VaultBackupException('This backup file is damaged.');
    }
  }
}
