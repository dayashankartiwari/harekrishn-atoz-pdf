import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'ocr_table.dart' show TextSeg;

/// One slide: the page picture, and the words found on it (kept as invisible text so they can be searched and copied).
class PptxSlide {
  PptxSlide({required this.image, required this.png, required this.width, required this.height, this.lines = const []});

  final Uint8List image;
  final bool png;
  final int width;
  final int height;
  final List<TextSeg> lines;
}

String _esc(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '');

const _head = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>';
const _nsP = 'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
    'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
    'xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main"';
const _rel = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';

/// Writes a PowerPoint file with one slide per page picture. Plain Dart, no UI.
Uint8List buildPptx(List<PptxSlide> slides) {
  if (slides.isEmpty) throw ArgumentError('No slides');
  final first = slides.first;
  final aspect = first.width / first.height;
  final int cx, cy;
  if (aspect >= 1) {
    cx = 12192000;
    cy = (cx / aspect).round();
  } else {
    cy = 9144000;
    cx = (cy * aspect).round();
  }
  final a = Archive();
  void add(String path, String xml) => a.addFile(ArchiveFile.bytes(path, utf8.encode(xml)));

  final n = slides.length;
  add('[Content_Types].xml',
      '$_head<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Default Extension="jpeg" ContentType="image/jpeg"/>'
      '<Default Extension="png" ContentType="image/png"/>'
      '<Override PartName="/ppt/presentation.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.presentation.main+xml"/>'
      '<Override PartName="/ppt/slideMasters/slideMaster1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideMaster+xml"/>'
      '<Override PartName="/ppt/slideLayouts/slideLayout1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideLayout+xml"/>'
      '<Override PartName="/ppt/theme/theme1.xml" ContentType="application/vnd.openxmlformats-officedocument.theme+xml"/>'
      '<Override PartName="/ppt/presProps.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.presProps+xml"/>'
      '<Override PartName="/ppt/viewProps.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.viewProps+xml"/>'
      '<Override PartName="/ppt/tableStyles.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.tableStyles+xml"/>'
      '${[for (var i = 1; i <= n; i++) '<Override PartName="/ppt/slides/slide$i.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slide+xml"/>'].join()}'
      '</Types>');
  add('_rels/.rels',
      '$_head<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="$_rel/officeDocument" Target="ppt/presentation.xml"/></Relationships>');
  add('ppt/presentation.xml',
      '$_head<p:presentation $_nsP>'
      '<p:sldMasterIdLst><p:sldMasterId id="2147483648" r:id="rId1"/></p:sldMasterIdLst>'
      '<p:sldIdLst>${[for (var i = 1; i <= n; i++) '<p:sldId id="${255 + i}" r:id="rId${i + 1}"/>'].join()}</p:sldIdLst>'
      '<p:sldSz cx="$cx" cy="$cy"/><p:notesSz cx="6858000" cy="9144000"/></p:presentation>');
  add('ppt/_rels/presentation.xml.rels',
      '$_head<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="$_rel/slideMaster" Target="slideMasters/slideMaster1.xml"/>'
      '${[for (var i = 1; i <= n; i++) '<Relationship Id="rId${i + 1}" Type="$_rel/slide" Target="slides/slide$i.xml"/>'].join()}'
      '<Relationship Id="rId${n + 2}" Type="$_rel/theme" Target="theme/theme1.xml"/>'
      '<Relationship Id="rId${n + 3}" Type="$_rel/presProps" Target="presProps.xml"/>'
      '<Relationship Id="rId${n + 4}" Type="$_rel/viewProps" Target="viewProps.xml"/>'
      '<Relationship Id="rId${n + 5}" Type="$_rel/tableStyles" Target="tableStyles.xml"/></Relationships>');
  add('ppt/presProps.xml', '$_head<p:presentationPr $_nsP/>');
  add('ppt/viewProps.xml', '$_head<p:viewPr $_nsP/>');
  add('ppt/tableStyles.xml', '$_head<a:tblStyleLst xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" def="{5C22544A-7EE6-4342-B048-85BDC9FD1C3A}"/>');
  add('ppt/slideMasters/slideMaster1.xml',
      '$_head<p:sldMaster $_nsP><p:cSld><p:bg><p:bgRef idx="1001"><a:schemeClr val="bg1"/></p:bgRef></p:bg>'
      '<p:spTree><p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>'
      '<p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr></p:spTree></p:cSld>'
      '<p:clrMap bg1="lt1" tx1="dk1" bg2="lt2" tx2="dk2" accent1="accent1" accent2="accent2" accent3="accent3" accent4="accent4" accent5="accent5" accent6="accent6" hlink="hlink" folHlink="folHlink"/>'
      '<p:sldLayoutIdLst><p:sldLayoutId id="2147483649" r:id="rId1"/></p:sldLayoutIdLst>'
      '<p:txStyles><p:titleStyle/><p:bodyStyle/><p:otherStyle/></p:txStyles></p:sldMaster>');
  add('ppt/slideMasters/_rels/slideMaster1.xml.rels',
      '$_head<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="$_rel/slideLayout" Target="../slideLayouts/slideLayout1.xml"/>'
      '<Relationship Id="rId2" Type="$_rel/theme" Target="../theme/theme1.xml"/></Relationships>');
  add('ppt/slideLayouts/slideLayout1.xml',
      '$_head<p:sldLayout $_nsP type="blank" preserve="1"><p:cSld name="Blank"><p:spTree>'
      '<p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>'
      '<p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>'
      '</p:spTree></p:cSld><p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sldLayout>');
  add('ppt/slideLayouts/_rels/slideLayout1.xml.rels',
      '$_head<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="$_rel/slideMaster" Target="../slideMasters/slideMaster1.xml"/></Relationships>');
  add('ppt/theme/theme1.xml', _theme);

  for (var i = 0; i < n; i++) {
    final s = slides[i];
    final ext = s.png ? 'png' : 'jpeg';
    a.addFile(ArchiveFile.bytes('ppt/media/image${i + 1}.$ext', s.image));
    // The picture is fitted inside the slide and centred.
    final fit = (cx / s.width) < (cy / s.height) ? cx / s.width : cy / s.height;
    final pw = (s.width * fit).round(), ph = (s.height * fit).round();
    final ox = ((cx - pw) / 2).round(), oy = ((cy - ph) / 2).round();
    final text = StringBuffer();
    var id = 3;
    for (final l in s.lines) {
      final x = ox + (l.l * fit).round(), y = oy + (l.t * fit).round();
      final w = ((l.r - l.l) * fit).round().clamp(1, cx), h = ((l.b - l.t) * fit).round().clamp(1, cy);
      final size = ((h / 12700) * 0.8 * 100).round().clamp(100, 4000);
      text.write('<p:sp><p:nvSpPr><p:cNvPr id="${id++}" name="Text ${id - 3}"/><p:cNvSpPr txBox="1"/><p:nvPr/></p:nvSpPr>'
          '<p:spPr><a:xfrm><a:off x="$x" y="$y"/><a:ext cx="$w" cy="$h"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom><a:noFill/></p:spPr>'
          '<p:txBody><a:bodyPr wrap="none" lIns="0" tIns="0" rIns="0" bIns="0"/><a:lstStyle/><a:p><a:r>'
          '<a:rPr lang="en-US" sz="$size"><a:solidFill><a:srgbClr val="000000"><a:alpha val="0"/></a:srgbClr></a:solidFill></a:rPr>'
          '<a:t>${_esc(l.text)}</a:t></a:r></a:p></p:txBody></p:sp>');
    }
    add('ppt/slides/slide${i + 1}.xml',
        '$_head<p:sld $_nsP><p:cSld><p:spTree>'
        '<p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>'
        '<p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>'
        '<p:pic><p:nvPicPr><p:cNvPr id="2" name="Page ${i + 1}"/><p:cNvPicPr><a:picLocks noChangeAspect="1"/></p:cNvPicPr><p:nvPr/></p:nvPicPr>'
        '<p:blipFill><a:blip r:embed="rId2"/><a:stretch><a:fillRect/></a:stretch></p:blipFill>'
        '<p:spPr><a:xfrm><a:off x="$ox" y="$oy"/><a:ext cx="$pw" cy="$ph"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></p:spPr></p:pic>'
        '$text</p:spTree></p:cSld><p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sld>');
    add('ppt/slides/_rels/slide${i + 1}.xml.rels',
        '$_head<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="$_rel/slideLayout" Target="../slideLayouts/slideLayout1.xml"/>'
        '<Relationship Id="rId2" Type="$_rel/image" Target="../media/image${i + 1}.$ext"/></Relationships>');
  }
  return Uint8List.fromList(ZipEncoder().encode(a));
}

const _theme = '$_head<a:theme xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" name="ScanFam"><a:themeElements>'
    '<a:clrScheme name="ScanFam"><a:dk1><a:srgbClr val="000000"/></a:dk1><a:lt1><a:srgbClr val="FFFFFF"/></a:lt1>'
    '<a:dk2><a:srgbClr val="1F2A44"/></a:dk2><a:lt2><a:srgbClr val="EEF2FB"/></a:lt2>'
    '<a:accent1><a:srgbClr val="4F6FE8"/></a:accent1><a:accent2><a:srgbClr val="7B5CE0"/></a:accent2>'
    '<a:accent3><a:srgbClr val="1FA37A"/></a:accent3><a:accent4><a:srgbClr val="E8A33D"/></a:accent4>'
    '<a:accent5><a:srgbClr val="D6477A"/></a:accent5><a:accent6><a:srgbClr val="3AA0D8"/></a:accent6>'
    '<a:hlink><a:srgbClr val="2A55D6"/></a:hlink><a:folHlink><a:srgbClr val="6B3FD0"/></a:folHlink></a:clrScheme>'
    '<a:fontScheme name="ScanFam"><a:majorFont><a:latin typeface="Calibri"/><a:ea typeface=""/><a:cs typeface=""/></a:majorFont>'
    '<a:minorFont><a:latin typeface="Calibri"/><a:ea typeface=""/><a:cs typeface=""/></a:minorFont></a:fontScheme>'
    '<a:fmtScheme name="ScanFam"><a:fillStyleLst><a:solidFill><a:schemeClr val="phClr"/></a:solidFill>'
    '<a:solidFill><a:schemeClr val="phClr"/></a:solidFill><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:fillStyleLst>'
    '<a:lnStyleLst><a:ln w="9525"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln>'
    '<a:ln w="25400"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln>'
    '<a:ln w="38100"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln></a:lnStyleLst>'
    '<a:effectStyleLst><a:effectStyle><a:effectLst/></a:effectStyle><a:effectStyle><a:effectLst/></a:effectStyle><a:effectStyle><a:effectLst/></a:effectStyle></a:effectStyleLst>'
    '<a:bgFillStyleLst><a:solidFill><a:schemeClr val="phClr"/></a:solidFill><a:solidFill><a:schemeClr val="phClr"/></a:solidFill><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:bgFillStyleLst>'
    '</a:fmtScheme></a:themeElements></a:theme>';
