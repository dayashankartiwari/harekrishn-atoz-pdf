import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pdf_maker/security/privacy_guard.dart';
import 'package:pdf_maker/security/safe_vault.dart';
import 'package:pdf_maker/security/temp_cleanup.dart';
import 'package:pdf_maker/store.dart';

/// Deterministic reversible XOR+nonce test double simulating native AES-256-GCM
/// envelope layout (12-byte nonce + ciphertext + 16-byte tag) for VM tests.
Future<Uint8List> _mockVault(String op, Uint8List input) async {
  const key = 0x5A;
  if (op == 'encrypt') {
    final rng = Random(42 + input.length);
    final nonce = Uint8List.fromList(List.generate(12, (_) => rng.nextInt(256)));
    final body = Uint8List.fromList([
      for (var i = 0; i < input.length; i++) input[i] ^ key ^ nonce[i % 12],
    ]);
    final tag = Uint8List.fromList(List.generate(16, (i) => (body.fold<int>(0, (a, b) => (a + b) & 255) ^ i)));
    return Uint8List.fromList([...nonce, ...body, ...tag]);
  }
  if (op == 'decrypt') {
    if (input.length < 28) throw StateError('too short');
    final nonce = input.sublist(0, 12);
    final body = input.sublist(12, input.length - 16);
    final tag = input.sublist(input.length - 16);
    final sum = body.fold<int>(0, (a, b) => (a + b) & 255);
    for (var i = 0; i < 16; i++) {
      if (tag[i] != (sum ^ i)) {
        throw const SafeVaultException('tag_mismatch', 'Authentication tag invalid');
      }
    }
    return Uint8List.fromList([
      for (var i = 0; i < body.length; i++) body[i] ^ key ^ nonce[i % 12],
    ]);
  }
  throw UnsupportedError(op);
}

void main() {
  late Directory tmp;

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    tmp = await Directory.systemTemp.createTemp('scanfam_sec_test_');
    Store.root = tmp;
    await Directory('${tmp.path}/Safe').create(recursive: true);
    SafeVault.testHandler = _mockVault;
  });

  tearDown(() async {
    SafeVault.testHandler = null;
    try {
      await tmp.delete(recursive: true);
    } catch (_) {}
  });

  test('SafeVault round-trip encryption and decryption preserves exact bytes', () async {
    final plain = Uint8List.fromList('ScanFam Secret PDF Content 123'.codeUnits);
    final env = await SafeVault.encryptBytes(plain);
    expect(SafeVault.isEncryptedBytes(env), isTrue);
    expect(env.length, 4 + 12 + plain.length + 16);

    final out = await SafeVault.decryptBytes(env);
    expect(out, plain);
  });

  test('SafeVault detects tampering via authentication tag', () async {
    final plain = Uint8List.fromList('Sensitive Tax Return'.codeUnits);
    final env = await SafeVault.encryptBytes(plain);
    env[20] ^= 0xFF; // flip a ciphertext byte
    await expectLater(SafeVault.decryptBytes(env), throwsA(isA<SafeVaultException>()));
  });

  test('SafeVault atomic migration preserves original on failure and recovers temp files', () async {
    final f = File('${tmp.path}/doc.pdf');
    final orig = Uint8List.fromList('%PDF-1.7 sample content'.codeUnits);
    await f.writeAsBytes(orig);

    // Simulate keystore failure
    SafeVault.testHandler = (_, _) => throw const SafeVaultException('locked', 'Key unavailable');
    await expectLater(SafeVault.encryptFileAtomically(f), throwsA(isA<SafeVaultException>()));
    expect(await f.readAsBytes(), orig); // original untouched!
    expect(File('${f.path}.sfv.tmp').existsSync(), isFalse);

    // Leave an interrupted staging file and verify recovery removes only staging
    final stale = File('${f.path}.sfv.tmp')..writeAsStringSync('partial');
    final cleaned = SafeVault.recoverInterruptedMigration(tmp);
    expect(cleaned, 1);
    expect(stale.existsSync(), isFalse);
    expect(f.existsSync(), isTrue);

    // Successful migration + decrypt round-trip
    SafeVault.testHandler = _mockVault;
    expect(await SafeVault.encryptFileAtomically(f), isTrue);
    expect(SafeVault.isEncryptedFile(f), isTrue);
    expect(await SafeVault.readFileBytes(f), orig);
    expect(await SafeVault.encryptFileAtomically(f), isFalse); // idempotent

    expect(await SafeVault.decryptFileAtomically(f), isTrue);
    expect(SafeVault.isEncryptedFile(f), isFalse);
    expect(await f.readAsBytes(), orig);
  });

  test('SafeVault transparently reads legacy unmigrated plaintext files', () async {
    final f = File('${tmp.path}/legacy.pdf');
    final orig = Uint8List.fromList('Plaintext legacy doc'.codeUnits);
    await f.writeAsBytes(orig);
    expect(SafeVault.isEncryptedFile(f), isFalse);
    expect(await SafeVault.readFileBytes(f), orig);
  });

  test('Store.encryptDocContents & decryptDocContents protect Safe files and skip meta.json', () async {
    final docDir = Directory('${tmp.path}/Safe/doc1')..createSync(recursive: true);
    final meta = File('${docDir.path}/meta.json')..writeAsStringSync('{"name":"ID","locked":true}');
    final pdf = File('${docDir.path}/doc.pdf')..writeAsBytesSync([1, 2, 3, 4, 5, 6]);
    final jpg = File('${docDir.path}/p0.jpg')..writeAsBytesSync([9, 8, 7, 6]);

    final encCount = await Store.encryptDocContents(docDir);
    expect(encCount, 2);
    expect(SafeVault.isEncryptedFile(pdf), isTrue);
    expect(SafeVault.isEncryptedFile(jpg), isTrue);
    expect(SafeVault.isEncryptedFile(meta), isFalse); // metadata stays readable for listing

    final decCount = await Store.decryptDocContents(docDir);
    expect(decCount, 2);
    expect(SafeVault.isEncryptedFile(pdf), isFalse);
    expect(await pdf.readAsBytes(), [1, 2, 3, 4, 5, 6]);
  });

  test('TempCleanup removes stale app-owned files and preserves active/non-owned files', () async {
    final tempDir = Directory('${tmp.path}/os_tmp')..createSync();
    final stalePdf = File('${tempDir.path}/export.pdf')..writeAsStringSync('old');
    final staleTmp = File('${tempDir.path}/ocr.tmp')..writeAsStringSync('old');
    final recentPdf = File('${tempDir.path}/active_share.pdf')..writeAsStringSync('new');
    final other = File('${tempDir.path}/keep.dat')..writeAsStringSync('other');

    final oldTime = DateTime.now().subtract(const Duration(hours: 48));
    await stalePdf.setLastModified(oldTime);
    await staleTmp.setLastModified(oldTime);
    await other.setLastModified(oldTime);

    final deleted = await TempCleanup.cleanStaleTempFiles(tempDir: tempDir);
    expect(deleted, 2);
    expect(stalePdf.existsSync(), isFalse);
    expect(staleTmp.existsSync(), isFalse);
    expect(recentPdf.existsSync(), isTrue);
    expect(other.existsSync(), isTrue);
  });

  test('PrivacyGuard toggles safely when platform plugin is absent', () async {
    await PrivacyGuard.setSecureScreen(true);
    expect(PrivacyGuard.isSecureEnabled, isTrue);
    await PrivacyGuard.setSecureScreen(false);
    expect(PrivacyGuard.isSecureEnabled, isFalse);
  });
}
