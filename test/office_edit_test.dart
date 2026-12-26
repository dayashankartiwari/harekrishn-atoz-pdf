import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf_maker/office_edit.dart';

Uint8List zipOf(Map<String, String> m) {
  final a = Archive();
  m.forEach((k, v) { final b = utf8.encode(v); a.addFile(ArchiveFile(k, b.length, b)); });
  return Uint8List.fromList(ZipEncoder().encode(a));
}
void main() {
  test('docx edit keeps unchanged paragraph and rewrites changed', () {
    final z = zipOf({'word/document.xml': '<w:document><w:body><w:p><w:r><w:t>Hello </w:t></w:r><w:r><w:t>world &amp; co</w:t></w:r></w:p><w:p><w:r><w:t>Second</w:t></w:r></w:p></w:body></w:document>', 'x.bin': 'keep'});
    final r = readOfficeText(z, 'docx');
    expect(r.groups.first.texts, ['Hello world & co', 'Second']);
    final e = readOfficeText(z, 'docx');
    e.groups.first.texts[0] = 'Hi <you>';
    final out = writeOfficeText(z, e, r);
    final back = readOfficeText(out, 'docx');
    expect(back.groups.first.texts, ['Hi <you>', 'Second']);
    expect(ZipDecoder().decodeBytes(out).files.any((f) => f.name == 'x.bin'), isTrue);
  });
}
