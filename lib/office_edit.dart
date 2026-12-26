import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// One group of editable paragraphs: a Word body, one slide, or the cells of a workbook.
class OfficeGroup {
  OfficeGroup(this.label, this.part, this.texts);

  final String label;
  final String part; // path of the xml inside the zip, empty for plain text files
  final List<String> texts;
}

/// Text read from a Word, Excel or PowerPoint file, grouped by body, slide or sheet.
/// Everything else in the file (fonts, pictures, layout) stays as it was when the text is written back.
class OfficeText {
  OfficeText(this.ext, this.groups);

  final String ext; // docx, xlsx, pptx, txt
  final List<OfficeGroup> groups;
}

class _Kind {
  const _Kind(this.para, this.run, this.parts);
  final RegExp para;
  final RegExp run;
  final bool Function(String path) parts;
}

final _kinds = <String, _Kind>{
  'docx': _Kind(
    RegExp(r'<w:p[ >].*?</w:p>', dotAll: true),
    RegExp(r'<w:t(?:\s[^>]*)?>(.*?)</w:t>', dotAll: true),
    (p) => p == 'word/document.xml',
  ),
  'pptx': _Kind(
    RegExp(r'<a:p[ >].*?</a:p>', dotAll: true),
    RegExp(r'<a:t(?:\s[^>]*)?>(.*?)</a:t>', dotAll: true),
    (p) => RegExp(r'^ppt/slides/slide\d+\.xml$').hasMatch(p),
  ),
  'xlsx': _Kind(
    RegExp(r'<si>.*?</si>', dotAll: true),
    RegExp(r'<t(?:\s[^>]*)?>(.*?)</t>', dotAll: true),
    (p) => p == 'xl/sharedStrings.xml',
  ),
};

String _unescape(String s) => s
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&apos;', "'")
    .replaceAll('&amp;', '&');

String _escape(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '');

int _num(String p) => int.parse(RegExp(r'(\d+)\.xml$').firstMatch(p)!.group(1)!);

String _paraText(String para, RegExp run) => [for (final m in run.allMatches(para)) _unescape(m.group(1)!)].join();

/// Reads the text of the file. Plain text files come back as one group.
OfficeText readOfficeText(Uint8List bytes, String ext) {
  if (ext == 'txt') {
    return OfficeText(ext, [OfficeGroup('', '', utf8.decode(bytes, allowMalformed: true).split('\n'))]);
  }
  final kind = _kinds[ext];
  if (kind == null) throw ArgumentError('Cannot edit .$ext files');
  final zip = ZipDecoder().decodeBytes(bytes);
  final files = [for (final f in zip.files) if (f.isFile && kind.parts(f.name)) f];
  if (ext == 'pptx') files.sort((a, b) => _num(a.name).compareTo(_num(b.name)));
  final groups = <OfficeGroup>[];
  for (var i = 0; i < files.length; i++) {
    final xml = utf8.decode(files[i].content as List<int>, allowMalformed: true);
    final texts = [
      for (final m in kind.para.allMatches(xml)) _paraText(m.group(0)!, kind.run),
    ];
    final label = switch (ext) {
      'pptx' => 'Slide ${i + 1}',
      'xlsx' => 'Cells',
      _ => '',
    };
    groups.add(OfficeGroup(label, files[i].name, texts));
  }
  return OfficeText(ext, groups);
}

/// Writes edited text back into the original file. A paragraph that was not changed is left exactly as it was.
Uint8List writeOfficeText(Uint8List original, OfficeText edited, OfficeText before) {
  if (edited.ext == 'txt') {
    return Uint8List.fromList(utf8.encode(edited.groups.first.texts.join('\n')));
  }
  final kind = _kinds[edited.ext]!;
  final zip = ZipDecoder().decodeBytes(original);
  final out = Archive();
  final byPart = {for (final g in edited.groups) g.part: g};
  final oldByPart = {for (final g in before.groups) g.part: g};
  for (final f in zip.files) {
    var content = f.content as List<int>;
    final g = byPart[f.name];
    if (f.isFile && g != null) {
      final old = oldByPart[f.name]!;
      var xml = utf8.decode(content, allowMalformed: true);
      var idx = 0;
      xml = xml.replaceAllMapped(kind.para, (m) {
        final i = idx++;
        if (i >= g.texts.length || g.texts[i] == old.texts[i]) return m.group(0)!;
        var first = true;
        return m.group(0)!.replaceAllMapped(kind.run, (r) {
          final whole = r.group(0)!;
          final text = first ? _escape(g.texts[i]) : '';
          first = false;
          final open = whole.substring(0, whole.indexOf('>') + 1);
          final tag = open.substring(1, open.length - 1).split(RegExp(r'[\s/]')).first;
          final keep = open.contains('xml:space') ? open : open.replaceFirst('<$tag', '<$tag xml:space="preserve"');
          return '${edited.ext == 'docx' ? keep : open}$text</$tag>';
        });
      });
      content = utf8.encode(xml);
    }
    out.addFile(ArchiveFile(f.name, content.length, content));
  }
  return Uint8List.fromList(ZipEncoder().encode(out));
}
