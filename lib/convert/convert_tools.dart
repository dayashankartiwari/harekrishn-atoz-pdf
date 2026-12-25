import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/services.dart' show rootBundle;
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdfrx/pdfrx.dart';

import '../design/glass_surface.dart' show showGlassSheet;
import '../design/n_sheet.dart';
import '../design/n_widgets.dart' show NHue;
import '../design/progress_sheet.dart';
import '../export_dialog.dart' show deliverFile, deliverFiles;
import '../imaging.dart' show jpgToPng;
import '../pdf_builder.dart' show OcrPage;
import '../text_box.dart' show TextBoxSpec, showTextBoxEditor;
import '../l10n.dart';
import '../ocr.dart';
import '../pdf_ops/pdf_save_helper.dart' show savePdfCopyToStore;
import '../screens/pdf_success_screen.dart';
import '../store.dart';
import 'doc_model.dart';
import 'docx_reader.dart';
import 'docx_to_pdf.dart';
import 'docx_writer.dart';
import 'ocr_table.dart';
import 'pptx_writer.dart';
import 'raster_text.dart';
import 'xlsx_writer.dart';
import 'page_layout.dart';
import 'text_blocks.dart';

/// The four offline converters: Image to Docs, PDF to Docs, Docs to PDF, Docs to Image.
/// Heavy work (reading Word files, laying out pages, zipping) runs in a background isolate,
/// pages are handled one at a time, and nothing is kept in memory longer than it must be.

class _Job {
  bool cancelled = false;
  final status = ValueNotifier<String>('');
  void check() {
    if (cancelled) throw const _Cancelled();
  }
}

class _Cancelled implements Exception {
  const _Cancelled();
}

/// Shows the progress sheet, runs [work], closes the sheet and reports a failure in plain words.
Future<T?> _withProgress<T>(
  BuildContext context,
  String title,
  Future<T> Function(_Job job) work,
) async {
  final job = _Job()..status.value = '…';
  var open = true;
  showGlassSheet<void>(
    context: context,
    isDismissible: false,
    enableDrag: false,
    backgroundColor: Colors.transparent,
    builder: (_) => ValueListenableBuilder<String>(
      valueListenable: job.status,
      builder: (_, v, _) => ProgressSheet(
        title: title,
        status: v,
        cancelLabel: t('cancel'),
        onCancel: () {
          job.cancelled = true;
        },
      ),
    ),
  ).whenComplete(() => open = false);
  void close() {
    if (open && context.mounted) Navigator.of(context, rootNavigator: true).pop();
    open = false;
  }

  try {
    final r = await work(job);
    close();
    return r;
  } on _Cancelled {
    close();
    return null;
  } catch (e) {
    close();
    if (context.mounted) {
      final msg = e is FormatException ? e.message : e is StateError ? e.message : '$e';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${t('convFailed')}: $msg')));
    }
    return null;
  } finally {
    job.status.dispose();
  }
}

PdfFontBytes? _fontCache;

Future<PdfFontBytes> _fonts() async {
  if (_fontCache != null) return _fontCache!;
  Future<Uint8List> f(String n) async => (await rootBundle.load('assets/fonts/$n')).buffer.asUint8List();
  Future<List<Uint8List>> fam(String n) async => [
        for (final st in ['Regular', 'Bold', 'Italic', 'BoldItalic']) await f('$n-$st.ttf'),
      ];
  return _fontCache = PdfFontBytes({
    'calibri': await fam('Carlito'),
    'cambria': await fam('Caladea'),
    'sans': await fam('LiberationSans'),
    'serif': await fam('LiberationSerif'),
    'mono': await fam('LiberationMono'),
  });
}

String _baseName(String path) {
  final n = path.split(Platform.pathSeparator).last;
  final i = n.lastIndexOf('.');
  return (i > 0 ? n.substring(0, i) : n).trim();
}

String _safe(String s) => s.replaceAll(RegExp(r'[^A-Za-z0-9 _.-]'), '_');

/// Reads a .docx and lays it out as a PDF. Returns the PDF bytes.
Future<Uint8List> _docxToPdfBytes(String path, _Job job) async {
  job.status.value = t('convReading');
  final fonts = await _fonts();
  final doc = await Isolate.run(() => readDocx(File(path).readAsBytesSync()));
  job.check();
  final needRaster = rasterParas(doc);
  final rasters = <RasterPara>[];
  for (var i = 0; i < needRaster.length; i++) {
    job.check();
    job.status.value = '${t('convText')} ${i + 1} / ${needRaster.length}';
    final r = await rasterizePara(needRaster[i], doc, doc.contentWidth);
    rasters.add(r ?? RasterPara(Uint8List(0), 1, 1));
  }
  job.check();
  job.status.value = t('convBuilding');
  return Isolate.run(() => buildPdfFromDoc(doc, fonts, rasters));
}

/// Any file can be chosen: Android greys out .docx files whose type the phone does not know
/// (downloads, chat apps), so the name is checked after picking instead.
Future<String?> _pickDocx(BuildContext context) async {
  final r = await FilePicker.pickFiles(type: FileType.any);
  if (r.isEmpty) return null;
  final path = r.first.path;
  if (path == null) return null;
  if (!path.toLowerCase().endsWith('.docx')) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${t('convFailed')}: .docx')),
      );
    }
    return null;
  }
  return path;
}

/// Docs to PDF: a Word file becomes a PDF in My Files.
Future<bool> convertDocxToPdf(BuildContext context, {required String folder, String? docxPath}) async {
  final path = docxPath ?? await _pickDocx(context);
  if (path == null || !context.mounted) return false;
  final saved = await _withProgress<ScanDoc>(context, t('docsToPdfTitle'), (job) async {
    final bytes = await _docxToPdfBytes(path, job);
    job.check();
    job.status.value = t('convSaving');
    return savePdfCopyToStore(name: _baseName(path), folder: folder, pdfBytes: bytes);
  });
  if (saved == null || !context.mounted) return false;
  await Navigator.push(context, MaterialPageRoute(builder: (_) => PdfSuccessScreen(doc: saved)));
  return true;
}

Uint8List _bgraToJpg((Uint8List, int, int) a) {
  final im = img.Image.fromBytes(width: a.$2, height: a.$3, bytes: a.$1.buffer, order: img.ChannelOrder.bgra, numChannels: 4);
  return img.encodeJpg(im, quality: 88);
}

/// Renders page [i] of [doc] as a JPEG. The native buffer is released straight away.
Future<Uint8List> _renderPageJpg(PdfDocument doc, int i, int maxSide) async {
  final page = doc.pages[i];
  final k = maxSide / (page.width > page.height ? page.width : page.height);
  final w = (page.width * k).round().clamp(1, maxSide), h = (page.height * k).round().clamp(1, maxSide);
  final r = await page.render(fullWidth: w.toDouble(), fullHeight: h.toDouble(), backgroundColor: 0xFFFFFFFF);
  if (r == null) throw StateError('Could not draw page ${i + 1}');
  final px = Uint8List.fromList(r.pixels);
  final rw = r.width, rh = r.height;
  r.dispose();
  return compute(_bgraToJpg, (px, rw, rh));
}

/// Pictures on a text page: the page is drawn once with the text painted white, the areas that
/// still hold ink are the pictures, and each is cut out as a JPEG.
Future<List<PicRegion>> _pagePictures(PdfPage page, List<LineBox> pieces) async {
  const side = 1100;
  final k = side / (page.width > page.height ? page.width : page.height);
  final w = (page.width * k).round().clamp(1, side), h = (page.height * k).round().clamp(1, side);
  final r = await page.render(fullWidth: w.toDouble(), fullHeight: h.toDouble(), backgroundColor: 0xFFFFFFFF);
  if (r == null) return const [];
  final px = Uint8List.fromList(r.pixels);
  final rw = r.width, rh = r.height;
  r.dispose();
  final sx = rw / page.width, sy = rh / page.height;
  final text = [
    for (final p in pieces) [(p.left * sx - 3).floor(), (p.top * sy - 3).floor(), (p.right * sx + 3).ceil(), (p.bottom * sy + 3).ceil()],
  ];
  final crops = await compute(_cutPictures, (px, rw, rh, text));
  return [
    for (final c in crops) PicRegion(c.$1 / sx, c.$2 / sy, c.$3 / sx, c.$4 / sy, c.$5),
  ];
}

List<(int, int, int, int, Uint8List)> _cutPictures((Uint8List, int, int, List<List<int>>) a) {
  final (px, w, h, text) = a;
  final clean = Uint8List.fromList(px);
  for (final t in text) {
    final x0 = t[0].clamp(0, w), y0 = t[1].clamp(0, h), x1 = t[2].clamp(0, w), y1 = t[3].clamp(0, h);
    for (var y = y0; y < y1; y++) {
      clean.fillRange((y * w + x0) * 4, (y * w + x1) * 4, 255);
    }
  }
  final boxes = findPictureBoxes(clean, w, h);
  if (boxes.isEmpty) return const [];
  final full = img.Image.fromBytes(width: w, height: h, bytes: px.buffer, order: img.ChannelOrder.bgra, numChannels: 4);
  final out = <(int, int, int, int, Uint8List)>[];
  for (final b in boxes) {
    final crop = img.copyCrop(full, x: b[0], y: b[1], width: b[2] - b[0], height: b[3] - b[1]);
    out.add((b[0], b[1], b[2], b[3], Uint8List.fromList(img.encodeJpg(crop, quality: 85))));
  }
  return out;
}

/// Docs to Image: a Word file becomes one picture per page.
Future<void> convertDocxToImages(BuildContext context, {String? docxPath}) async {
  final path = docxPath ?? await _pickDocx(context);
  if (path == null || !context.mounted) return;
  final png = await showGlassSheet<bool>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        NSheetTitle(t('convert')),
        NSheetRow(icon: Icons.image_outlined, hue: NHue.pink, title: t('toJpg'), onTap: () => Navigator.pop(ctx, false)),
        NSheetRow(icon: Icons.broken_image_outlined, hue: NHue.violet, title: t('toPng'), onTap: () => Navigator.pop(ctx, true)),
      ]),
    ),
  );
  if (png == null || !context.mounted) return;
  final files = await _withProgress<List<File>>(context, t('docsToImagesTitle'), (job) async {
    final pdf = await _docxToPdfBytes(path, job);
    await pdfrxFlutterInitialize();
    final doc = await PdfDocument.openData(pdf);
    final dir = await getTemporaryDirectory();
    final base = _safe(_baseName(path));
    final out = <File>[];
    try {
      for (var i = 0; i < doc.pages.length; i++) {
        job.check();
        job.status.value = '${t('convPage')} ${i + 1} / ${doc.pages.length}';
        var bytes = await _renderPageJpg(doc, i, 1800);
        if (png) bytes = await jpgToPng(bytes);
        final f = File('${dir.path}/$base page ${i + 1}.${png ? 'png' : 'jpg'}');
        await f.writeAsBytes(bytes, flush: false);
        out.add(f);
      }
    } finally {
      await doc.dispose();
    }
    return out;
  });
  if (files == null || files.isEmpty || !context.mounted) return;
  await deliverFiles(context, files);
}

List<DBlock> _ocrToBlocks(OcrPage p, bool pageBreak) => linesToBlocks(
      [for (final (text, r) in p.lines) LineBox(text, r.left, r.top, r.right, r.bottom)],
      p.width.toDouble(),
      firstBreak: pageBreak,
    );

Future<File> _writeDocx(List<DBlock> blocks, String name) async {
  final bytes = await Isolate.run(() => buildDocx(blocks));
  final dir = await getTemporaryDirectory();
  final f = File('${dir.path}/${_safe(name)}.docx');
  await f.writeAsBytes(bytes, flush: false);
  return f;
}

/// PDF to Docs. Pages that hold real text are read directly (fast, exact words).
/// Scanned pages are drawn once and read by the on-device text reader.
Future<void> convertPdfToDocx(
  BuildContext context,
  Future<(Uint8List bytes, String name, String folder)?> Function() pickPdf,
) async {
  final src = await pickPdf();
  if (src == null || !context.mounted) return;
  final file = await _withProgress<File>(context, t('pdfToDocsTitle'), (job) async {
    await pdfrxFlutterInitialize();
    final doc = await PdfDocument.openData(src.$1);
    final blocks = <DBlock>[];
    OcrScript? script;
    try {
      final total = doc.pages.length;
      for (var i = 0; i < total; i++) {
        job.check();
        job.status.value = '${t('convPage')} ${i + 1} / $total';
        final page = doc.pages[i];
        final pt = await page.loadStructuredText();
        if (pt.fullText.trim().length >= 12) {
          final h = page.height;
          final pieces = [
            for (final f in pt.fragments)
              if (f.text.trim().isNotEmpty) LineBox(f.text, f.bounds.left, h - f.bounds.top, f.bounds.right, h - f.bounds.bottom),
          ];
          final pics = await _pagePictures(page, pieces);
          blocks.addAll(layoutPage(pieces, page.width, pics, firstBreak: i > 0));
        } else {
          job.status.value = '${t('convReadingPage')} ${i + 1} / $total';
          final jpg = await _renderPageJpg(doc, i, 2000);
          script ??= await loadOcrScript();
          final ocr = await recognizePages([jpg], script, caller: 'pdfToDocx');
          if (ocr.isNotEmpty) blocks.addAll(_ocrToBlocks(ocr.first, i > 0));
        }
      }
    } finally {
      await doc.dispose();
    }
    if (blocks.isEmpty) throw StateError(t('convNoText'));
    job.check();
    job.status.value = t('convBuilding');
    return _writeDocx(blocks, src.$2);
  });
  if (file == null || !context.mounted) return;
  await deliverFile(context, file);
}

/// Image to Docs: pictures (or a scanned document) become a Word file with the words as text.
Future<void> convertImageToDocx(
  BuildContext context,
  Future<ScanDoc?> Function() pickAppDocument,
) async {
  final source = await showGlassSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        NSheetTitle(t('convert')),
        NSheetRow(icon: Icons.photo_library_outlined, hue: NHue.pink, title: t('photos'), onTap: () => Navigator.pop(ctx, 'gallery')),
        NSheetRow(icon: Icons.folder_open_outlined, hue: NHue.green, title: t('filesWord'), onTap: () => Navigator.pop(ctx, 'files')),
        NSheetRow(icon: Icons.description_outlined, hue: NHue.blue, title: t('myFiles'), onTap: () => Navigator.pop(ctx, 'app')),
      ]),
    ),
  );
  if (source == null || !context.mounted) return;

  List<String> paths = [];
  ScanDoc? appDoc;
  if (source == 'gallery') {
    final picked = await ImagePicker().pickMultiImage(requestFullMetadata: false);
    paths = [for (final x in picked) x.path];
  } else if (source == 'files') {
    final r = await FilePicker.pickFiles(type: FileType.image);
    paths = [for (final f in r) if (f.path != null) f.path!];
  } else {
    appDoc = await pickAppDocument();
    if (appDoc == null) return;
  }
  if ((appDoc == null && paths.isEmpty) || !context.mounted) return;
  final name = appDoc?.name ?? _baseName(paths.first);

  final file = await _withProgress<File>(context, t('imageToDocsTitle'), (job) async {
    final blocks = <DBlock>[];
    final script = await loadOcrScript();
    if (appDoc != null) {
      final cached = Store.loadOcr(appDoc);
      var pages = cached;
      if (pages == null || pages.isEmpty) {
        final saves = Store.loadPages(appDoc);
        pages = [];
        for (var i = 0; i < saves.length; i++) {
          job.check();
          job.status.value = '${t('convReadingPage')} ${i + 1} / ${saves.length}';
          final bytes = await Store.renderPage(saves[i], masked: true);
          pages.addAll(await recognizePages([bytes], script, caller: 'imageToDocx'));
        }
      }
      for (var i = 0; i < pages.length; i++) {
        blocks.addAll(_ocrToBlocks(pages[i], i > 0));
      }
    } else {
      for (var i = 0; i < paths.length; i++) {
        job.check();
        job.status.value = '${t('convReadingPage')} ${i + 1} / ${paths.length}';
        final bytes = await File(paths[i]).readAsBytes();
        final ocr = await recognizePages([bytes], script, caller: 'imageToDocx');
        if (ocr.isNotEmpty) blocks.addAll(_ocrToBlocks(ocr.first, i > 0));
      }
    }
    if (blocks.isEmpty) throw StateError(t('convNoText'));
    job.check();
    job.status.value = t('convBuilding');
    return _writeDocx(blocks, name);
  });
  if (file == null || !context.mounted) return;
  await deliverFile(context, file);
}

/// Review scan, Convert to Word or Text: reads the words on the page pictures on the phone and
/// saves them as a .docx (paragraphs, headings and lists found from the layout) or a .txt file.
Future<void> convertScanPages(
  BuildContext context,
  List<Uint8List> pageImages,
  String name, {
  required bool word,
}) async {
  if (pageImages.isEmpty) return;
  final file = await _withProgress<File>(context, t(word ? 'fmtWordTitle' : 'fmtTextTitle'), (job) async {
    final script = await loadOcrScript();
    final pages = <OcrPage>[];
    for (var i = 0; i < pageImages.length; i++) {
      job.check();
      job.status.value = '${t('convReadingPage')} ${i + 1} / ${pageImages.length}';
      final ocr = await recognizePages([pageImages[i]], script, caller: word ? 'scanToDocx' : 'scanToTxt');
      pages.add(ocr.isEmpty ? OcrPage(1, 1, const []) : ocr.first);
    }
    job.check();
    job.status.value = t('convBuilding');
    if (word) {
      final blocks = <DBlock>[];
      for (var i = 0; i < pages.length; i++) {
        blocks.addAll(_ocrToBlocks(pages[i], i > 0));
      }
      if (blocks.isEmpty) throw StateError(t('nothingToRead'));
      return _writeDocx(blocks, name);
    }
    final buf = StringBuffer();
    for (var i = 0; i < pages.length; i++) {
      if (i > 0) buf.writeln('\n');
      for (final (text, _) in pages[i].lines) {
        buf.writeln(text);
      }
    }
    final txt = buf.toString().trim();
    if (txt.isEmpty) throw StateError(t('nothingToRead'));
    final dir = await getTemporaryDirectory();
    final f = File('${dir.path}/${_safe(name)}.txt');
    await f.writeAsString(txt, flush: true);
    return f;
  });
  if (file == null || !context.mounted) return;
  await deliverFile(context, file);
}

// ---- To Excel and To PowerPoint ----

List<TextSeg> _ocrSegs(OcrPage p) => [
      for (final (text, r) in p.lines) (text: text, l: r.left, t: r.top, r: r.right, b: r.bottom),
    ];

/// One page read for conversion: its picture, size and the words on it with their boxes.
typedef _ReadPage = ({Uint8List picture, int width, int height, List<TextSeg> segs});

Future<List<_ReadPage>> _readImages(_Job job, List<Uint8List> images, String caller) async {
  final script = await loadOcrScript();
  final out = <_ReadPage>[];
  for (var i = 0; i < images.length; i++) {
    job.check();
    job.status.value = '${t('convReadingPage')} ${i + 1} / ${images.length}';
    final ocr = await recognizePages([images[i]], script, caller: caller);
    final (w, h) = await readImageDimensions(images[i]);
    out.add((picture: images[i], width: w, height: h, segs: ocr.isEmpty ? const [] : _ocrSegs(ocr.first)));
  }
  return out;
}

/// Pages of a PDF: words are read straight from pages that hold text, and by the text reader from scanned pages.
Future<List<_ReadPage>> _readPdf(_Job job, Uint8List pdf, String caller) async {
  await pdfrxFlutterInitialize();
  final doc = await PdfDocument.openData(pdf);
  final out = <_ReadPage>[];
  OcrScript? script;
  try {
    final total = doc.pages.length;
    for (var i = 0; i < total; i++) {
      job.check();
      job.status.value = '${t('convPage')} ${i + 1} / $total';
      final page = doc.pages[i];
      final jpg = await _renderPageJpg(doc, i, 2000);
      final (w, h) = await readImageDimensions(jpg);
      final pt = await page.loadStructuredText();
      if (pt.fullText.trim().length >= 12) {
        final k = w / page.width; // PDF points to picture pixels
        final ph = page.height;
        out.add((
          picture: jpg,
          width: w,
          height: h,
          segs: [
            for (final f in pt.fragments)
              if (f.text.trim().isNotEmpty)
                (text: f.text, l: f.bounds.left * k, t: (ph - f.bounds.top) * k, r: f.bounds.right * k, b: (ph - f.bounds.bottom) * k),
          ],
        ));
      } else {
        job.status.value = '${t('convReadingPage')} ${i + 1} / $total';
        script ??= await loadOcrScript();
        final ocr = await recognizePages([jpg], script, caller: caller);
        out.add((picture: jpg, width: w, height: h, segs: ocr.isEmpty ? const [] : _ocrSegs(ocr.first)));
      }
    }
  } finally {
    await doc.dispose();
  }
  return out;
}

Future<File> _writeXlsxFile(List<_ReadPage> pages, String name) async {
  final sheets = <XSheet>[];
  for (var i = 0; i < pages.length; i++) {
    final rows = segmentsToRows(pages[i].segs, pages[i].width.toDouble());
    if (rows.isNotEmpty) sheets.add(XSheet('Page ${i + 1}', rows));
  }
  if (sheets.isEmpty) throw StateError(t('nothingToRead'));
  final dir = await getTemporaryDirectory();
  final f = File('${dir.path}/${_safe(name)}.xlsx');
  await f.writeAsBytes(await compute(_xlsxIsolate, sheets), flush: true);
  return f;
}

Uint8List _xlsxIsolate(List<XSheet> sheets) => buildXlsx(sheets);

Future<File> _writePptxFile(List<_ReadPage> pages, String name) async {
  if (pages.isEmpty) throw StateError(t('nothingToRead'));
  final slides = [
    for (final p in pages) PptxSlide(image: p.picture, png: false, width: p.width, height: p.height, lines: p.segs),
  ];
  final dir = await getTemporaryDirectory();
  final f = File('${dir.path}/${_safe(name)}.pptx');
  await f.writeAsBytes(await compute(_pptxIsolate, slides), flush: true);
  return f;
}

Uint8List _pptxIsolate(List<PptxSlide> slides) => buildPptx(slides);

/// Scanned page pictures to Excel (one sheet per page) or PowerPoint (one slide per page).
Future<void> convertScanPagesToOffice(
  BuildContext context,
  List<Uint8List> pageImages,
  String name, {
  required bool excel,
}) async {
  if (pageImages.isEmpty) return;
  final file = await _withProgress<File>(context, t(excel ? 'toExcelTitle' : 'toPowerPointTitle'), (job) async {
    final pages = await _readImages(job, pageImages, excel ? 'scanToXlsx' : 'scanToPptx');
    job.status.value = t('convBuilding');
    return excel ? _writeXlsxFile(pages, name) : _writePptxFile(pages, name);
  });
  if (file == null || !context.mounted) return;
  await deliverFile(context, file);
}

/// A PDF to Excel or PowerPoint.
Future<void> convertPdfToOffice(
  BuildContext context,
  Future<(Uint8List bytes, String name, String folder)?> Function() pickPdf, {
  required bool excel,
}) async {
  final src = await pickPdf();
  if (src == null || !context.mounted) return;
  final file = await _withProgress<File>(context, t(excel ? 'toExcelTitle' : 'toPowerPointTitle'), (job) async {
    final pages = await _readPdf(job, src.$1, excel ? 'pdfToXlsx' : 'pdfToPptx');
    job.status.value = t('convBuilding');
    return excel ? _writeXlsxFile(pages, src.$2) : _writePptxFile(pages, src.$2);
  });
  if (file == null || !context.mounted) return;
  await deliverFile(context, file);
}

// ---- From text, and Word to text ----

/// Asks for text to convert, with its look. Null when cancelled or empty.
Future<TextBoxSpec?> _askText(BuildContext context) async {
  final r = await showTextBoxEditor(context, document: true, initial: const TextBoxSpec(size: 14));
  if (r == null || r.spec.text.trim().isEmpty) return null;
  return r.spec;
}

const _docFonts = {'Serif': 'serif', 'Mono': 'mono'};

List<DBlock> _textToBlocks(TextBoxSpec s) => [
      for (final line in s.text.split('\n'))
        DPara(
          [
            DRun(
              line.trimRight(),
              bold: s.bold || s.font == 'Bold',
              italic: s.italic,
              underline: s.underline,
              size: s.size,
              color: s.color.toARGB32() & 0xFFFFFF,
              font: _docFonts[s.font] ?? 'sans',
            ),
          ],
          align: switch (s.align) {
            TextAlign.center => DAlign.center,
            TextAlign.right => DAlign.right,
            _ => DAlign.left,
          },
          lineHeight: s.lineSpacing,
          spaceAfter: line.trim().isEmpty ? 0 : 6,
        ),
    ];

/// Text to PDF: typed or pasted text becomes a PDF in My Files.
Future<bool> convertTextToPdf(BuildContext context, {required String folder, String? givenText}) async {
  final text = givenText == null ? await _askText(context) : TextBoxSpec(text: givenText, size: 14);
  if (text == null || !context.mounted) return false;
  final saved = await _withProgress<ScanDoc>(context, t('textToPdfTitle'), (job) async {
    final file = await _writeDocx(_textToBlocks(text), 'Text');
    final bytes = await _docxToPdfBytes(file.path, job);
    job.check();
    job.status.value = t('convSaving');
    return savePdfCopyToStore(name: 'Text', folder: folder, pdfBytes: bytes);
  });
  if (saved == null || !context.mounted) return false;
  await Navigator.push(context, MaterialPageRoute(builder: (_) => PdfSuccessScreen(doc: saved)));
  return true;
}

/// Text to Word: typed or pasted text becomes a .docx file.
Future<void> convertTextToDocx(BuildContext context, {String? givenText}) async {
  final text = givenText == null ? await _askText(context) : TextBoxSpec(text: givenText, size: 14);
  if (text == null || !context.mounted) return;
  final file = await _withProgress<File>(
    context,
    t('textToWordTitle'),
    (job) => _writeDocx(_textToBlocks(text), 'Text'),
  );
  if (file == null || !context.mounted) return;
  await deliverFile(context, file);
}

/// Text to Image: typed or pasted text is laid out on pages and saved as JPG or PNG pictures.
Future<void> convertTextToImages(BuildContext context, {String? givenText}) async {
  final text = givenText == null ? await _askText(context) : TextBoxSpec(text: givenText, size: 14);
  if (text == null || !context.mounted) return;
  final png = await showGlassSheet<bool>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        NSheetTitle(t('convert')),
        NSheetRow(sf: 'gallery', hue: NHue.pink, title: t('toJpg'), onTap: () => Navigator.pop(ctx, false)),
        NSheetRow(sf: 'd2img', hue: NHue.violet, title: t('toPng'), onTap: () => Navigator.pop(ctx, true)),
      ]),
    ),
  );
  if (png == null || !context.mounted) return;
  final files = await _withProgress<List<File>>(context, t('textToImageTitle'), (job) async {
    final docxFile = await _writeDocx(_textToBlocks(text), 'Text');
    final pdf = await _docxToPdfBytes(docxFile.path, job);
    await pdfrxFlutterInitialize();
    final doc = await PdfDocument.openData(pdf);
    final dir = await getTemporaryDirectory();
    final out = <File>[];
    try {
      for (var i = 0; i < doc.pages.length; i++) {
        job.check();
        job.status.value = '${t('convPage')} ${i + 1} / ${doc.pages.length}';
        var bytes = await _renderPageJpg(doc, i, 1800);
        if (png) bytes = await jpgToPng(bytes);
        final f = File('${dir.path}/Text page ${i + 1}.${png ? 'png' : 'jpg'}');
        await f.writeAsBytes(bytes, flush: false);
        out.add(f);
      }
    } finally {
      await doc.dispose();
    }
    return out;
  });
  if (files == null || files.isEmpty || !context.mounted) return;
  await deliverFiles(context, files);
}

String _blocksToText(List<DBlock> blocks, StringBuffer out) {
  for (final b in blocks) {
    if (b is DPara) {
      out.writeln(b.plain);
    } else if (b is DTable) {
      for (final row in b.rows) {
        final cells = <String>[];
        for (final cell in row) {
          final cb = StringBuffer();
          _blocksToText(cell, cb);
          cells.add(cb.toString().trim());
        }
        out.writeln(cells.join('\t'));
      }
    }
  }
  return out.toString();
}

/// Word to Text: the words of a .docx are saved as a .txt file.
Future<void> convertDocxToText(BuildContext context, {String? docxPath}) async {
  final path = docxPath ?? await _pickDocx(context);
  if (path == null || !context.mounted) return;
  final file = await _withProgress<File>(context, t('docxToTextTitle'), (job) async {
    job.status.value = t('convReading');
    final doc = await Isolate.run(() => readDocx(File(path).readAsBytesSync()));
    job.check();
    final txt = _blocksToText(doc.blocks, StringBuffer()).trim();
    if (txt.isEmpty) throw StateError(t('nothingToRead'));
    final dir = await getTemporaryDirectory();
    final f = File('${dir.path}/${_safe(_baseName(path))}.txt');
    await f.writeAsString(txt, flush: true);
    return f;
  });
  if (file == null || !context.mounted) return;
  await deliverFile(context, file);
}

/// Turns a picked .txt file into a temporary PDF file. Returns the PDF path, or null when cancelled or failed.
Future<String?> textFileToTempPdf(BuildContext context, String txtPath) async {
  final text = await File(txtPath).readAsString();
  if (!context.mounted) return null;
  final file = await _withProgress<File>(context, t('docsToPdfTitle'), (job) async {
    final docx = await _writeDocx(_textToBlocks(TextBoxSpec(text: text, size: 12)), 'Text');
    final bytes = await _docxToPdfBytes(docx.path, job);
    final dir = await getTemporaryDirectory();
    final f = File('${dir.path}/${_safe(_baseName(txtPath))}.pdf');
    await f.writeAsBytes(bytes, flush: true);
    return f;
  });
  return file?.path;
}

/// Turns a picked .docx into a temporary PDF file so every PDF tool can work on it.
/// Returns the PDF path, or null when cancelled or failed.
Future<String?> docxToTempPdf(BuildContext context, String docxPath) async {
  final file = await _withProgress<File>(context, t('docsToPdfTitle'), (job) async {
    final bytes = await _docxToPdfBytes(docxPath, job);
    final dir = await getTemporaryDirectory();
    final f = File('${dir.path}/${_safe(_baseName(docxPath))}.pdf');
    await f.writeAsBytes(bytes, flush: true);
    return f;
  });
  return file?.path;
}
