import 'convert/convert_tools.dart' show docxToTempPdf;
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:pdfrx/pdfrx.dart';

import 'imaging.dart';

/// Maximum long-edge pixels for a rasterised PDF page during import.
/// Prevents oversized PDFs from triggering iOS Jetsam OOM terminations while
/// preserving crisp readable text (~180–200 DPI on A4/Letter).
const _maxPdfPageLongEdge = 2200;

/// Maximum pixel count (~4.2 MP, ~16.8 MB BGRA native buffer per page).
const _maxPdfPagePixels = 4200000;

/// Result of picking files into app-controlled temporary storage so large
/// multi-page PDFs do not accumulate full-resolution page buffers in RAM.
class PickedImportBatch {
  const PickedImportBatch({
    required this.paths,
    required this.isPdfPage,
    this.tempDir,
  });

  final List<String> paths;
  final List<bool> isPdfPage;
  final Directory? tempDir;

  bool get isEmpty => paths.isEmpty;
}

Uint8List _encodeBgraToJpg((Uint8List pixels, int width, int height, int quality) args) {
  final im = img.Image.fromBytes(
    width: args.$2,
    height: args.$3,
    bytes: args.$1.buffer,
    bytesOffset: args.$1.offsetInBytes,
    order: img.ChannelOrder.bgra,
    numChannels: 4,
  );
  return img.encodeJpg(im, quality: args.$4);
}

class _PdfPasswordDialog extends StatefulWidget {
  const _PdfPasswordDialog();

  @override
  State<_PdfPasswordDialog> createState() => _PdfPasswordDialogState();
}

class _PdfPasswordDialogState extends State<_PdfPasswordDialog> {
  final _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('This PDF needs a password'),
      content: TextField(controller: _c, obscureText: true, autofocus: true),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _c.text),
          child: const Text('Open'),
        ),
      ],
    );
  }
}

Future<String> _copyToControlledTemp(String srcPath, Directory dir, String nameHint) async {
  final src = File(srcPath);
  if (!await src.exists()) {
    throw StateError('Selected file is unavailable. If it is in iCloud Drive, please download it first.');
  }
  final len = await src.length();
  if (len == 0) {
    throw StateError('Selected file is empty.');
  }
  final safeName = nameHint.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
  final dst = File('${dir.path}/src_${DateTime.now().microsecondsSinceEpoch}_$safeName');
  await src.copy(dst.path);
  return dst.path;
}

double _boundedPdfScale(double pageWidthPt, double pageHeightPt) {
  final targetScale = 200 / 72; // ~200 DPI baseline (memory-safe on iOS)
  final w = pageWidthPt * targetScale;
  final h = pageHeightPt * targetScale;
  final longEdge = w > h ? w : h;
  var scale = targetScale;
  if (longEdge > _maxPdfPageLongEdge && longEdge > 0) {
    scale *= _maxPdfPageLongEdge / longEdge;
  }
  final px = (pageWidthPt * scale) * (pageHeightPt * scale);
  if (px > _maxPdfPagePixels && px > 0) {
    final factor = (_maxPdfPagePixels / px);
    scale *= factor < 1.0 ? _sqrtApprox(factor) : 1.0;
  }
  return scale.clamp(0.5, targetScale);
}

double _sqrtApprox(double x) {
  var g = x;
  for (var i = 0; i < 6; i++) {
    g = 0.5 * (g + x / g);
  }
  return g;
}

/// Renders every page of a PDF sequentially into bounded-resolution JPEGs
/// written to [outDir]. Uses off-thread encoding and disposes each native
/// PDFium pixel buffer immediately to prevent iOS Jetsam OOM kills.
Future<List<String>> pdfToPageFiles(
  BuildContext context,
  String path, {
  required Directory outDir,
  void Function(int done, int total)? onProgress,
}) async {
  await pdfrxFlutterInitialize(); // only needed here, so it is not run at app start
  final doc = await PdfDocument.openFile(path, passwordProvider: () async {
    if (!context.mounted) return null;
    return showDialog<String>(
      context: context,
      builder: (_) => const _PdfPasswordDialog(),
    );
  });
  try {
    final outPaths = <String>[];
    final total = doc.pages.length;
    if (total == 0) {
      throw StateError('This PDF has no pages.');
    }
    for (var i = 0; i < total; i++) {
      final page = doc.pages[i];
      final scale = _boundedPdfScale(page.width, page.height);
      final w = (page.width * scale).round().clamp(1, _maxPdfPageLongEdge);
      final h = (page.height * scale).round().clamp(1, _maxPdfPageLongEdge);
      final r = await page.render(
        fullWidth: w.toDouble(),
        fullHeight: h.toDouble(),
        backgroundColor: 0xFFFFFFFF,
      );
      if (r == null) throw StateError('Could not draw PDF page ${i + 1}');
      Uint8List jpg;
      try {
        // Copy bytes before dispatching to isolate, then immediately dispose native buffer.
        final pixelsCopy = Uint8List.fromList(r.pixels);
        final rw = r.width;
        final rh = r.height;
        r.dispose();
        jpg = await compute(_encodeBgraToJpg, (pixelsCopy, rw, rh, 90));
      } catch (e) {
        try {
          r.dispose();
        } catch (_) {}
        rethrow;
      }
      final pageFile = File('${outDir.path}/pdf_p_${i + 1}_${DateTime.now().microsecondsSinceEpoch}.jpg');
      await pageFile.writeAsBytes(jpg, flush: false);
      outPaths.add(pageFile.path);
      onProgress?.call(i + 1, total);
    }
    return outPaths;
  } finally {
    await doc.dispose();
  }
}

/// Renders every page of a PDF into in-memory JPG bytes (kept for compatibility
/// with existing callers such as `library_page.dart` tools).
Future<List<Uint8List>> pdfToPages(BuildContext context, String path) async {
  final tmp = await (await getTemporaryDirectory()).createTemp('scanfam_pdf_');
  try {
    final paths = await pdfToPageFiles(context, path, outDir: tmp);
    final out = <Uint8List>[];
    for (final p in paths) {
      out.add(await File(p).readAsBytes());
    }
    return out;
  } finally {
    try {
      await tmp.delete(recursive: true);
    } catch (_) {}
  }
}

/// Memory-safe file picker for `ImportSessionPage`: copies selected device or
/// iCloud Drive files into an app-controlled temp directory and renders PDF
/// pages sequentially to disk instead of holding all pages in RAM.
Future<PickedImportBatch> pickFilesAsTempPaths(
  BuildContext context, {
  void Function(int done, int total)? onProgress,
}) async {
  // Any file can be chosen: Android greys out .docx files whose type it does not know,
  // so the name is checked after picking.
  final picked = await FilePicker.pickFiles(type: FileType.any);
  final files = [
    for (final f in picked)
      if (RegExp(r'\.(jpg|jpeg|png|pdf|docx)$', caseSensitive: false).hasMatch(f.name)) f,
  ];
  if (files.isEmpty) {
    if (picked.isNotEmpty && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pick a PDF, Word or picture file')),
      );
    }
    return const PickedImportBatch(paths: [], isPdfPage: []);
  }
  return importSharedPaths(context, [
    for (final file in files) file.path ?? (throw StateError('Missing file path')),
  ], names: [for (final file in files) file.name], onProgress: onProgress);
}

Future<PickedImportBatch> importSharedPaths(
  BuildContext context, List<String> paths, {
  List<String>? names,
  void Function(int done, int total)? onProgress,
}) async {
  final files = [
    for (int i = 0; i < paths.length; i++)
      (path: paths[i] as String?, name: names?[i] ?? File(paths[i]).uri.pathSegments.last),
  ];
  final tmp = await (await getTemporaryDirectory()).createTemp('scanfam_import_');
  final outPaths = <String>[];
  final isPdf = <bool>[];
  try {
    for (final f in files) {
      final rawPath = f.path;
      if (rawPath == null || rawPath.isEmpty) {
        throw StateError('Could not read ${f.name}');
      }
      var copiedPath = await _copyToControlledTemp(rawPath, tmp, f.name);
      final lower = f.name.toLowerCase();
      if (lower.endsWith('.docx')) {
        if (!context.mounted) throw StateError('Screen closed while importing');
        final pdfPath = await docxToTempPdf(context, copiedPath);
        if (pdfPath == null) continue;
        copiedPath = pdfPath;
      }
      if (lower.endsWith('.pdf') || lower.endsWith('.docx') || rawPath.toLowerCase().endsWith('.pdf')) {
        if (!context.mounted) throw StateError('Screen closed while importing');
        final pagePaths = await pdfToPageFiles(
          context,
          copiedPath,
          outDir: tmp,
          onProgress: onProgress,
        );
        // Remove copied source PDF after pages are extracted to reclaim temp space.
        try {
          await File(copiedPath).delete();
        } catch (_) {}
        for (final pp in pagePaths) {
          outPaths.add(pp);
          isPdf.add(true);
        }
      } else {
        final rawBytes = await File(copiedPath).readAsBytes();
        final norm = await normalizeImage(rawBytes);
        final normFile = File('${tmp.path}/img_${outPaths.length + 1}_${DateTime.now().microsecondsSinceEpoch}.jpg');
        await normFile.writeAsBytes(norm, flush: false);
        try {
          await File(copiedPath).delete();
        } catch (_) {}
        outPaths.add(normFile.path);
        isPdf.add(false);
      }
    }
    return PickedImportBatch(paths: outPaths, isPdfPage: isPdf, tempDir: tmp);
  } catch (_) {
    try {
      await tmp.delete(recursive: true);
    } catch (_) {}
    rethrow;
  }
}

/// Lets the user pick JPG, PNG and PDF files (device storage, Google Drive, iCloud Drive)
/// and returns every page as a normalised JPG. Pictures go through [cropImages] when given
/// (PDF pages are left as they are).
Future<List<Uint8List>> pickFilesAsPages(BuildContext context,
    {Future<List<Uint8List>> Function(List<Uint8List>)? cropImages}) async {
  final batch = await pickFilesAsTempPaths(context);
  if (batch.isEmpty) return [];
  try {
    final items = <List<Uint8List>?>[];
    final pictures = <Uint8List>[];
    for (var i = 0; i < batch.paths.length; i++) {
      final bytes = await File(batch.paths[i]).readAsBytes();
      if (batch.isPdfPage[i]) {
        items.add([bytes]);
      } else {
        items.add(null);
        pictures.add(bytes);
      }
    }
    final ready = cropImages == null || pictures.isEmpty ? pictures : await cropImages(pictures);
    var next = 0;
    return [for (final it in items) ...(it ?? [ready[next++]])];
  } finally {
    if (batch.tempDir != null) {
      try {
        await batch.tempDir!.delete(recursive: true);
      } catch (_) {}
    }
  }
}
