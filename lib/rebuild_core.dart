/// Rebuilds a scanned page as a clean PDF page: the old printed text is covered with the paper
/// colour and the same words are drawn again as real text. Plain Dart (pdf + image), no plugins.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// One line of text on a page, in pixels of the page picture.
class RLine {
  RLine(this.text, this.l, this.t, this.r, this.b)
      : original = text,
        rebuild = isSupported(text);

  String text;
  final String original;
  final double l, t, r, b;
  List<int> paper = [255, 255, 255];
  List<int> ink = [0, 0, 0];

  /// False when the line cannot be drawn with the bundled fonts: it then stays as in the photo.
  bool rebuild;

  double get width => r - l;
  double get height => b - t;
  bool get edited => text != original;
}

class RPage {
  RPage(this.jpg, this.w, this.h, this.lines);

  final Uint8List jpg;
  final int w, h;
  final List<RLine> lines;
}

/// Latin (with accents), Devanagari, common punctuation and currency signs.
bool isSupported(String s) {
  if (s.trim().isEmpty) return false;
  for (final c in s.runes) {
    final ok = (c >= 0x20 && c <= 0x7E) ||
        (c >= 0xA0 && c <= 0x17F) ||
        (c >= 0x2010 && c <= 0x203A) ||
        c == 0x20B9 ||
        c == 0x20AC ||
        c == 0x2212 ||
        (c >= 0x900 && c <= 0x97F);
    if (!ok) return false;
  }
  return true;
}

bool _hasDevanagari(String s) => s.runes.any((c) => c >= 0x900 && c <= 0x97F);

/// Paper and ink colour for every line, reading the picture once.
(List<List<int>>, List<List<int>>) sampleColours(Uint8List jpg, List<List<double>> boxes) {
  final im = img.decodeImage(jpg)!;
  final papers = <List<int>>[], inks = <List<int>>[];
  for (final b in boxes) {
    int cl(double v, int max) => v.round().clamp(0, max);
    final l = cl(b[0], im.width - 1), t = cl(b[1], im.height - 1), r = cl(b[2], im.width - 1), bt = cl(b[3], im.height - 1);
    final lum = <(double, List<int>)>[];
    for (var y = t; y <= bt; y += 1) {
      for (var x = l; x <= r; x += 1) {
        final p = im.getPixel(x, y);
        final rgb = [p.r.toInt(), p.g.toInt(), p.b.toInt()];
        lum.add((0.299 * rgb[0] + 0.587 * rgb[1] + 0.114 * rgb[2], rgb));
      }
    }
    lum.sort((x, y) => x.$1.compareTo(y.$1));
    List<int> avg(Iterable<List<int>> v) {
      final list = v.toList();
      if (list.isEmpty) return [255, 255, 255];
      return [for (var c = 0; c < 3; c++) list.map((e) => e[c]).reduce((x, y) => x + y) ~/ list.length];
    }
    final n = lum.length;
    inks.add(avg(lum.take(math.max(1, (n * 0.05).ceil())).map((e) => e.$2)));
    // Paper: the bright half of the box (text covers only a small part of it).
    papers.add(avg(lum.skip(n ~/ 2).map((e) => e.$2)));
  }
  return (papers, inks);
}

/// Paints the paper colour over the old lines. Saved at JPEG quality 95.
Uint8List coverLines(Uint8List jpg, List<RLine> lines) {
  final im = img.decodeImage(jpg)!;
  for (final ln in lines.where((l) => l.rebuild)) {
    img.fillRect(im,
        x1: (ln.l - 2).floor().clamp(0, im.width - 1),
        y1: (ln.t - 2).floor().clamp(0, im.height - 1),
        x2: (ln.r + 2).ceil().clamp(0, im.width - 1),
        y2: (ln.b + 2).ceil().clamp(0, im.height - 1),
        color: img.ColorRgb8(ln.paper[0], ln.paper[1], ln.paper[2]));
  }
  return img.encodeJpg(im, quality: 95);
}

/// The clean PDF. [textScale] makes all text a little bigger or smaller (1 = as measured).
Future<Uint8List> buildCleanPdf(
  List<RPage> pages,
  Uint8List sansBytes,
  Uint8List devaBytes,
  double textScale,
) async {
  final sans = pw.Font.ttf(ByteData.sublistView(sansBytes));
  final deva = pw.Font.ttf(ByteData.sublistView(devaBytes));
  // Same fonts, only to measure text widths.
  final measureDoc = PdfDocument();
  final sansM = PdfTtfFont(measureDoc, ByteData.sublistView(sansBytes));
  final devaM = PdfTtfFont(measureDoc, ByteData.sublistView(devaBytes));
  final doc = pw.Document();
  const pageWidth = 595.28;
  for (final p in pages) {
    final s = pageWidth / p.w;
    final covered = coverLines(p.jpg, p.lines);
    final children = <pw.Widget>[
      pw.Positioned.fill(child: pw.Image(pw.MemoryImage(covered), fit: pw.BoxFit.fill)),
    ];
    for (final ln in p.lines.where((l) => l.rebuild && l.text.trim().isNotEmpty)) {
      final useDeva = _hasDevanagari(ln.original) || _hasDevanagari(ln.text);
      final font = useDeva ? deva : sans;
      final meter = useDeva ? devaM : sansM;
      // Size from the old line's width, so the new text takes the same space.
      final unit = meter.stringMetrics(ln.original).width; // width at font size 1
      var size = unit > 0 ? ln.width / unit : ln.height * 0.8;
      size = math.min(size, ln.height * 1.3);
      size = size * s * textScale;
      var x = ln.l * s;
      // New text may be longer; keep it on the page.
      final newW = meter.stringMetrics(ln.text).width * size;
      if (x + newW > pageWidth - 4) size = math.max(4, size * (pageWidth - 4 - x) / newW);
      final lineH = size * 1.2;
      final y = ln.t * s + (ln.height * s - lineH) / 2;
      children.add(pw.Positioned(
        left: x,
        top: y,
        child: pw.Text(ln.text,
            softWrap: false,
            style: pw.TextStyle(
                font: font,
                fontFallback: [sans, deva],
                fontSize: size,
                height: 1.2 / 1.2,
                color: PdfColor(ln.ink[0] / 255, ln.ink[1] / 255, ln.ink[2] / 255))),
      ));
    }
    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat(pageWidth, p.h * s),
      margin: pw.EdgeInsets.zero,
      build: (_) => pw.Stack(children: children),
    ));
  }
  return doc.save();
}
