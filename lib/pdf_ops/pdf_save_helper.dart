import 'dart:io';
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
      final scale = maxSide / (page.width > page.height ? page.width : page.height);
      final w = (page.width * scale).round().clamp(40, maxSide);
      final h = (page.height * scale).round().clamp(40, maxSide);
      final rendered = await page.render(fullWidth: w.toDouble(), fullHeight: h.toDouble(), width: w, height: h);
      if (rendered == null) continue;
      final uiImg = await rendered.createImage();
      final png = await uiImg.toByteData(format: ui.ImageByteFormat.png);
      uiImg.dispose();
      rendered.dispose();
      if (png != null) thumbs.add(png.buffer.asUint8List());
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

/// Atomically stores a PDF-engine output (`split`, `reorder`, `watermark`) as a new `ScanDoc` copy,
/// replacing `doc.pdf` with the exact PDF-aware [pdfBytes] so text, vectors, links, rotation,
/// and `/ScantraWM_*` objects are preserved intact.
Future<ScanDoc> savePdfCopyToStore({
  required String name,
  required String folder,
  required Uint8List pdfBytes,
  String text = '',
}) async {
  // Validate with pdfrx before publishing
  final checkDoc = await PdfDocument.openData(pdfBytes);
  final pageCount = checkDoc.pages.length;
  final thumbs = <Uint8List>[];
  for (final page in checkDoc.pages) {
    final scale = 420 / (page.width > page.height ? page.width : page.height);
    final w = (page.width * scale).round().clamp(60, 420);
    final h = (page.height * scale).round().clamp(60, 420);
    final r = await page.render(fullWidth: w.toDouble(), fullHeight: h.toDouble(), width: w, height: h);
    if (r != null) {
      final uiImg = await r.createImage();
      final png = await uiImg.toByteData(format: ui.ImageByteFormat.png);
      uiImg.dispose();
      r.dispose();
      if (png != null) thumbs.add(png.buffer.asUint8List());
    }
  }
  await checkDoc.dispose();

  // Avoid filename collision in target folder
  final existingNames = Store.list(folder).map((d) => d.name.toLowerCase()).toSet();
  var finalName = name.trim().isEmpty ? 'Document' : name.trim();
  if (existingNames.contains(finalName.toLowerCase())) {
    var suffix = 2;
    while (existingNames.contains('$finalName ($suffix)'.toLowerCase())) {
      suffix++;
    }
    finalName = '$finalName ($suffix)';
  }

  final saved = await Store.save(
    name: finalName,
    folder: folder,
    pages: [
      for (var i = 0; i < pageCount; i++)
        PageSave(i < thumbs.length ? thumbs[i] : Uint8List(0)),
    ],
    text: text,
  );

  // Write the exact PDF-aware output bytes atomically over doc.pdf
  final tmpPdf = File('${saved.dir.path}/.tmp_doc.pdf');
  await tmpPdf.writeAsBytes(pdfBytes, flush: true);
  await tmpPdf.rename(saved.pdf.path);
  Store.revision.value++;
  return saved;
}

/// Prompts user before modifying a digitally signed PDF.
Future<bool> confirmSignedPdfModification(BuildContext context, PdfInspectInfo info) async {
  if (!info.hasDigitalSignature) return true;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(t('signedPdfWarningTitle')),
      content: Text(t('signedPdfWarningBody')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(t('cancel'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(t('continueBtn'))),
      ],
    ),
  );
  return ok == true;
}
