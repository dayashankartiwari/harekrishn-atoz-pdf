import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../l10n.dart';
import '../store.dart';
import 'pdf_engine.dart';

/// Renders page thumbnails from raw PDF bytes using `pdfrx` (PDFium) without modifying the file.
Future<List<Uint8List>> renderPdfThumbnails(
  Uint8List pdfBytes, {
  int maxSide = 320,
}) async {
  final doc = await PdfDocument.openData(pdfBytes);
  try {
    final thumbs = <Uint8List>[];
    for (final page in doc.pages) {
      final scale =
          maxSide / (page.width > page.height ? page.width : page.height);
      final w = (page.width * scale).round().clamp(40, maxSide);
      final h = (page.height * scale).round().clamp(40, maxSide);
      final rendered = await page.render(
        fullWidth: w.toDouble(),
        fullHeight: h.toDouble(),
        width: w,
        height: h,
      );
      if (rendered == null) continue;
      ui.Image? uiImg;
      try {
        uiImg = await rendered.createImage();
        final png = await uiImg.toByteData(format: ui.ImageByteFormat.png);
        if (png != null) thumbs.add(png.buffer.asUint8List());
      } finally {
        uiImg?.dispose();
        rendered.dispose();
      }
    }
    return thumbs;
  } finally {
    await doc.dispose();
  }
}

/// Renders full-quality JPEG pages from raw PDF bytes for saving a new ScanDoc copy in `Store`.
Future<List<PageSave>> renderPdfPagesForStore(
  Uint8List pdfBytes, {
  int maxSide = 1600,
}) async {
  final thumbs = await renderPdfThumbnails(pdfBytes, maxSide: maxSide);
  return [for (final t in thumbs) PageSave(t)];
}

Future<(int pageCount, List<Uint8List> thumbs)> _validateAndRenderPdf(
  Uint8List pdfBytes, {
  int thumbMaxSide = 420,
}) async {
  final checkDoc = await PdfDocument.openData(pdfBytes);
  try {
    final pageCount = checkDoc.pages.length;
    if (pageCount <= 0) {
      throw StateError('PDF contains zero pages.');
    }
    final thumbs = <Uint8List>[];
    for (final page in checkDoc.pages) {
      final scale =
          thumbMaxSide / (page.width > page.height ? page.width : page.height);
      final w = (page.width * scale).round().clamp(60, thumbMaxSide);
      final h = (page.height * scale).round().clamp(60, thumbMaxSide);
      final r = await page.render(
        fullWidth: w.toDouble(),
        fullHeight: h.toDouble(),
        width: w,
        height: h,
      );
      if (r == null) {
        thumbs.add(Uint8List(0));
        continue;
      }
      ui.Image? uiImg;
      try {
        uiImg = await r.createImage();
        final png = await uiImg.toByteData(format: ui.ImageByteFormat.png);
        thumbs.add(png?.buffer.asUint8List() ?? Uint8List(0));
      } finally {
        uiImg?.dispose();
        r.dispose();
      }
    }
    return (pageCount, thumbs);
  } finally {
    await checkDoc.dispose();
  }
}

/// Atomically stores a PDF-engine output (`split`, `reorder`, `watermark`) as a new `ScanDoc` copy,
/// staging `rawPdfBytes` directly so text, vectors, links, rotation,
/// and `/ScantraWM_*` objects are preserved intact without re-encoding.
Future<ScanDoc> savePdfCopyToStore({
  required String name,
  required String folder,
  required Uint8List pdfBytes,
  String text = '',
}) async {
  final (pageCount, thumbs) = await _validateAndRenderPdf(pdfBytes);

  // Avoid filename collision in target folder
  final existingNames = Store.list(folder)
      .map((d) => d.name.toLowerCase())
      .toSet();
  var finalName = name.trim().isEmpty ? 'Document' : name.trim();
  if (existingNames.contains(finalName.toLowerCase())) {
    var suffix = 2;
    while (existingNames.contains('$finalName ($suffix)'.toLowerCase())) {
      suffix++;
    }
    finalName = '$finalName ($suffix)';
  }

  return Store.save(
    name: finalName,
    folder: folder,
    pages: [
      for (var i = 0; i < pageCount; i++)
        PageSave(i < thumbs.length ? thumbs[i] : Uint8List(0)),
    ],
    text: text,
    rawPdfBytes: pdfBytes,
    sourceKind: 'pdf',
  );
}

/// Atomically stages, validates, and publishes a batch of PDF outputs (e.g. Split PDF).
/// All parts become visible together or none are published.
Future<List<ScanDoc>> savePdfBatchToStore({
  required String folder,
  required List<({String name, Uint8List pdfBytes, String text})> parts,
}) async {
  final batchItems = <BatchPdfItem>[];
  for (final part in parts) {
    final (pageCount, thumbs) = await _validateAndRenderPdf(part.pdfBytes);
    batchItems.add(
      BatchPdfItem(
        name: part.name,
        pdfBytes: part.pdfBytes,
        thumbs: thumbs,
        text: part.text,
        pageCount: pageCount,
      ),
    );
  }
  return Store.saveBatchPdfCopies(folder: folder, items: batchItems);
}

/// Prompts user before modifying a digitally signed PDF.
Future<bool> confirmSignedPdfModification(
  BuildContext context,
  PdfInspectInfo info,
) async {
  if (!info.hasDigitalSignature) return true;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(t('signedPdfWarningTitle')),
      content: Text(t('signedPdfWarningBody')),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(t('cancel')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(t('continueBtn')),
        ),
      ],
    ),
  );
  return ok == true;
}
