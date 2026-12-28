import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Envelope header for ScanFam Safe Vault authenticated encryption (AES-256-GCM).
/// Layout: `SFV1` (4 bytes) || 12-byte random nonce || ciphertext || 16-byte GCM tag.
///
/// Encryption and decryption execute natively via OS hardware-backed key storage:
/// - Android: `AndroidKeyStore` (`AES/GCM/NoPadding`, 256-bit non-exportable key).
/// - iOS: `CryptoKit` `AES.GCM` with 256-bit key in Keychain
///   (`kSecAttrAccessibleWhenUnlockedThisDeviceOnly`).
///
/// No hardcoded keys or custom cryptographic primitives are used in Dart.
class SafeVault {
  SafeVault._();

  static const _channel = MethodChannel('com.scanfam.vault');
  static const List<int> magic = [0x53, 0x46, 0x56, 0x31]; // "SFV1"
  static const int minEnvelopeBytes = 4 + 12 + 16;

  @visibleForTesting
  static Future<Uint8List> Function(String op, Uint8List input)? testHandler;

  /// Returns true if [bytes] begins with the `SFV1` encrypted envelope header.
  static bool isEncryptedBytes(Uint8List bytes) {
    if (bytes.length < minEnvelopeBytes) return false;
    for (var i = 0; i < magic.length; i++) {
      if (bytes[i] != magic[i]) return false;
    }
    return true;
  }

  /// Returns true if [file] exists and begins with the `SFV1` header.
  static bool isEncryptedFile(File file) {
    if (!file.existsSync()) return false;
    try {
      final raf = file.openSync();
      try {
        if (raf.lengthSync() < minEnvelopeBytes) return false;
        final head = raf.readSync(4);
        return head.length == 4 &&
            head[0] == magic[0] &&
            head[1] == magic[1] &&
            head[2] == magic[2] &&
            head[3] == magic[3];
      } finally {
        raf.closeSync();
      }
    } catch (_) {
      return false;
    }
  }

  static Future<Uint8List> _invoke(String op, Uint8List input) async {
    final mock = testHandler;
    if (mock != null) return mock(op, input);
    final result = await _channel.invokeMethod<Uint8List>(op, {'data': input});
    if (result == null) {
      throw PlatformException(code: 'vault_empty', message: 'Vault returned null');
    }
    return result;
  }

  /// Encrypts [plaintext] using AES-256-GCM with a unique OS-generated nonce.
  /// Throws [SafeVaultException] if the keystore/keychain is unavailable.
  static Future<Uint8List> encryptBytes(Uint8List plaintext) async {
    try {
      final payload = await _invoke('encrypt', plaintext);
      return Uint8List.fromList([...magic, ...payload]);
    } on PlatformException catch (e) {
      throw SafeVaultException('encrypt_failed', e.message ?? e.code);
    } on MissingPluginException {
      throw const SafeVaultException('vault_unavailable', 'Native vault channel not available');
    }
  }

  /// Decrypts an `SFV1` AES-256-GCM envelope. Verifies authenticity via GCM tag.
  /// Throws [SafeVaultException] on tampering, wrong key, or unavailable keystore.
  static Future<Uint8List> decryptBytes(Uint8List envelope) async {
    if (!isEncryptedBytes(envelope)) {
      throw const SafeVaultException('invalid_envelope', 'Not an SFV1 encrypted payload');
    }
    try {
      final body = Uint8List.sublistView(envelope, magic.length);
      return await _invoke('decrypt', body);
    } on PlatformException catch (e) {
      throw SafeVaultException('decrypt_failed', e.message ?? e.code);
    } on MissingPluginException {
      throw const SafeVaultException('vault_unavailable', 'Native vault channel not available');
    }
  }

  /// Transactionally encrypts [file] in place:
  /// 1. Reads original bytes and computes SHA-256 digest.
  /// 2. Encrypts to `<path>.sfv.tmp`.
  /// 3. Decrypts `<path>.sfv.tmp` and verifies SHA-256 matches original.
  /// 4. Atomically renames `<path>.sfv.tmp` over [file].
  ///
  /// The original file is never modified or deleted if any step fails.
  /// Returns true if newly encrypted, false if already encrypted or missing.
  static Future<bool> encryptFileAtomically(File file) async {
    if (!file.existsSync() || isEncryptedFile(file)) return false;
    final tmp = File('${file.path}.sfv.tmp');
    try {
      final original = await file.readAsBytes();
      final origHash = sha256.convert(original).toString();
      final envelope = await encryptBytes(original);

      await tmp.writeAsBytes(envelope, flush: true);
      final written = await tmp.readAsBytes();
      final roundTrip = await decryptBytes(written);
      final rtHash = sha256.convert(roundTrip).toString();
      if (rtHash != origHash) {
        throw const SafeVaultException(
          'integrity_mismatch',
          'Decrypted verification hash did not match original',
        );
      }

      await tmp.rename(file.path);
      return true;
    } catch (e) {
      if (tmp.existsSync()) {
        try {
          await tmp.delete();
        } catch (_) {}
      }
      rethrow;
    }
  }

  /// Reads [file], transparently decrypting if it is an `SFV1` envelope or
  /// returning raw bytes if it is a legacy unmigrated plaintext file.
  static Future<Uint8List> readFileBytes(File file) async {
    final raw = await file.readAsBytes();
    if (!isEncryptedBytes(raw)) return raw;
    return decryptBytes(raw);
  }

  /// Transactionally restores an encrypted [file] back to plaintext (e.g., when
  /// moving a document out of the Safe folder after user authorization).
  static Future<bool> decryptFileAtomically(File file) async {
    if (!file.existsSync() || !isEncryptedFile(file)) return false;
    final tmp = File('${file.path}.plain.tmp');
    try {
      final plain = await readFileBytes(file);
      await tmp.writeAsBytes(plain, flush: true);
      await tmp.rename(file.path);
      return true;
    } catch (e) {
      if (tmp.existsSync()) {
        try {
          await tmp.delete();
        } catch (_) {}
      }
      rethrow;
    }
  }

  /// Cleans up any abandoned `.sfv.tmp` / `.plain.tmp` staging files left by
  /// interrupted encryption migrations inside [dir]. Never deletes originals.
  static int recoverInterruptedMigration(Directory dir) {
    if (!dir.existsSync()) return 0;
    var removed = 0;
    for (final entity in dir.listSync(recursive: true)) {
      if (entity is! File) continue;
      if (entity.path.endsWith('.sfv.tmp') || entity.path.endsWith('.plain.tmp')) {
        try {
          entity.deleteSync();
          removed++;
        } catch (_) {}
      }
    }
    return removed;
  }
}

class SafeVaultException implements Exception {
  const SafeVaultException(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => 'SafeVaultException($code): $message';
}
