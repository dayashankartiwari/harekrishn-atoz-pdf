// ignore_for_file: implementation_imports
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/src/pdf/format/num.dart';
import 'package:pdf/src/pdf/format/object_base.dart';
import 'package:pdf/src/pdf/format/string.dart';

/// PDF standard security handler, revision 3: RC4 with a 128-bit key.
/// Any PDF reader asks for the password before showing the file.
class Rc4PdfEncryption extends PdfEncryption {
  Rc4PdfEncryption(super.pdfDocument, {required String password}) {
    final user = _pad(password);
    final id = pdfDocument.documentID;
    const permissions = -4; // everything allowed once the password is given

    // Owner entry (algorithm 3). The owner password is the same as the user one.
    var h = _md5(user);
    for (var i = 0; i < 50; i++) {
      h = _md5(h);
    }
    final ownerKey = h.sublist(0, 16);
    var o = _rc4(ownerKey, user);
    for (var i = 1; i <= 19; i++) {
      o = _rc4(_xorKey(ownerKey, i), o);
    }

    // File key (algorithm 2).
    final p = ByteData(4)..setInt32(0, permissions, Endian.little);
    var k = _md5([...user, ...o, ...p.buffer.asUint8List(), ...id]);
    for (var i = 0; i < 50; i++) {
      k = _md5(k.sublist(0, 16));
    }
    _key = k.sublist(0, 16);

    // User entry (algorithm 5).
    var u = _rc4(_key, _md5([..._padding, ...id]));
    for (var i = 1; i <= 19; i++) {
      u = _rc4(_xorKey(_key, i), u);
    }
    u = Uint8List.fromList([...u, ...List.filled(16, 0)]);

    params['/Filter'] = const PdfName('/Standard');
    params['/V'] = const PdfNum(2);
    params['/R'] = const PdfNum(3);
    params['/Length'] = const PdfNum(128);
    params['/P'] = const PdfNum(permissions);
    params['/O'] = PdfString(o, format: PdfStringFormat.binary, encrypted: false);
    params['/U'] = PdfString(u, format: PdfStringFormat.binary, encrypted: false);
  }

  late final Uint8List _key;

  static final Uint8List _padding = Uint8List.fromList(const [
    0x28, 0xBF, 0x4E, 0x5E, 0x4E, 0x75, 0x8A, 0x41, 0x64, 0x00, 0x4E, 0x56, //
    0xFF, 0xFA, 0x01, 0x08, 0x2E, 0x2E, 0x00, 0xB6, 0xD0, 0x68, 0x3E, 0x80,
    0x2F, 0x0C, 0xA9, 0xFE, 0x64, 0x53, 0x69, 0x7A,
  ]);

  static Uint8List _pad(String password) {
    final bytes = Uint8List.fromList(password.codeUnits.map((c) => c & 0xFF).toList());
    return Uint8List.fromList([...bytes, ..._padding].sublist(0, 32));
  }

  static Uint8List _md5(List<int> data) => Uint8List.fromList(md5.convert(data).bytes);

  static Uint8List _xorKey(Uint8List key, int n) =>
      Uint8List.fromList(key.map((b) => b ^ n).toList());

  static Uint8List _rc4(Uint8List key, List<int> data) {
    final s = List<int>.generate(256, (i) => i);
    var j = 0;
    for (var i = 0; i < 256; i++) {
      j = (j + s[i] + key[i % key.length]) & 255;
      final t = s[i];
      s[i] = s[j];
      s[j] = t;
    }
    final out = Uint8List(data.length);
    var a = 0, b = 0;
    for (var n = 0; n < data.length; n++) {
      a = (a + 1) & 255;
      b = (b + s[a]) & 255;
      final t = s[a];
      s[a] = s[b];
      s[b] = t;
      out[n] = data[n] ^ s[(s[a] + s[b]) & 255];
    }
    return out;
  }

  @override
  Uint8List encrypt(Uint8List input, PdfObjectBase object) {
    final n = object.objser, g = object.objgen;
    final objKey = _md5([..._key, n & 255, (n >> 8) & 255, (n >> 16) & 255, g & 255, (g >> 8) & 255]);
    return _rc4(objKey, input); // 16-byte key is the longest allowed
  }
}
