import 'dart:typed_data';

import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter/painting.dart' show Rect;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'package:shared_preferences/shared_preferences.dart';

import 'pdf_crypto.dart';

/// Recognised text lines of one page, in image pixel coordinates.
class OcrPage {
  OcrPage(this.width, this.height, this.lines);

  final int width;
  final int height;
  final List<(String, Rect)> lines;

  String get text => lines.map((l) => l.$1).join('\n');

  Map<String, dynamic> toJson() => {
        'w': width,
        'h': height,
        'lines': [
          for (final (t, r) in lines) [t, r.left, r.top, r.right, r.bottom]
        ],
      };

  factory OcrPage.fromJson(Map<String, dynamic> j) => OcrPage(j['w'] as int, j['h'] as int, [
        for (final l in j['lines'] as List)
          (
            (l as List)[0] as String,
            Rect.fromLTRB((l[1] as num).toDouble(), (l[2] as num).toDouble(),
                (l[3] as num).toDouble(), (l[4] as num).toDouble())
          )
      ]);
}

const _pageWidth = 595.0; // A4 width in points
const _a4Height = 842.0; // A4 height in points

enum PdfPageSizeMode { fit, a4 }

enum PdfMarginMode { none, standard }

/// Page size and margin used for every new PDF unless the user changes them while saving.
final ValueNotifier<PdfPageSizeMode> defaultPageSize = ValueNotifier(
  PdfPageSizeMode.fit,
);
final ValueNotifier<PdfMarginMode> defaultMargin = ValueNotifier(
  PdfMarginMode.none,
);
const _pageSizeKey = 'pdf_default_page_size';
const _marginKey = 'pdf_default_margin';

void loadPdfDefaults(SharedPreferences prefs) {
  defaultPageSize.value =
      PdfPageSizeMode.values.asNameMap()[prefs.getString(_pageSizeKey)] ??
      PdfPageSizeMode.fit;
  defaultMargin.value =
      PdfMarginMode.values.asNameMap()[prefs.getString(_marginKey)] ??
      PdfMarginMode.none;
}

Future<void> savePdfDefaults(PdfPageSizeMode size, PdfMarginMode margin) async {
  defaultPageSize.value = size;
  defaultMargin.value = margin;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString(_pageSizeKey, size.name);
  await prefs.setString(_marginKey, margin.name);
}

/// One PDF page per image. With [ocr], adds an invisible text layer so the
/// PDF is searchable and the text can be selected. With [password], the PDF
/// asks for it before it opens.
Future<Uint8List> buildPdf(
  List<Uint8List> pages, {
  List<OcrPage>? ocr,
  String? password,
  PdfPageSizeMode pageSize = PdfPageSizeMode.fit,
  PdfMarginMode marginMode = PdfMarginMode.none,
}) async {
  final doc = pw.Document();
  if (password != null && password.isNotEmpty) {
    doc.document.encryption = Rc4PdfEncryption(doc.document, password: password);
  }
  final margin = marginMode == PdfMarginMode.standard ? 24.0 : 0.0;
  for (var i = 0; i < pages.length; i++) {
    final image = pw.MemoryImage(pages[i]);
    final w = image.width!.toDouble();
    final h = image.height!.toDouble();
    final page = (ocr != null && i < ocr.length) ? ocr[i] : null;

    if (pageSize == PdfPageSizeMode.a4) {
      final isLandscape = w > h;
      final fmt = isLandscape
          ? const PdfPageFormat(_a4Height, _pageWidth)
          : const PdfPageFormat(_pageWidth, _a4Height);
      final availW = fmt.width - margin * 2;
      final availH = fmt.height - margin * 2;
      final scale = (availW / w) < (availH / h) ? (availW / w) : (availH / h);
      final drawW = w * scale;
      final drawH = h * scale;
      final dx = (availW - drawW) / 2;
      final dy = (availH - drawH) / 2;
      doc.addPage(pw.Page(
        pageFormat: fmt,
        margin: pw.EdgeInsets.all(margin),
        build: (_) => pw.Stack(children: [
          pw.Positioned(
            left: dx,
            top: dy,
            child: pw.SizedBox(
              width: drawW,
              height: drawH,
              child: pw.Image(image, fit: pw.BoxFit.contain),
            ),
          ),
          if (page != null)
            for (final (text, box) in page.lines)
              pw.Positioned(
                left: dx + box.left * scale,
                top: dy + box.top * scale,
                child: pw.Opacity(
                  opacity: 0,
                  child: pw.Text(
                    text,
                    style: pw.TextStyle(fontSize: (box.height * scale * 0.8).clamp(4, 80)),
                  ),
                ),
              ),
        ]),
      ));
    } else {
      final scale = _pageWidth / w;
      final fmt = PdfPageFormat(_pageWidth + margin * 2, h * scale + margin * 2);
      doc.addPage(pw.Page(
        pageFormat: fmt,
        margin: pw.EdgeInsets.all(margin),
        build: (_) => pw.Stack(children: [
          pw.Positioned.fill(child: pw.Image(image, fit: pw.BoxFit.fill)),
          if (page != null)
            for (final (text, box) in page.lines)
              pw.Positioned(
                left: box.left * scale,
                top: box.top * scale,
                child: pw.Opacity(
                  opacity: 0,
                  child: pw.Text(text,
                      style: pw.TextStyle(fontSize: (box.height * scale * 0.8).clamp(4, 80))),
                ),
              ),
        ]),
      ));
    }
  }
  return doc.save();
}
