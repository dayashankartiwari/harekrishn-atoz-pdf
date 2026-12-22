import 'dart:math' as math;
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'doc_model.dart';

/// Font files for the PDF. Passed as bytes so the work can run in an isolate.
/// Each family key (calibri, cambria, sans, serif, mono) holds regular, bold, italic, bold italic.
class PdfFontBytes {
  const PdfFontBytes(this.families);

  final Map<String, List<Uint8List>> families;
}

/// Natural line height of each family as a multiple of the font size, as Word measures it.
const _natural = {'calibri': 1.22, 'cambria': 1.17, 'sans': 1.15, 'serif': 1.15, 'mono': 1.13};

/// A paragraph drawn as a picture by the phone's text engine, for scripts the PDF fonts cannot shape.
class RasterPara {
  const RasterPara(this.png, this.widthPt, this.heightPt);

  final Uint8List png;
  final double widthPt, heightPt;
}

bool _plainRune(int r) =>
    r == 9 ||
    r == 10 ||
    (r >= 0x20 && r <= 0x7E) ||
    (r >= 0xA0 && r <= 0x24F) ||
    (r >= 0x370 && r <= 0x3FF) ||
    (r >= 0x400 && r <= 0x52F) ||
    (r >= 0x1E00 && r <= 0x1FFF) ||
    (r >= 0x2000 && r <= 0x2BFF && r != 0x200B) ||
    (r >= 0xFB00 && r <= 0xFB06);

bool paraNeedsRaster(DPara p) {
  for (final r in p.runs) {
    for (final c in r.text.runes) {
      if (!_plainRune(c)) return true;
    }
  }
  return false;
}

/// Paragraphs that need a picture, in the order the PDF builder meets them.
List<DPara> rasterParas(DocxDoc doc) {
  final out = <DPara>[];
  void visit(DBlock b) {
    switch (b) {
      case DPara p:
        if (paraNeedsRaster(p)) out.add(p);
      case DTable t:
        for (final row in t.rows) {
          for (final cell in row) {
            cell.forEach(visit);
          }
        }
      default:
    }
  }

  doc.blocks.forEach(visit);
  return out;
}

const _headSizes = [20.0, 16.0, 14.0, 12.0, 11.0, 11.0];

/// Lays the document out on pages. Plain Dart, safe in an isolate.
Future<Uint8List> buildPdfFromDoc(DocxDoc doc, PdfFontBytes fb, List<RasterPara> rasters) async {
  pw.Font f(Uint8List b) => pw.Font.ttf(ByteData.sublistView(b));
  final fam = {
    for (final e in fb.families.entries) e.key: [for (final b in e.value) f(b)],
  };
  var rasterAt = 0;
  final contentW = doc.contentWidth;
  final contentH = doc.pageHeight - doc.marginTop - doc.marginBottom;

  pw.TextStyle style(DRun r, DPara p) {
    final fs = fam[r.font] ?? fam['calibri']!;
    final bold = r.bold || p.heading > 0;
    final size = r.size ?? (p.heading > 0 ? _headSizes[(p.heading - 1).clamp(0, 5)] : doc.bodySize);
    final font = bold ? (r.italic ? fs[3] : fs[1]) : (r.italic ? fs[2] : fs[0]);
    return pw.TextStyle(
      font: font,
      fontBold: fs[1],
      fontItalic: fs[2],
      fontBoldItalic: fs[3],
      fontSize: size,
      color: PdfColor.fromInt(0xFF000000 | (r.color ?? 0)),
      decoration: r.underline ? pw.TextDecoration.underline : null,
      height: p.lineHeight * (_natural[r.font] ?? 1.2),
    );
  }

  pw.Widget text(DPara p, [pw.Context? ctx]) {
    final spans = <pw.InlineSpan>[];
    var first = true;
    for (final r in p.runs) {
      var t = r.text;
      if (first && p.indentFirst > 0 && p.listMark == null) {
        final size = r.size ?? doc.bodySize;
        t = '\u00A0' * (p.indentFirst / (size * 0.5)).round() + t;
      }
      first = false;
      if (ctx != null) {
        t = t.replaceAll('{PAGE}', '${ctx.pageNumber}').replaceAll('{NUMPAGES}', '${ctx.pagesCount}');
      }
      spans.add(pw.TextSpan(text: t, style: style(r, p)));
    }
    final align = switch (p.align) {
      DAlign.left => pw.TextAlign.left,
      DAlign.center => pw.TextAlign.center,
      DAlign.right => pw.TextAlign.right,
      DAlign.justify => pw.TextAlign.justify,
    };
    return pw.RichText(
      text: pw.TextSpan(children: spans, style: pw.TextStyle(font: fam['calibri']![0], fontSize: doc.bodySize)),
      textAlign: align,
    );
  }

  pw.Widget wrapPara(DPara p, pw.Widget body, double maxW) {
    pw.Widget core = pw.SizedBox(width: double.infinity, child: body);
    if (p.listMark != null) {
      final r = p.runs.isEmpty ? DRun('') : p.runs.first;
      core = pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.SizedBox(width: 20, child: pw.Text(p.listMark!, style: style(r, p))),
        pw.Expanded(child: body),
      ]);
    }
    return pw.Padding(
      padding: pw.EdgeInsets.only(left: p.indentLeft.clamp(0, maxW * 0.7), top: p.spaceBefore, bottom: p.spaceAfter),
      child: core,
    );
  }

  List<pw.Widget> blockWidgets(DBlock b, double maxW, [pw.Context? ctx]) {
    switch (b) {
      case DPara p:
        final out = <pw.Widget>[];
        if (p.pageBreakBefore) out.add(pw.NewPage());
        if (paraNeedsRaster(p)) {
          final r = rasterAt < rasters.length ? rasters[rasterAt] : null;
          rasterAt++;
          if (r != null) {
            final k = math.min(1.0, math.min(maxW / r.widthPt, contentH / r.heightPt));
            out.add(pw.Padding(
              padding: pw.EdgeInsets.only(left: p.indentLeft.clamp(0, maxW * 0.7), top: p.spaceBefore, bottom: p.spaceAfter),
              child: pw.Image(pw.MemoryImage(r.png), width: r.widthPt * k, height: r.heightPt * k),
            ));
          }
        } else if (p.plain.trim().isNotEmpty || p.listMark != null) {
          out.add(wrapPara(p, text(p, ctx), maxW));
        } else {
          out.add(pw.SizedBox(height: doc.bodySize * 0.9 + p.spaceAfter));
        }
        return out;
      case DImage im:
        final k = math.min(1.0, math.min(maxW / im.widthPt, contentH / im.heightPt));
        return [
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 4),
            child: pw.Align(
              alignment: switch (im.align) {
                DAlign.center => pw.Alignment.center,
                DAlign.right => pw.Alignment.centerRight,
                _ => pw.Alignment.centerLeft,
              },
              child: pw.Image(pw.MemoryImage(im.bytes), width: im.widthPt * k, height: im.heightPt * k),
            ),
          )
        ];
      case DPageBreak():
        return [pw.NewPage()];
      case DTable t:
        final cols = t.columnWidths.length;
        final total = t.columnWidths.fold<double>(0, (a, b) => a + b);
        final cellW = [for (final w in t.columnWidths) maxW * w / (total == 0 ? 1 : total)];
        return [
          pw.Table(
            border: pw.TableBorder.all(width: 0.5, color: PdfColors.grey700),
            columnWidths: {for (var i = 0; i < cols; i++) i: pw.FlexColumnWidth(t.columnWidths[i])},
            children: [
              for (final row in t.rows)
                pw.TableRow(children: [
                  for (var c = 0; c < cols; c++)
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(4),
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: c < row.length
                            ? [for (final b in row[c]) ...blockWidgets(b, cellW[c] - 8, ctx)]
                            : const [],
                      ),
                    ),
                ]),
            ],
          ),
          pw.SizedBox(height: 6),
        ];
    }
  }

  final pdf = pw.Document(compress: true);
  final hasHead = doc.header.any((b) => b is! DPara || b.plain.trim().isNotEmpty);
  final hasFoot = doc.footer.any((b) => b is! DPara || b.plain.trim().isNotEmpty);
  // Word puts the header a fixed distance from the top edge and the text at the top margin.
  // The page margin here is the header distance and the header box fills the rest of the margin.
  final topM = hasHead ? doc.headerDist : doc.marginTop;
  final botM = hasFoot ? doc.footerDist : doc.marginBottom;
  pdf.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat(doc.pageWidth, doc.pageHeight),
    margin: pw.EdgeInsets.fromLTRB(doc.marginLeft, topM, doc.marginRight, botM),
    maxPages: 4000,
    header: hasHead
        ? (ctx) => pw.Container(
              constraints: pw.BoxConstraints(minHeight: math.max(0, doc.marginTop - doc.headerDist)),
              alignment: pw.Alignment.topLeft,
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [for (final b in doc.header) ...blockWidgets(b, contentW, ctx)],
              ),
            )
        : null,
    footer: hasFoot
        ? (ctx) => pw.Container(
              constraints: pw.BoxConstraints(minHeight: math.max(0, doc.marginBottom - doc.footerDist)),
              alignment: pw.Alignment.bottomLeft,
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [for (final b in doc.footer) ...blockWidgets(b, contentW, ctx)],
              ),
            )
        : null,
    build: (_) => [for (final b in doc.blocks) ...blockWidgets(b, contentW)],
  ));
  return pdf.save();
}
