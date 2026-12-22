import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'doc_model.dart';

String _esc(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '');

int _emu(double pt) => (pt * 12700).round();

/// Writes a Word file. Plain Dart, no UI, safe to run in an isolate.
Uint8List buildDocx(List<DBlock> blocks, {double bodySize = 11, bool a4 = true}) {
  final media = <String, Uint8List>{};
  final rels = StringBuffer();
  var imgNo = 0;
  var docPr = 0;

  String runXml(DRun r) {
    final p = StringBuffer();
    if (r.bold) p.write('<w:b/>');
    if (r.italic) p.write('<w:i/>');
    if (r.underline) p.write('<w:u w:val="single"/>');
    if (r.color != null) p.write('<w:color w:val="${r.color!.toRadixString(16).padLeft(6, '0')}"/>');
    if (r.size != null) p.write('<w:sz w:val="${(r.size! * 2).round()}"/>');
    final props = p.isEmpty ? '' : '<w:rPr>$p</w:rPr>';
    final out = StringBuffer();
    final parts = r.text.split('\n');
    for (var i = 0; i < parts.length; i++) {
      if (i > 0) out.write('<w:r>$props<w:br/></w:r>');
      if (parts[i].isNotEmpty) {
        out.write('<w:r>$props<w:t xml:space="preserve">${_esc(parts[i])}</w:t></w:r>');
      }
    }
    return out.toString();
  }

  String jc(DAlign a) => switch (a) {
        DAlign.left => 'left',
        DAlign.center => 'center',
        DAlign.right => 'right',
        DAlign.justify => 'both',
      };

  String imageXml(DImage im) {
    imgNo++;
    docPr++;
    final isPng = im.bytes.length > 4 && im.bytes[0] == 0x89 && im.bytes[1] == 0x50;
    final name = 'image$imgNo.${isPng ? 'png' : 'jpeg'}';
    media[name] = im.bytes;
    final rid = 'rIdImg$imgNo';
    rels.write('<Relationship Id="$rid" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="media/$name"/>');
    final cx = _emu(im.widthPt), cy = _emu(im.heightPt);
    return '<w:p><w:pPr><w:jc w:val="${jc(im.align)}"/></w:pPr><w:r><w:drawing>'
        '<wp:inline distT="0" distB="0" distL="0" distR="0"><wp:extent cx="$cx" cy="$cy"/>'
        '<wp:docPr id="$docPr" name="Picture $docPr"/>'
        '<a:graphic xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main">'
        '<a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/picture">'
        '<pic:pic xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture">'
        '<pic:nvPicPr><pic:cNvPr id="$docPr" name="$name"/><pic:cNvPicPr/></pic:nvPicPr>'
        '<pic:blipFill><a:blip r:embed="$rid"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill>'
        '<pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="$cx" cy="$cy"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr>'
        '</pic:pic></a:graphicData></a:graphic></wp:inline></w:drawing></w:r></w:p>';
  }

  String paraXml(DPara p) {
    final pp = StringBuffer();
    if (p.heading > 0) pp.write('<w:pStyle w:val="Heading${p.heading.clamp(1, 6)}"/>');
    if (p.pageBreakBefore) pp.write('<w:pageBreakBefore/>');
    pp.write('<w:spacing w:before="${(p.spaceBefore * 20).round()}" w:after="${(p.spaceAfter * 20).round()}"/>');
    if (p.listMark != null) {
      pp.write('<w:ind w:left="${((p.indentLeft + 18) * 20).round()}" w:hanging="360"/>');
    } else if (p.indentLeft != 0 || p.indentFirst != 0) {
      pp.write('<w:ind w:left="${(p.indentLeft * 20).round()}" w:firstLine="${(p.indentFirst * 20).round()}"/>');
    }
    if (p.align != DAlign.left) pp.write('<w:jc w:val="${jc(p.align)}"/>');
    final body = StringBuffer();
    if (p.listMark != null) body.write(runXml(DRun('${p.listMark}\t')));
    for (final r in p.runs) {
      body.write(runXml(r));
    }
    return '<w:p><w:pPr>$pp</w:pPr>$body</w:p>';
  }

  String blockXml(DBlock b) => switch (b) {
        DPara p => paraXml(p),
        DImage im => imageXml(im),
        DPageBreak() => '<w:p><w:r><w:br w:type="page"/></w:r></w:p>',
        DTable t => tableXml(t, blockXml),
      };

  final body = StringBuffer();
  for (final b in blocks) {
    body.write(blockXml(b));
  }
  final pgW = a4 ? 11906 : 12240, pgH = a4 ? 16838 : 15840;
  final doc = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" '
      'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
      'xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing">'
      '<w:body>$body<w:sectPr><w:pgSz w:w="$pgW" w:h="$pgH"/>'
      '<w:pgMar w:top="1134" w:right="1134" w:bottom="1134" w:left="1134" w:header="708" w:footer="708" w:gutter="0"/></w:sectPr>'
      '</w:body></w:document>';

  final sz = (bodySize * 2).round();
  String head(int n, int size) =>
      '<w:style w:type="paragraph" w:styleId="Heading$n"><w:name w:val="heading $n"/><w:basedOn w:val="Normal"/><w:next w:val="Normal"/>'
      '<w:pPr><w:keepNext/><w:outlineLvl w:val="${n - 1}"/></w:pPr><w:rPr><w:b/><w:sz w:val="$size"/></w:rPr></w:style>';
  final styles = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<w:styles xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
      '<w:docDefaults><w:rPrDefault><w:rPr><w:rFonts w:ascii="Calibri" w:hAnsi="Calibri" w:eastAsia="Calibri" w:cs="Calibri"/>'
      '<w:sz w:val="$sz"/><w:szCs w:val="$sz"/></w:rPr></w:rPrDefault></w:docDefaults>'
      '<w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/></w:style>'
      '${head(1, 36)}${head(2, 30)}${head(3, 26)}${head(4, 24)}${head(5, 22)}${head(6, 22)}</w:styles>';

  final contentTypes = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Default Extension="jpeg" ContentType="image/jpeg"/><Default Extension="png" ContentType="image/png"/>'
      '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
      '<Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>'
      '</Types>';
  const rootRels = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>'
      '</Relationships>';
  final docRels = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rIdStyles" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
      '$rels</Relationships>';

  final zip = Archive()
    ..addFile(ArchiveFile.string('[Content_Types].xml', contentTypes))
    ..addFile(ArchiveFile.string('_rels/.rels', rootRels))
    ..addFile(ArchiveFile.string('word/document.xml', doc))
    ..addFile(ArchiveFile.string('word/styles.xml', styles))
    ..addFile(ArchiveFile.string('word/_rels/document.xml.rels', docRels));
  media.forEach((n, b) => zip.addFile(ArchiveFile.bytes('word/media/$n', b)));
  return Uint8List.fromList(ZipEncoder().encode(zip));
}

String tableXml(DTable t, String Function(DBlock) blockXml) {
  final total = t.columnWidths.fold<double>(0, (a, b) => a + b);
  final grid = StringBuffer();
  for (final w in t.columnWidths) {
    grid.write('<w:gridCol w:w="${((w / (total == 0 ? 1 : total)) * 9638).round()}"/>');
  }
  final rows = StringBuffer();
  for (final row in t.rows) {
    rows.write('<w:tr>');
    for (var c = 0; c < row.length; c++) {
      final w = ((t.columnWidths[c.clamp(0, t.columnWidths.length - 1)] / (total == 0 ? 1 : total)) * 9638).round();
      final inner = StringBuffer();
      for (final b in row[c]) {
        inner.write(blockXml(b));
      }
      if (inner.isEmpty) inner.write('<w:p/>');
      rows.write('<w:tc><w:tcPr><w:tcW w:w="$w" w:type="dxa"/></w:tcPr>$inner</w:tc>');
    }
    rows.write('</w:tr>');
  }
  return '<w:tbl><w:tblPr><w:tblW w:w="0" w:type="auto"/><w:tblBorders>'
      '<w:top w:val="single" w:sz="4" w:color="808080"/><w:left w:val="single" w:sz="4" w:color="808080"/>'
      '<w:bottom w:val="single" w:sz="4" w:color="808080"/><w:right w:val="single" w:sz="4" w:color="808080"/>'
      '<w:insideH w:val="single" w:sz="4" w:color="808080"/><w:insideV w:val="single" w:sz="4" w:color="808080"/>'
      '</w:tblBorders></w:tblPr><w:tblGrid>$grid</w:tblGrid>$rows</w:tbl><w:p/>';
}
