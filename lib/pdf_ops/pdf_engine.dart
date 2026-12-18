import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart' show Color, Offset, Rect;

/// Exception thrown when a PDF cannot be safely modified without losing fidelity
/// or when no identifiable watermark object exists.
class PdfOpException implements Exception {
  const PdfOpException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Isolate-offloaded PDF inspection to keep the UI thread responsive.
Future<PdfInspectInfo> inspectPdfAsync(Uint8List pdfBytes) =>
    compute(_inspectPdfWorker, pdfBytes);

PdfInspectInfo _inspectPdfWorker(Uint8List bytes) => inspectPdf(bytes);

/// Isolate-offloaded PDF split.
Future<List<Uint8List>> splitPdfAsync(
  Uint8List pdfBytes,
  List<List<int>> pageGroups,
) => compute(_splitPdfWorker, (pdfBytes, pageGroups));

List<Uint8List> _splitPdfWorker((Uint8List, List<List<int>>) args) =>
    splitPdf(args.$1, args.$2);

/// Isolate-offloaded PDF reorder.
Future<Uint8List> reorderPdfAsync(Uint8List pdfBytes, List<int> newOrder) =>
    compute(_reorderPdfWorker, (pdfBytes, newOrder));

Uint8List _reorderPdfWorker((Uint8List, List<int>) args) =>
    reorderPdf(args.$1, args.$2);

/// Isolate-offloaded watermark addition using primitive/transferable arguments
/// so no UI objects cross isolate boundaries.
Future<Uint8List> addWatermarkToPdfAsync(
  Uint8List pdfBytes,
  WatermarkSpec spec, {
  Set<int>? targetPages,
}) => compute(_addWatermarkWorker, (
  pdfBytes,
  spec.text,
  spec.logoPng,
  spec.color.toARGB32(),
  spec.fontSize,
  spec.opacity,
  spec.angleDeg,
  spec.placement.index,
  spec.tiled,
  targetPages?.toList(),
));

Uint8List _addWatermarkWorker(
  (
    Uint8List,
    String,
    Uint8List?,
    int,
    double,
    double,
    double,
    int,
    bool,
    List<int>?,
  )
  args,
) => addWatermarkToPdf(
  args.$1,
  WatermarkSpec(
    text: args.$2,
    logoPng: args.$3,
    color: Color(args.$4),
    fontSize: args.$5,
    opacity: args.$6,
    angleDeg: args.$7,
    placement: WatermarkPlacement.values[args.$8],
    tiled: args.$9,
  ),
  targetPages: args.$10?.toSet(),
);

/// Isolate-offloaded watermark removal.
Future<Uint8List> removeWatermarkFromPdfAsync(
  Uint8List pdfBytes, {
  required List<String> watermarkIds,
  Set<int>? targetPages,
}) => compute(_removeWatermarkWorker, (
  pdfBytes,
  watermarkIds,
  targetPages?.toList(),
));

Uint8List _removeWatermarkWorker((Uint8List, List<String>, List<int>?) args) =>
    removeWatermarkFromPdf(
      args.$1,
      watermarkIds: args.$2,
      targetPages: args.$3?.toSet(),
    );

class PdfInspectInfo {
  const PdfInspectInfo({
    required this.pageCount,
    required this.isEncrypted,
    required this.hasDigitalSignature,
    required this.watermarks,
  });

  final int pageCount;
  final bool isEncrypted;
  final bool hasDigitalSignature;
  final List<DetectedWatermark> watermarks;
}

enum WatermarkPlacement { center, top, bottom }

class WatermarkSpec {
  const WatermarkSpec({
    this.text = 'CONFIDENTIAL',
    this.logoPng,
    this.color = const Color(0xFF4338E0),
    this.fontSize = 36,
    this.opacity = 0.28,
    this.angleDeg = -32,
    this.placement = WatermarkPlacement.center,
    this.tiled = false,
  });

  final String text;
  final Uint8List? logoPng;
  final Color color;
  final double fontSize;
  final double opacity;
  final double angleDeg;
  final WatermarkPlacement placement;
  final bool tiled;
}

class DetectedWatermark {
  const DetectedWatermark({
    required this.id,
    required this.label,
    required this.pages,
    required this.isScantra,
  });

  final String id;
  final String label;
  final Set<int> pages; // 0-based page indices
  final bool isScantra;
}

/// Inspects a PDF for page count, encryption, digital signatures, and identifiable watermarks.
PdfInspectInfo inspectPdf(Uint8List bytes) {
  final doc = _ParsedPdf.parse(bytes);
  final watermarks = _findWatermarks(doc);
  return PdfInspectInfo(
    pageCount: doc.pageObjNums.length,
    isEncrypted: doc.isEncrypted,
    hasDigitalSignature: doc.hasDigitalSignature,
    watermarks: watermarks,
  );
}

/// Splits [pdfBytes] into multiple standalone PDFs according to 0-based [pageGroups].
/// Preserves text, vectors, dimensions, page rotation, annotations, and links.
List<Uint8List> splitPdf(Uint8List pdfBytes, List<List<int>> pageGroups) {
  if (pageGroups.isEmpty) {
    throw const PdfOpException('No output page groups selected.');
  }
  final doc = _ParsedPdf.parse(pdfBytes);
  if (doc.isEncrypted) {
    throw const PdfOpException('Unlock this PDF before splitting.');
  }
  if (doc.pageObjNums.length <= 1) {
    throw const PdfOpException('A single-page PDF cannot be split.');
  }
  for (final group in pageGroups) {
    if (group.isEmpty) {
      throw const PdfOpException('Page groups cannot be empty.');
    }
    for (final p in group) {
      if (p < 0 || p >= doc.pageObjNums.length) {
        throw PdfOpException(
          'Page ${p + 1} is out of bounds (1-${doc.pageObjNums.length}).',
        );
      }
    }
  }
  return [
    for (final group in pageGroups)
      doc.buildSubsetPdf([for (final p in group) doc.pageObjNums[p]]),
  ];
}

/// Reorders [pdfBytes] according to 0-based [newOrder] permutation.
/// Preserves every page's text, vectors, dimensions, rotation, annotations, and links.
Uint8List reorderPdf(Uint8List pdfBytes, List<int> newOrder) {
  final doc = _ParsedPdf.parse(pdfBytes);
  if (doc.isEncrypted) {
    throw const PdfOpException('Unlock this PDF before reordering.');
  }
  final n = doc.pageObjNums.length;
  if (newOrder.length != n || newOrder.toSet().length != n) {
    throw const PdfOpException(
      'Reordered pages must include every page exactly once.',
    );
  }
  for (final p in newOrder) {
    if (p < 0 || p >= n) {
      throw PdfOpException('Invalid page index ${p + 1}.');
    }
  }
  return doc.buildSubsetPdf([for (final p in newOrder) doc.pageObjNums[p]]);
}

/// Adds a separately identifiable watermark object (`/ScantraWM_<id>`) to [targetPages].
/// Survives sharing, external viewers, printing, and fresh reimport without app metadata.
Uint8List addWatermarkToPdf(
  Uint8List pdfBytes,
  WatermarkSpec spec, {
  Set<int>? targetPages,
}) {
  final doc = _ParsedPdf.parse(pdfBytes);
  if (doc.isEncrypted) {
    throw const PdfOpException('Unlock this PDF before adding a watermark.');
  }
  if (spec.logoPng == null && spec.text.trim().isEmpty) {
    throw const PdfOpException('Enter watermark text or choose a logo.');
  }
  final pages =
      targetPages ??
      Set<int>.from(List.generate(doc.pageObjNums.length, (i) => i));
  if (pages.isEmpty) {
    throw const PdfOpException('Select at least one page.');
  }

  // Pick a unique Scantra watermark ID not already present in the PDF
  final existing = _findWatermarks(doc).map((w) => w.id).toSet();
  var idx = 1;
  while (existing.contains('ScantraWM_$idx')) {
    idx++;
  }
  final wmName = 'ScantraWM_$idx';

  // Prepare optional logo image XObject
  int? imgObjNum;
  int imgW = 0;
  int imgH = 0;
  if (spec.logoPng != null) {
    final decoded = img.decodeImage(spec.logoPng!);
    if (decoded == null) {
      throw const PdfOpException('Could not decode watermark logo image.');
    }
    imgW = decoded.width;
    imgH = decoded.height;
    final rgba = decoded.convert(numChannels: 4);
    final rgbBytes = Uint8List(imgW * imgH * 3);
    final alphaBytes = Uint8List(imgW * imgH);
    var ri = 0;
    var ai = 0;
    for (var y = 0; y < imgH; y++) {
      for (var x = 0; x < imgW; x++) {
        final px = rgba.getPixel(x, y);
        rgbBytes[ri++] = px.r.toInt();
        rgbBytes[ri++] = px.g.toInt();
        rgbBytes[ri++] = px.b.toInt();
        alphaBytes[ai++] = px.a.toInt();
      }
    }
    final smaskObjNum = doc.allocObjNum();
    doc.objects[smaskObjNum] = _PdfObject.stream(
      '<< /Type /XObject /Subtype /Image /Width $imgW /Height $imgH '
      '/ColorSpace /DeviceGray /BitsPerComponent 8 /Filter /FlateDecode >>',
      Uint8List.fromList(ZLibEncoder().encode(alphaBytes)),
    );
    imgObjNum = doc.allocObjNum();
    doc.objects[imgObjNum] = _PdfObject.stream(
      '<< /Type /XObject /Subtype /Image /Width $imgW /Height $imgH '
      '/ColorSpace /DeviceRGB /BitsPerComponent 8 /SMask $smaskObjNum 0 R /Filter /FlateDecode >>',
      Uint8List.fromList(ZLibEncoder().encode(rgbBytes)),
    );
  }

  // Shared ExtGState for opacity & Helvetica font
  final gsObjNum = doc.allocObjNum();
  final op = spec.opacity.clamp(0.05, 1.0).toStringAsFixed(3);
  doc.objects[gsObjNum] = _PdfObject.raw(
    '<< /Type /ExtGState /CA $op /ca $op /BM /Normal >>',
  );
  final fontObjNum = doc.allocObjNum();
  doc.objects[fontObjNum] = _PdfObject.raw(
    '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold >>',
  );

  for (final pIdx in pages) {
    if (pIdx < 0 || pIdx >= doc.pageObjNums.length) continue;
    final pageObjNum = doc.pageObjNums[pIdx];
    final pageObj = doc.objects[pageObjNum];
    if (pageObj == null) continue;

    final box = _resolvePageBox(doc, pageObj.body);
    final rotate = _readIntKey(pageObj.body, '/Rotate') ?? 0;

    // Build Form XObject for this page's box & rotation
    final formBody = _buildWatermarkFormStream(
      box: box,
      rotate: rotate,
      spec: spec,
      hasImage: imgObjNum != null,
      imgW: imgW,
      imgH: imgH,
    );
    final formRes = StringBuffer('<< /ExtGState << /WMGS $gsObjNum 0 R >> ');
    if (imgObjNum != null) {
      formRes.write('/XObject << /WMLogo $imgObjNum 0 R >> ');
    } else {
      formRes.write('/Font << /WMFont $fontObjNum 0 R >> ');
    }
    formRes.write('>>');

    final formObjNum = doc.allocObjNum();
    final safeLabel = _escapePdfLiteral(
      spec.logoPng != null ? 'Logo watermark' : spec.text.trim(),
    );
    doc.objects[formObjNum] = _PdfObject.stream(
      '<< /Type /XObject /Subtype /Form /FormType 1 '
      '/BBox [${box.left} ${box.top} ${box.right} ${box.bottom}] '
      '/ScantraWM ($safeLabel) /Resources $formRes /Filter /FlateDecode >>',
      Uint8List.fromList(ZLibEncoder().encode(utf8.encode(formBody))),
    );

    // Append content stream invoking /ScantraWM_<id>
    final invStream = Uint8List.fromList(utf8.encode('q /$wmName Do Q\n'));
    final invObjNum = doc.allocObjNum();
    doc.objects[invObjNum] = _PdfObject.stream(
      '<< /Length ${invStream.length} >>',
      invStream,
    );

    // Update page /Resources /XObject and /Contents without touching existing streams
    var updatedBody = _addXObjectToPage(doc, pageObj.body, wmName, formObjNum);
    updatedBody = _appendContentToPage(doc, updatedBody, invObjNum);
    doc.objects[pageObjNum] = _PdfObject.raw(updatedBody);
  }

  return doc.serialize();
}

/// Removes only the selected [watermarkIds] on [targetPages] while preserving all
/// other marks, signatures, body text, logos, and underlying artwork.
Uint8List removeWatermarkFromPdf(
  Uint8List pdfBytes, {
  required List<String> watermarkIds,
  Set<int>? targetPages,
}) {
  final doc = _ParsedPdf.parse(pdfBytes);
  if (doc.isEncrypted) {
    throw const PdfOpException('Unlock this PDF before removing watermarks.');
  }
  final detected = _findWatermarks(doc);
  if (detected.isEmpty) {
    throw const PdfOpException(
      'No removable watermark found. Try the original document.',
    );
  }
  final idSet = watermarkIds.toSet();
  final pages =
      targetPages ??
      Set<int>.from(List.generate(doc.pageObjNums.length, (i) => i));
  var removedAny = false;

  for (final pIdx in pages) {
    if (pIdx < 0 || pIdx >= doc.pageObjNums.length) continue;
    final pageObjNum = doc.pageObjNums[pIdx];
    final pageObj = doc.objects[pageObjNum];
    if (pageObj == null) continue;

    var body = pageObj.body;
    var pageChanged = false;

    // 1. Strip invocations of matching XObject names from page /Contents
    final matchingNames = _matchingPageXObjects(doc, body, idSet);
    if (matchingNames.isNotEmpty) {
      for (final xName in matchingNames) {
        body = _removeXObjectRefFromPage(doc, body, xName);
      }
      _stripDoCallsFromPageContents(doc, body, matchingNames);
      pageChanged = true;
      removedAny = true;
    }

    // 2. Strip /Watermark annotations on this page if matching
    if (idSet.contains('WatermarkAnnotation')) {
      final stripped = _removeWatermarkAnnotsFromPage(doc, body);
      if (stripped != body) {
        body = stripped;
        pageChanged = true;
        removedAny = true;
      }
    }

    if (pageChanged) {
      doc.objects[pageObjNum] = _PdfObject.raw(body);
    }
  }

  if (!removedAny) {
    throw const PdfOpException(
      'No removable watermark found on the selected pages.',
    );
  }
  return doc.serialize();
}

// ---------------------------------------------------------------------------
// Watermark detection & stream helpers
// ---------------------------------------------------------------------------

List<DetectedWatermark> _findWatermarks(_ParsedPdf doc) {
  final byId = <String, ({String label, Set<int> pages, bool isScantra})>{};

  for (var pIdx = 0; pIdx < doc.pageObjNums.length; pIdx++) {
    final pageObj = doc.objects[doc.pageObjNums[pIdx]];
    if (pageObj == null) continue;

    // Check /Resources -> /XObject entries
    final xobjs = _resolveXObjectMap(doc, pageObj.body);
    for (final entry in xobjs.entries) {
      final name = entry.key;
      final obj = doc.objects[entry.value];
      if (obj == null) continue;
      final isScantra =
          name.startsWith('ScantraWM_') || obj.body.contains('/ScantraWM');
      final isThirdPartyWm =
          !isScantra &&
          (name.toLowerCase().contains('watermark') ||
              obj.body.contains('/Type /Watermark') ||
              obj.body.contains('/Watermark'));
      if (!isScantra && !isThirdPartyWm) continue;

      final label = isScantra
          ? (_extractPdfLiteral(obj.body, '/ScantraWM') ?? name)
          : 'Watermark ($name)';
      final prev = byId[name];
      if (prev == null) {
        byId[name] = (label: label, pages: {pIdx}, isScantra: isScantra);
      } else {
        prev.pages.add(pIdx);
      }
    }

    // Check /Annots for /Subtype /Watermark
    final annotObjs = _resolveRefList(doc, pageObj.body, '/Annots');
    for (final aNum in annotObjs) {
      final aObj = doc.objects[aNum];
      if (aObj != null && aObj.body.contains('/Subtype /Watermark')) {
        final prev = byId['WatermarkAnnotation'];
        if (prev == null) {
          byId['WatermarkAnnotation'] = (
            label: 'Watermark annotation',
            pages: {pIdx},
            isScantra: false,
          );
        } else {
          prev.pages.add(pIdx);
        }
      }
    }
  }

  return [
    for (final e in byId.entries)
      DetectedWatermark(
        id: e.key,
        label: e.value.label,
        pages: e.value.pages,
        isScantra: e.value.isScantra,
      ),
  ];
}

Set<String> _matchingPageXObjects(
  _ParsedPdf doc,
  String pageBody,
  Set<String> idSet,
) {
  final xobjs = _resolveXObjectMap(doc, pageBody);
  return {
    for (final k in xobjs.keys)
      if (idSet.contains(k)) k,
  };
}

String _buildWatermarkFormStream({
  required Rect box,
  required int rotate,
  required WatermarkSpec spec,
  required bool hasImage,
  required int imgW,
  required int imgH,
}) {
  final sb = StringBuffer('q\n/WMGS gs\n');
  final w = box.width;
  final h = box.height;
  final cx = box.left + w / 2;
  final cy = box.top + h / 2;
  final effectiveAngleDeg = spec.angleDeg - rotate;
  final rad = effectiveAngleDeg * math.pi / 180.0;
  final cosA = math.cos(rad);
  final sinA = math.sin(rad);

  final r = (spec.color.r).toStringAsFixed(3);
  final g = (spec.color.g).toStringAsFixed(3);
  final b = (spec.color.b).toStringAsFixed(3);

  List<Offset> anchors;
  if (spec.tiled) {
    final stepX = math.max(140.0, w / 2.4);
    final stepY = math.max(120.0, h / 3.2);
    anchors = [
      for (var y = box.top + stepY * 0.4; y < box.bottom; y += stepY)
        for (var x = box.left + stepX * 0.4; x < box.right; x += stepX)
          Offset(x, y),
    ];
  } else {
    final yAnchor = switch (spec.placement) {
      WatermarkPlacement.top => box.top + h * 0.80,
      WatermarkPlacement.bottom => box.top + h * 0.20,
      WatermarkPlacement.center => cy,
    };
    anchors = [Offset(cx, yAnchor)];
  }

  for (final pt in anchors) {
    if (hasImage) {
      final targetW = spec.tiled
          ? math.min(w, h) * 0.22
          : math.min(w, h) * 0.36;
      final targetH = imgW == 0 ? targetW : targetW * (imgH / imgW);
      sb.writeln(
        'q ${cosA.toStringAsFixed(4)} ${sinA.toStringAsFixed(4)} '
        '${(-sinA).toStringAsFixed(4)} ${cosA.toStringAsFixed(4)} '
        '${pt.dx.toStringAsFixed(2)} ${pt.dy.toStringAsFixed(2)} cm',
      );
      sb.writeln(
        '${targetW.toStringAsFixed(2)} 0 0 ${targetH.toStringAsFixed(2)} '
        '${(-targetW / 2).toStringAsFixed(2)} ${(-targetH / 2).toStringAsFixed(2)} cm',
      );
      sb.writeln('/WMLogo Do Q');
    } else {
      final txt = spec.text.trim();
      final fSize = spec.tiled
          ? (spec.fontSize * 0.68).clamp(12.0, 48.0)
          : spec.fontSize;
      final estW = txt.length * fSize * 0.52;
      sb.writeln('BT');
      sb.writeln('/WMFont ${fSize.toStringAsFixed(1)} Tf');
      sb.writeln('$r $g $b rg');
      final dx = pt.dx - (estW / 2) * cosA + (fSize * 0.35) * sinA;
      final dy = pt.dy - (estW / 2) * sinA - (fSize * 0.35) * cosA;
      sb.writeln(
        '${cosA.toStringAsFixed(4)} ${sinA.toStringAsFixed(4)} '
        '${(-sinA).toStringAsFixed(4)} ${cosA.toStringAsFixed(4)} '
        '${dx.toStringAsFixed(2)} ${dy.toStringAsFixed(2)} Tm',
      );
      sb.writeln('(${_escapePdfLiteral(txt)}) Tj');
      sb.writeln('ET');
    }
  }
  sb.writeln('Q');
  return sb.toString();
}

String _escapePdfLiteral(String s) => s
    .replaceAll('\\', '\\\\')
    .replaceAll('(', '\\(')
    .replaceAll(')', '\\)')
    .replaceAll('\r', ' ')
    .replaceAll('\n', ' ');

String? _extractPdfLiteral(String dict, String key) {
  final idx = dict.indexOf(key);
  if (idx < 0) return null;
  final open = dict.indexOf('(', idx + key.length);
  if (open < 0 || open - (idx + key.length) > 12) return null;
  final close = dict.indexOf(')', open + 1);
  if (close < 0) return null;
  return dict.substring(open + 1, close);
}

// ---------------------------------------------------------------------------
// Minimal Pure-Dart PDF Parser & Serializer (preserves objects, streams, links)
// ---------------------------------------------------------------------------

class _PdfObject {
  _PdfObject.raw(this.body) : stream = null;
  _PdfObject.stream(this.body, this.stream);

  String body;
  Uint8List? stream;

  Uint8List? decodedStream() {
    final s = stream;
    if (s == null) return null;
    if (body.contains('/FlateDecode')) {
      try {
        return Uint8List.fromList(ZLibDecoder().decodeBytes(s));
      } catch (_) {
        return s;
      }
    }
    return s;
  }
}

class _ParsedPdf {
  _ParsedPdf({
    required this.objects,
    required this.rootObjNum,
    required this.pageObjNums,
    required this.isEncrypted,
    required this.hasDigitalSignature,
  });

  final Map<int, _PdfObject> objects;
  final int rootObjNum;
  final List<int> pageObjNums;
  final bool isEncrypted;
  final bool hasDigitalSignature;

  int _nextObjNum = 0;

  int allocObjNum() {
    if (_nextObjNum == 0) {
      _nextObjNum = objects.keys.isEmpty
          ? 1
          : objects.keys.reduce(math.max) + 1;
    }
    return _nextObjNum++;
  }

  static _ParsedPdf parse(Uint8List bytes) {
    final text = latin1.decode(bytes, allowInvalid: true);
    if (!text.contains('%PDF-')) {
      throw const PdfOpException('Selected file is not a valid PDF document.');
    }
    final objects = <int, _PdfObject>{};
    final objReg = RegExp(r'(\d+)\s+(\d+)\s+obj\b');
    var pos = 0;

    while (true) {
      final m = objReg.firstMatch(text.substring(pos));
      if (m == null) break;
      final objNum = int.parse(m.group(1)!);
      final bodyStart = pos + m.end;
      final endObjIdx = text.indexOf('endobj', bodyStart);
      if (endObjIdx < 0) break;

      final rawSegment = text.substring(bodyStart, endObjIdx);
      final streamKeywordIdx = rawSegment.indexOf('stream');
      if (streamKeywordIdx >= 0) {
        final dictPart = rawSegment.substring(0, streamKeywordIdx).trim();
        var sStart = bodyStart + streamKeywordIdx + 6;
        if (sStart < bytes.length && bytes[sStart] == 0x0D) sStart++;
        if (sStart < bytes.length && bytes[sStart] == 0x0A) sStart++;

        var sEnd = text.lastIndexOf('endstream', endObjIdx);
        if (sEnd < 0) {
          pos = endObjIdx + 6;
          continue;
        }
        var streamEndByte = sEnd;
        if (streamEndByte > sStart && bytes[streamEndByte - 1] == 0x0A) {
          streamEndByte--;
        }
        if (streamEndByte > sStart && bytes[streamEndByte - 1] == 0x0D) {
          streamEndByte--;
        }
        final streamBytes = bytes.sublist(
          sStart,
          math.max(sStart, streamEndByte),
        );
        objects[objNum] = _PdfObject.stream(dictPart, streamBytes);
      } else {
        objects[objNum] = _PdfObject.raw(rawSegment.trim());
      }
      pos = endObjIdx + 6;
    }

    // Unpack /ObjStm compressed object streams (PDF 1.5+)
    for (final obj in objects.values.toList()) {
      if (obj.stream != null && obj.body.contains('/Type /ObjStm')) {
        _unpackObjStm(obj, objects);
      }
    }

    final isEncrypted =
        text.contains('/Encrypt ') &&
        objects.values.any((o) => o.body.contains('/Filter /Standard'));
    final hasSig = objects.values.any(
      (o) => o.body.contains('/Type /Sig') && o.body.contains('/ByteRange'),
    );

    final rootMatch = RegExp(r'/Root\s+(\d+)\s+\d+\s+R')
        .allMatches(text)
        .lastOrNull;
    var rootObjNum = rootMatch != null ? int.parse(rootMatch.group(1)!) : 0;
    if (rootObjNum == 0) {
      for (final e in objects.entries) {
        if (e.value.body.contains('/Type /Catalog')) {
          rootObjNum = e.key;
          break;
        }
      }
    }
    if (rootObjNum == 0 || !objects.containsKey(rootObjNum)) {
      throw const PdfOpException('Could not locate PDF document catalog.');
    }

    final rootObj = objects[rootObjNum]!;
    final pagesRootMatch = RegExp(r'/Pages\s+(\d+)\s+\d+\s+R')
        .firstMatch(rootObj.body);
    if (pagesRootMatch == null) {
      throw const PdfOpException('Could not locate PDF pages tree.');
    }
    final pagesRootNum = int.parse(pagesRootMatch.group(1)!);
    final pageObjNums = <int>[];
    _collectPages(objects, pagesRootNum, pageObjNums, <int>{});
    if (pageObjNums.isEmpty) {
      throw const PdfOpException('PDF contains no pages.');
    }

    return _ParsedPdf(
      objects: objects,
      rootObjNum: rootObjNum,
      pageObjNums: pageObjNums,
      isEncrypted: isEncrypted,
      hasDigitalSignature: hasSig,
    );
  }

  static void _unpackObjStm(_PdfObject stmObj, Map<int, _PdfObject> objects) {
    final decoded = stmObj.decodedStream();
    if (decoded == null) return;
    final first = _readIntKey(stmObj.body, '/First') ?? 0;
    final n = _readIntKey(stmObj.body, '/N') ?? 0;
    if (first <= 0 || n <= 0 || first > decoded.length) return;
    final header = latin1
        .decode(decoded.sublist(0, first), allowInvalid: true)
        .trim()
        .split(RegExp(r'\s+'));
    final dataStr = latin1.decode(decoded.sublist(first), allowInvalid: true);
    final pairs = <(int, int)>[];
    for (var i = 0; i + 1 < header.length && pairs.length < n; i += 2) {
      final num = int.tryParse(header[i]);
      final off = int.tryParse(header[i + 1]);
      if (num != null && off != null) pairs.add((num, off));
    }
    for (var i = 0; i < pairs.length; i++) {
      final (num, start) = pairs[i];
      final end = (i + 1 < pairs.length) ? pairs[i + 1].$2 : dataStr.length;
      if (start >= 0 && end <= dataStr.length && start < end) {
        objects.putIfAbsent(
          num,
          () => _PdfObject.raw(dataStr.substring(start, end).trim()),
        );
      }
    }
  }

  static void _collectPages(
    Map<int, _PdfObject> objects,
    int nodeNum,
    List<int> out,
    Set<int> visited,
  ) {
    if (!visited.add(nodeNum)) return;
    final obj = objects[nodeNum];
    if (obj == null) return;
    final kids = _extractArrayRefs(obj.body, '/Kids');
    if (kids.isNotEmpty &&
        !obj.body.contains('/Type /Page\n') &&
        !obj.body.contains('/Type /Page ') &&
        !obj.body.contains('/Type /Page/')) {
      for (final k in kids) {
        _collectPages(objects, k, out, visited);
      }
    } else if (kids.isNotEmpty && obj.body.contains('/Type /Pages')) {
      for (final k in kids) {
        _collectPages(objects, k, out, visited);
      }
    } else {
      out.add(nodeNum);
    }
  }

  /// Resolves an inheritable key (`/MediaBox`, `/CropBox`, `/Rotate`, `/Resources`)
  /// by walking up `/Parent` `/Pages` nodes when absent on a leaf `/Page`.
  String? _resolveInheritedKey(int pageObjNum, String key) {
    final visited = <int>{};
    int? cur = pageObjNum;
    while (cur != null && visited.add(cur)) {
      final body = objects[cur]?.body;
      if (body == null) break;
      final val = _extractDictValue(body, key);
      if (val != null) return val;
      final pM = RegExp(r'/Parent\s+(\d+)\s+\d+\s+R').firstMatch(body);
      cur = pM != null ? int.tryParse(pM.group(1)!) : null;
    }
    return null;
  }

  static String? _extractDictValue(String body, String key) {
    final m = RegExp('${RegExp.escape(key)}(?=[\\s\\[<(/])').firstMatch(body);
    if (m == null) return null;
    var i = m.end;
    while (i < body.length && body[i].trim().isEmpty) {
      i++;
    }
    if (i >= body.length) return null;
    if (body.startsWith('<<', i)) {
      var depth = 0;
      final start = i;
      while (i < body.length - 1) {
        if (body[i] == '<' && body[i + 1] == '<') {
          depth++;
          i += 2;
        } else if (body[i] == '>' && body[i + 1] == '>') {
          depth--;
          i += 2;
          if (depth == 0) return body.substring(start, i);
        } else {
          i++;
        }
      }
      return null;
    }
    if (body[i] == '[') {
      var depth = 0;
      final start = i;
      while (i < body.length) {
        if (body[i] == '[') depth++;
        if (body[i] == ']') {
          depth--;
          if (depth == 0) return body.substring(start, i + 1);
        }
        i++;
      }
      return null;
    }
    final rest = body.substring(i);
    final refM = RegExp(r'^(\d+\s+\d+\s+R)').firstMatch(rest);
    if (refM != null) return refM.group(1)!;
    final tokM = RegExp(r'^([^\s/<>\[\]]+)').firstMatch(rest);
    return tokM?.group(1);
  }

  static String _rewriteRefsOutsideStrings(
    String body,
    String Function(int oldNum) resolveRef,
  ) {
    final out = StringBuffer();
    final refAt = RegExp(r'^(\d+)\s+(\d+)\s+R\b');
    var i = 0;
    while (i < body.length) {
      final ch = body[i];
      // Skip PDF literal strings (...) including escaped \( \) and nested parens
      if (ch == '(') {
        var depth = 1;
        out.write(ch);
        i++;
        while (i < body.length && depth > 0) {
          final c = body[i];
          out.write(c);
          if (c == r'\' && i + 1 < body.length) {
            i++;
            out.write(body[i]);
          } else if (c == '(') {
            depth++;
          } else if (c == ')') {
            depth--;
          }
          i++;
        }
        continue;
      }
      // Skip dictionary delimiters << and >> without mistaking second < for hex string
      if (ch == '<' && i + 1 < body.length && body[i + 1] == '<') {
        out.write('<<');
        i += 2;
        continue;
      }
      if (ch == '>' && i + 1 < body.length && body[i + 1] == '>') {
        out.write('>>');
        i += 2;
        continue;
      }
      // Skip hex strings <...>
      if (ch == '<') {
        out.write(ch);
        i++;
        while (i < body.length) {
          out.write(body[i]);
          if (body[i] == '>') {
            i++;
            break;
          }
          i++;
        }
        continue;
      }
      // Skip PDF comments %...\n
      if (ch == '%') {
        while (i < body.length && body[i] != '\n' && body[i] != '\r') {
          out.write(body[i]);
          i++;
        }
        continue;
      }
      // Check for "<num> <gen> R" at a token boundary
      final prevOk = i == 0 || ' \t\r\n[</('.contains(body[i - 1]);
      if (prevOk && ch.codeUnitAt(0) >= 0x30 && ch.codeUnitAt(0) <= 0x39) {
        final m = refAt.firstMatch(body.substring(i));
        if (m != null) {
          final refOld = int.parse(m.group(1)!);
          out.write(resolveRef(refOld));
          i += m.end;
          continue;
        }
      }
      out.write(ch);
      i++;
    }
    return out.toString();
  }

  Uint8List buildSubsetPdf(List<int> targetPageObjNums) {
    final subset = <int, _PdfObject>{};
    const newCatalogNum = 1;
    const newPagesNum = 2;
    var nextId = 3;
    final remap = <int, int>{};
    final targetSet = targetPageObjNums.toSet();

    int mapObj(int oldNum) {
      if (remap.containsKey(oldNum)) return remap[oldNum]!;
      final obj = objects[oldNum];
      if (obj == null) return oldNum;
      final assigned = nextId++;
      remap[oldNum] = assigned;
      var body = obj.body;
      final isPageLeaf = targetSet.contains(oldNum);
      if (isPageLeaf) {
        // Materialize inherited /MediaBox, /CropBox, /Rotate, /Resources onto leaf page
        for (final key in ['/MediaBox', '/CropBox', '/Rotate', '/Resources']) {
          if (_extractDictValue(body, key) == null) {
            final inherited = _resolveInheritedKey(oldNum, key);
            if (inherited != null) {
              final last = body.lastIndexOf('>>');
              if (last > 0) {
                body = '${body.substring(0, last)} $key $inherited >>';
              }
            }
          }
        }
        body = _replaceKey(body, '/Parent', '$newPagesNum 0 R');
      }
      final rewritten = _rewriteRefsOutsideStrings(body, (refOld) {
        if (refOld == newPagesNum &&
            isPageLeaf &&
            body.contains('/Parent $newPagesNum 0 R')) {
          return '$newPagesNum 0 R';
        }
        if (!objects.containsKey(refOld)) return '$refOld 0 R';
        final refNew = mapObj(refOld);
        return '$refNew 0 R';
      });
      subset[assigned] = obj.stream != null
          ? _PdfObject.stream(rewritten, obj.stream!)
          : _PdfObject.raw(rewritten);
      return assigned;
    }

    final newKids = <int>[];
    for (final p in targetPageObjNums) {
      newKids.add(mapObj(p));
    }

    subset[newCatalogNum] = _PdfObject.raw(
      '<< /Type /Catalog /Pages $newPagesNum 0 R >>',
    );
    subset[newPagesNum] = _PdfObject.raw(
      '<< /Type /Pages /Count ${newKids.length} /Kids [${newKids.map((k) => '$k 0 R').join(' ')}] >>',
    );
    return _serializeObjects(subset, newCatalogNum);
  }

  Uint8List serialize() => _serializeObjects(objects, rootObjNum);

  static Uint8List _serializeObjects(Map<int, _PdfObject> objs, int rootNum) {
    final sortedKeys = objs.keys.toList()..sort();
    final maxId = sortedKeys.isEmpty ? 1 : sortedKeys.last;
    final out = BytesBuilder(copy: false);
    out.add(latin1.encode('%PDF-1.6\n%\xE2\xE3\xCF\xD3\n'));

    final offsets = <int, int>{};
    for (final id in sortedKeys) {
      final obj = objs[id]!;
      offsets[id] = out.length;
      if (obj.stream != null) {
        final fixedDict = _replaceKey(
          obj.body,
          '/Length',
          '${obj.stream!.length}',
        );
        out.add(latin1.encode('$id 0 obj\n$fixedDict\nstream\n'));
        out.add(obj.stream!);
        out.add(latin1.encode('\nendstream\nendobj\n'));
      } else {
        out.add(latin1.encode('$id 0 obj\n${obj.body}\nendobj\n'));
      }
    }

    final xrefOffset = out.length;
    out.add(latin1.encode('xref\n0 ${maxId + 1}\n'));
    out.add(latin1.encode('0000000000 65535 f \n'));
    for (var id = 1; id <= maxId; id++) {
      final off = offsets[id];
      if (off == null) {
        out.add(latin1.encode('0000000000 65535 f \n'));
      } else {
        out.add(latin1.encode('${off.toString().padLeft(10, '0')} 00000 n \n'));
      }
    }
    out.add(
      latin1.encode(
        'trailer\n<< /Size ${maxId + 1} /Root $rootNum 0 R >>\nstartxref\n$xrefOffset\n%%EOF\n',
      ),
    );
    return out.toBytes();
  }
}

// ---------------------------------------------------------------------------
// PDF dictionary & array manipulation helpers
// ---------------------------------------------------------------------------

int? _readIntKey(String dict, String key) {
  final m = RegExp('${RegExp.escape(key)}\\s+(-?\\d+)').firstMatch(dict);
  return m != null ? int.tryParse(m.group(1)!) : null;
}

List<int> _extractArrayRefs(String dict, String key) {
  final m = RegExp('${RegExp.escape(key)}\\s*\\[([^\\]]*)\\]').firstMatch(dict);
  if (m == null) return const [];
  return [
    for (final r in RegExp(r'(\d+)\s+\d+\s+R').allMatches(m.group(1)!))
      int.parse(r.group(1)!),
  ];
}

List<int> _resolveRefList(_ParsedPdf doc, String pageBody, String key) {
  final single = RegExp('${RegExp.escape(key)}\\s+(\\d+)\\s+\\d+\\s+R')
      .firstMatch(pageBody);
  if (single != null) {
    final target = doc.objects[int.parse(single.group(1)!)]?.body ?? '';
    if (target.trimLeft().startsWith('[')) {
      return [
        for (final r in RegExp(r'(\d+)\s+\d+\s+R').allMatches(target))
          int.parse(r.group(1)!),
      ];
    }
    return [int.parse(single.group(1)!)];
  }
  return _extractArrayRefs(pageBody, key);
}

Rect _resolvePageBox(_ParsedPdf doc, String pageBody) {
  final m = RegExp(
    r'/(?:CropBox|MediaBox)\s*\[\s*([-\d.]+)\s+([-\d.]+)\s+([-\d.]+)\s+([-\d.]+)\s*\]',
  ).firstMatch(pageBody);
  if (m != null) {
    return Rect.fromLTRB(
      double.parse(m.group(1)!),
      double.parse(m.group(2)!),
      double.parse(m.group(3)!),
      double.parse(m.group(4)!),
    );
  }
  final parentM = RegExp(r'/Parent\s+(\d+)\s+\d+\s+R').firstMatch(pageBody);
  if (parentM != null) {
    final pObj = doc.objects[int.parse(parentM.group(1)!)];
    if (pObj != null) return _resolvePageBox(doc, pObj.body);
  }
  return const Rect.fromLTRB(0, 0, 595, 842);
}

String _replaceKey(String dict, String key, String newValue) {
  final pattern = RegExp(
    '${RegExp.escape(key)}\\s+(?:\\d+\\s+\\d+\\s+R|\\[[^\\]]*\\]|\\d+|/\\S+)',
  );
  if (pattern.hasMatch(dict)) {
    return dict.replaceFirst(pattern, '$key $newValue');
  }
  final last = dict.lastIndexOf('>>');
  if (last < 0) return dict;
  return '${dict.substring(0, last)} $key $newValue >>';
}

Map<String, int> _resolveXObjectMap(_ParsedPdf doc, String pageBody) {
  final resDict = _resolveSubDict(doc, pageBody, '/Resources');
  if (resDict == null) return const {};
  final xDict = _resolveSubDict(doc, resDict, '/XObject');
  if (xDict == null) return const {};
  final map = <String, int>{};
  for (final m in RegExp(
    r'/([A-Za-z0-9_.-]+)\s+(\d+)\s+\d+\s+R',
  ).allMatches(xDict)) {
    map[m.group(1)!] = int.parse(m.group(2)!);
  }
  return map;
}

String? _resolveSubDict(_ParsedPdf doc, String dict, String key) {
  final refM = RegExp('${RegExp.escape(key)}\\s+(\\d+)\\s+\\d+\\s+R')
      .firstMatch(dict);
  if (refM != null) {
    return doc.objects[int.parse(refM.group(1)!)]?.body;
  }
  final idx = dict.indexOf(key);
  if (idx < 0) return null;
  final start = dict.indexOf('<<', idx + key.length);
  if (start < 0 || start - (idx + key.length) > 10) return null;
  var depth = 0;
  for (var i = start; i + 1 < dict.length; i++) {
    if (dict[i] == '<' && dict[i + 1] == '<') {
      depth++;
      i++;
    } else if (dict[i] == '>' && dict[i + 1] == '>') {
      depth--;
      i++;
      if (depth == 0) return dict.substring(start, i + 1);
    }
  }
  return null;
}

String _addXObjectToPage(
  _ParsedPdf doc,
  String pageBody,
  String xName,
  int formObjNum,
) {
  // Clone-on-write indirect /Resources so untargeted pages sharing resources are untouched.
  final resRef = RegExp(r'/Resources\s+(\d+)\s+\d+\s+R').firstMatch(pageBody);
  if (resRef != null) {
    final resNum = int.parse(resRef.group(1)!);
    final resObj = doc.objects[resNum];
    if (resObj != null) {
      final clonedResNum = doc.allocObjNum();
      doc.objects[clonedResNum] = _PdfObject.raw(
        _addXObjectToResources(doc, resObj.body, xName, formObjNum),
      );
      return pageBody.replaceFirst(
        resRef.group(0)!,
        '/Resources $clonedResNum 0 R',
      );
    }
  }
  final resInline = _resolveSubDict(doc, pageBody, '/Resources');
  if (resInline != null) {
    final updatedRes = _addXObjectToResources(
      doc,
      resInline,
      xName,
      formObjNum,
    );
    return pageBody.replaceFirst(resInline, updatedRes);
  }
  final last = pageBody.lastIndexOf('>>');
  return '${pageBody.substring(0, last)} /Resources << /XObject << /$xName $formObjNum 0 R >> >> >>';
}

String _addXObjectToResources(
  _ParsedPdf doc,
  String resBody,
  String xName,
  int formObjNum,
) {
  final xRef = RegExp(r'/XObject\s+(\d+)\s+\d+\s+R').firstMatch(resBody);
  if (xRef != null) {
    final xNum = int.parse(xRef.group(1)!);
    final xObj = doc.objects[xNum];
    if (xObj != null) {
      final clonedXNum = doc.allocObjNum();
      final last = xObj.body.lastIndexOf('>>');
      doc.objects[clonedXNum] = _PdfObject.raw(
        '${xObj.body.substring(0, last)} /$xName $formObjNum 0 R >>',
      );
      return resBody.replaceFirst(xRef.group(0)!, '/XObject $clonedXNum 0 R');
    }
  }
  final xInline = _resolveSubDict(doc, resBody, '/XObject');
  if (xInline != null) {
    final last = xInline.lastIndexOf('>>');
    final updated = '${xInline.substring(0, last)} /$xName $formObjNum 0 R >>';
    return resBody.replaceFirst(xInline, updated);
  }
  final last = resBody.lastIndexOf('>>');
  return '${resBody.substring(0, last)} /XObject << /$xName $formObjNum 0 R >> >>';
}

String _appendContentToPage(_ParsedPdf doc, String pageBody, int invObjNum) {
  final arrM = RegExp(r'/Contents\s*\[([^\]]*)\]').firstMatch(pageBody);
  if (arrM != null) {
    return pageBody.replaceFirst(
      arrM.group(0)!,
      '/Contents [${arrM.group(1)!.trim()} $invObjNum 0 R]',
    );
  }
  final singleM = RegExp(r'/Contents\s+(\d+)\s+\d+\s+R').firstMatch(pageBody);
  if (singleM != null) {
    return pageBody.replaceFirst(
      singleM.group(0)!,
      '/Contents [${singleM.group(1)!} 0 R $invObjNum 0 R]',
    );
  }
  final last = pageBody.lastIndexOf('>>');
  return '${pageBody.substring(0, last)} /Contents [$invObjNum 0 R] >>';
}

String _removeXObjectRefFromPage(
  _ParsedPdf doc,
  String pageBody,
  String xName,
) {
  final pattern = RegExp('/${RegExp.escape(xName)}\\s+\\d+\\s+\\d+\\s+R');
  final resRef = RegExp(r'/Resources\s+(\d+)\s+\d+\s+R').firstMatch(pageBody);
  if (resRef != null) {
    final resNum = int.parse(resRef.group(1)!);
    final resObj = doc.objects[resNum];
    if (resObj != null) {
      final clonedResNum = doc.allocObjNum();
      final xRef = RegExp(r'/XObject\s+(\d+)\s+\d+\s+R')
          .firstMatch(resObj.body);
      if (xRef != null) {
        final xNum = int.parse(xRef.group(1)!);
        final xObj = doc.objects[xNum];
        if (xObj != null) {
          final clonedXNum = doc.allocObjNum();
          doc.objects[clonedXNum] = _PdfObject.raw(
            xObj.body.replaceAll(pattern, ''),
          );
          doc.objects[clonedResNum] = _PdfObject.raw(
            resObj.body.replaceFirst(
              xRef.group(0)!,
              '/XObject $clonedXNum 0 R',
            ),
          );
        } else {
          doc.objects[clonedResNum] = _PdfObject.raw(resObj.body);
        }
      } else {
        doc.objects[clonedResNum] = _PdfObject.raw(
          resObj.body.replaceAll(pattern, ''),
        );
      }
      return pageBody.replaceFirst(
        resRef.group(0)!,
        '/Resources $clonedResNum 0 R',
      );
    }
    return pageBody;
  }
  return pageBody.replaceAll(pattern, '');
}

void _stripDoCallsFromPageContents(
  _ParsedPdf doc,
  String pageBody,
  Set<String> xNames,
) {
  final cNums = _resolveRefList(doc, pageBody, '/Contents');
  for (final cNum in cNums) {
    final cObj = doc.objects[cNum];
    if (cObj == null || cObj.stream == null) continue;
    final decoded = cObj.decodedStream();
    if (decoded == null) continue;
    var contentStr = latin1.decode(decoded, allowInvalid: true);
    var changed = false;
    for (final name in xNames) {
      final p = RegExp('(?:q\\s+)?/${RegExp.escape(name)}\\s+Do(?:\\s+Q)?');
      if (p.hasMatch(contentStr)) {
        contentStr = contentStr.replaceAll(p, '');
        changed = true;
      }
    }
    if (changed) {
      final rawBytes = Uint8List.fromList(latin1.encode(contentStr));
      final compressed = Uint8List.fromList(ZLibEncoder().encode(rawBytes));
      final dict = _replaceKey(cObj.body, '/Filter', '/FlateDecode');
      doc.objects[cNum] = _PdfObject.stream(dict, compressed);
    }
  }
}

String _removeWatermarkAnnotsFromPage(_ParsedPdf doc, String pageBody) {
  final annots = _resolveRefList(doc, pageBody, '/Annots');
  if (annots.isEmpty) return pageBody;
  final kept = <int>[];
  var removed = false;
  for (final aNum in annots) {
    final aObj = doc.objects[aNum];
    if (aObj != null && aObj.body.contains('/Subtype /Watermark')) {
      removed = true;
    } else {
      kept.add(aNum);
    }
  }
  if (!removed) return pageBody;
  return _replaceKey(
    pageBody,
    '/Annots',
    '[${kept.map((k) => '$k 0 R').join(' ')}]',
  );
}
