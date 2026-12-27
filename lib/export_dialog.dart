import 'dart:io';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import 'design/document_row.dart';
import 'design/progress_sheet.dart';
import 'design/tokens.dart';
import 'imaging.dart';
import 'l10n.dart';
import 'pdf_builder.dart';
import 'screens/pdf_success_screen.dart';
import 'store.dart';
import 'design/glass_surface.dart' show showGlassSheet;

enum ExportFormat {
  pdf,
  pdfSmall,
  jpg,
  png,
  txt;

  String get label => switch (this) {
    pdf => 'PDF',
    pdfSmall => t('pdfSize'),
    jpg => t('fmtJpg'),
    png => t('fmtPng'),
    txt => t('fmtTxt'),
  };
  bool get isPdf => this == pdf || this == pdfSmall;
}

enum _Action { share, save, print }

// Keeps the full pixel size as long as possible: lower JPEG quality first, then shrink.
const _attempts = [
  (1.0, 92),
  (1.0, 85),
  (1.0, 78),
  (0.85, 75),
  (0.7, 70),
  (0.55, 60),
  (0.45, 50),
  (0.35, 40),
];

/// Share a document (WhatsApp, Gmail, Drive and so on) or save it on the phone, as PDF
/// (optionally smaller and password protected), pictures, or text. Masked or unmasked
/// copy when the document has mask boxes. The library copy is never changed.
enum _SizeUnit { kb, mb }

Future<void> exportDialog(
  BuildContext context,
  ScanDoc d, {
  ExportFormat format = ExportFormat.pdf,
  bool isNewCreation = false,
}) async {
  var masked = true;
  var watermark = true;
  var protectWithPassword = false;
  var pageSize = defaultPageSize.value;
  var marginMode = defaultMargin.value;
  var unit = _SizeUnit.kb;
  var zipIt = false;
  var compressPreset = 'recommended'; // recommended | high | small | custom
  final origBytes = d.pdfSizeBytes ?? 0;
  final defaultKb = origBytes > 0
      ? ((origBytes * 0.55) / 1000).round().clamp(20, 500)
      : 500;
  final nameCtrl = TextEditingController(text: d.name);
  final pw1 = TextEditingController(), pw2 = TextEditingController();
  final size = TextEditingController(text: '$defaultKb');
  final origSize = formatBytes(d.pdfSizeBytes);
  final isTablet = MediaQuery.sizeOf(context).width >= 760;
  final pictureBytes = d.isFile
      ? 0
      : [for (var i = 0; i < d.pages; i++) if (d.page(i).existsSync()) d.page(i).lengthSync()].fold<int>(0, (a, b) => a + b);

  Widget buildSheetBody(BuildContext ctx, void Function(void Function()) set) {
    final tk = AppTokens.of(ctx);
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          AppSpace.s20,
          AppSpace.s8,
          AppSpace.s20,
          AppSpace.s20 + MediaQuery.viewInsetsOf(ctx).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(t('exportTitle'), style: AppType.section(ctx)),
                ),
                IconButton(
                  tooltip: t('close'),
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.s8),

            // Document summary row with thumbnail, editable filename, page count & size
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    width: 40,
                    height: 52,
                    color: tk.raised,
                    child: d.locked
                        ? Icon(
                            Icons.lock_outline_rounded,
                            size: 18,
                            color: tk.protect,
                          )
                        : (d.thumb.existsSync()
                              ? Image.file(
                                  d.thumb,
                                  fit: BoxFit.cover,
                                  cacheWidth: 100,
                                )
                              : Icon(
                                  Icons.description_outlined,
                                  color: tk.textSupporting,
                                )),
                  ),
                ),
                const SizedBox(width: AppSpace.s12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextField(
                        controller: nameCtrl,
                        style: AppType.toolTitle(ctx),
                        decoration: InputDecoration(
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          hintText: t('name'),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        [
                          formatPagesCount(d.pages),
                          if (origSize.isNotEmpty) origSize,
                        ].join(' · '),
                        style: AppType.metadata(ctx),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        t('sizeEst').replaceAll(
                          '{size}',
                          formatBytes(
                            _estimateBytes(
                              d,
                              format,
                              pictureBytes,
                              (double.tryParse(size.text) ?? 0) * (unit == _SizeUnit.kb ? 1000 : 1000 * 1000),
                            ),
                          ),
                        ),
                        style: AppType.metadata(ctx),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.s16),

            // Format selector
            Text(t('formatLabel'), style: AppType.metadata(ctx)),
            const SizedBox(height: AppSpace.s8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final f in ExportFormat.values)
                  ChoiceChip(
                    label: Text(f.label),
                    selected: format == f,
                    onSelected: (_) => set(() => format = f),
                  ),
              ],
            ),

            if (format == ExportFormat.pdfSmall) ...[
              const SizedBox(height: AppSpace.s16),
              if (origSize.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    'Original size: $origSize',
                    style: AppType.metadata(ctx),
                  ),
                ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final item in [
                    ('recommended', 'Balanced', 0.55),
                    ('high', 'High quality', 0.80),
                    ('small', 'Maximum compression', 0.30),
                    ('custom', 'Custom size', 0.0),
                  ])
                    ChoiceChip(
                      label: Text(item.$2),
                      selected: compressPreset == item.$1,
                      onSelected: (_) => set(() {
                        compressPreset = item.$1;
                        if (item.$3 > 0 && origBytes > 0) {
                          final targetKb = ((origBytes * item.$3) / 1000)
                              .round()
                              .clamp(10, 50000);
                          unit = _SizeUnit.kb;
                          size.text = '$targetKb';
                        }
                      }),
                    ),
                ],
              ),
              if (compressPreset != 'custom' && origBytes > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'Estimated target: ~${size.text} KB',
                    style: AppType.metadata(ctx),
                  ),
                ),
              if (compressPreset == 'custom') ...[
                const SizedBox(height: AppSpace.s8),
                if (origBytes > 0)
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final preset in [
                        (100, _SizeUnit.kb, '100 KB', 100 * 1000),
                        (200, _SizeUnit.kb, '200 KB', 200 * 1000),
                        (500, _SizeUnit.kb, '500 KB', 500 * 1000),
                        (1, _SizeUnit.mb, '1 MB', 1000 * 1000),
                        (2, _SizeUnit.mb, '2 MB', 2 * 1000 * 1000),
                      ])
                        if (preset.$4 < origBytes)
                          ActionChip(
                            label: Text(preset.$3),
                            onPressed: () => set(() {
                              unit = preset.$2;
                              size.text = '${preset.$1}';
                            }),
                          ),
                    ],
                  ),
                const SizedBox(height: AppSpace.s8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: size,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText:
                              '${t('compressPdfTitle')} (${unit == _SizeUnit.kb ? 'KB' : 'MB'})',
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpace.s8),
                    SegmentedButton<_SizeUnit>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(value: _SizeUnit.kb, label: Text('KB')),
                        ButtonSegment(value: _SizeUnit.mb, label: Text('MB')),
                      ],
                      selected: {unit},
                      onSelectionChanged: (v) => set(() => unit = v.first),
                    ),
                  ],
                ),
              ],
            ],

            if (d.hasMask && format != ExportFormat.txt) ...[
              const SizedBox(height: AppSpace.s12),
              RadioGroup<bool>(
                groupValue: masked,
                onChanged: (v) => set(() => masked = v!),
                child: Column(
                  children: [
                    RadioListTile<bool>(
                      contentPadding: EdgeInsets.zero,
                      value: true,
                      title: Text(t('masked')),
                      subtitle: Text(t('maskedSub')),
                    ),
                    RadioListTile<bool>(
                      contentPadding: EdgeInsets.zero,
                      value: false,
                      title: Text(t('unmasked')),
                      subtitle: Text(t('unmaskedSub')),
                    ),
                  ],
                ),
              ),
            ],

            if (d.hasWatermark && format != ExportFormat.txt)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(t('includeWatermark')),
                value: watermark,
                onChanged: (v) => set(() => watermark = v),
              ),

            if (format.isPdf) ...[
              const SizedBox(height: AppSpace.s8),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(bottom: AppSpace.s8),
                title: Text(t('pdfOptions'), style: AppType.body(ctx)),
                subtitle: Text(
                  '${pageSize == PdfPageSizeMode.fit ? t('fitPage') : 'A4'} · '
                  '${marginMode == PdfMarginMode.none ? t('noMargins') : t('standardMargins')}',
                  style: AppType.metadata(ctx),
                ),
                children: [
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(t('pageSize'), style: AppType.metadata(ctx)),
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<PdfPageSizeMode>(
                      showSelectedIcon: false,
                      segments: [
                        ButtonSegment(
                          value: PdfPageSizeMode.fit,
                          label: Text(t('fitPage')),
                        ),
                        const ButtonSegment(
                          value: PdfPageSizeMode.a4,
                          label: Text('A4'),
                        ),
                      ],
                      selected: {pageSize},
                      onSelectionChanged: (v) => set(() => pageSize = v.first),
                    ),
                  ),
                  const SizedBox(height: AppSpace.s12),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(t('margins'), style: AppType.metadata(ctx)),
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<PdfMarginMode>(
                      showSelectedIcon: false,
                      segments: [
                        ButtonSegment(
                          value: PdfMarginMode.none,
                          label: Text(t('noMargins')),
                        ),
                        ButtonSegment(
                          value: PdfMarginMode.standard,
                          label: Text(t('standardMargins')),
                        ),
                      ],
                      selected: {marginMode},
                      onSelectionChanged: (v) =>
                          set(() => marginMode = v.first),
                    ),
                  ),
                  const SizedBox(height: AppSpace.s8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    secondary: const Icon(Icons.lock_outline_rounded),
                    title: Text(t('protectWithPassword')),
                    value: protectWithPassword,
                    onChanged: (v) => set(() {
                      protectWithPassword = v;
                      if (!v) {
                        pw1.clear();
                        pw2.clear();
                      }
                    }),
                  ),
                  if (protectWithPassword) ...[
                    const SizedBox(height: AppSpace.s8),
                    TextField(
                      controller: pw1,
                      obscureText: true,
                      decoration: InputDecoration(labelText: t('password')),
                    ),
                    const SizedBox(height: AppSpace.s8),
                    TextField(
                      controller: pw2,
                      obscureText: true,
                      decoration: InputDecoration(
                        labelText: t('repeatPassword'),
                      ),
                    ),
                  ],
                ],
              ),
            ],

            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              secondary: const Icon(Icons.folder_zip_outlined),
              title: Text(t('zipPack')),
              value: zipIt,
              onChanged: (v) => set(() => zipIt = v),
            ),
            const SizedBox(height: AppSpace.s12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.download_outlined, size: 18),
                    label: Text(t('saveToPhone')),
                    onPressed: () => _checkThen(
                      ctx,
                      format,
                      protectWithPassword,
                      pw1,
                      pw2,
                      size,
                      _Action.save,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpace.s12),
                Expanded(
                  child: FilledButton.icon(
                    icon: const Icon(Icons.ios_share_rounded, size: 18),
                    label: Text(t('shareBtn')),
                    onPressed: () => _checkThen(
                      ctx,
                      format,
                      protectWithPassword,
                      pw1,
                      pw2,
                      size,
                      _Action.share,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.s8),
            TextButton.icon(
              icon: const Icon(Icons.print_outlined, size: 18),
              label: Text(t('printBtn')),
              onPressed: () => Navigator.pop(ctx, _Action.print),
            ),
          ],
        ),
      ),
    );
  }

  final action = isTablet
      ? await showDialog<_Action>(
          context: context,
          builder: (_) => Dialog(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: StatefulBuilder(builder: buildSheetBody),
            ),
          ),
        )
      : await showGlassSheet<_Action>(
          context: context,
          isScrollControlled: true,
          showDragHandle: true,
          builder: (_) => StatefulBuilder(builder: buildSheetBody),
        );

  final exportName = nameCtrl.text.trim().isEmpty
      ? d.name
      : nameCtrl.text.trim();
  final password = protectWithPassword ? pw1.text : '';
  final parsedSize = double.tryParse(size.text) ?? 500;
  final multiplier = unit == _SizeUnit.kb ? 1000 : 1000 * 1000;
  final maxBytes = (parsedSize * multiplier).round();
  final targetLabel =
      '${size.text.trim()} ${unit == _SizeUnit.kb ? 'KB' : 'MB'}';
  nameCtrl.dispose();
  pw1.dispose();
  pw2.dispose();
  size.dispose();
  if (action == null || !context.mounted) return;

  final status = ValueNotifier<String>('Preparing...');
  var cancelled = false;
  showGlassSheet<void>(
    context: context,
    isDismissible: false,
    enableDrag: false,
    backgroundColor: Colors.transparent,
    builder: (_) => ValueListenableBuilder<String>(
      valueListenable: status,
      builder: (_, v, _) => ProgressSheet(
        title: format == ExportFormat.pdfSmall
            ? t('compressPdfTitle')
            : t('exportTitle'),
        status: v,
        cancelLabel: t('cancel'),
        onCancel: () {
          cancelled = true;
          if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
        },
      ),
    ),
  );
  var progressOpen = true;
  void closeProgress() {
    if (progressOpen && !cancelled && context.mounted) {
      Navigator.of(context, rootNavigator: true).pop();
    }
    progressOpen = false;
  }

  try {
    final printing = action == _Action.print;
    var files = await _prepare(
      d,
      exportName,
      printing ? ExportFormat.pdf : format,
      masked,
      watermark,
      printing ? '' : password,
      maxBytes,
      status,
      pageSize: pageSize,
      marginMode: marginMode,
      isCancelled: () => cancelled,
    );
    closeProgress();
    if (cancelled || !context.mounted) return;

    if (!printing && format == ExportFormat.pdfSmall && files.isNotEmpty) {
      final actualBytes = files.first.lengthSync();
      if (actualBytes > maxBytes) {
        final keepSmallest = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(t('sizeMissTitle').replaceAll('{target}', targetLabel)),
            content: Text(
              t('sizeMissSub').replaceAll('{actual}', formatBytes(actualBytes)),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(t('cancel')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(t('save')),
              ),
            ],
          ),
        );
        if (keepSmallest != true || !context.mounted) return;
      }
    }

    if (printing) {
      final bytes = await files.first.readAsBytes();
      await Printing.layoutPdf(name: exportName, onLayout: (_) async => bytes);
      return;
    }
    if (zipIt) files = [await _zipFiles(files, exportName)];

    if (action == _Action.share) {
      await SharePlus.instance.share(
        ShareParams(files: [for (final f in files) XFile(f.path)]),
      );
      if (isNewCreation && context.mounted) {
        await Navigator.push<void>(
          context,
          MaterialPageRoute(builder: (_) => PdfSuccessScreen(doc: d)),
        );
      }
    } else {
      final saved = await _save(files);
      if (saved && context.mounted) {
        HapticFeedback.lightImpact();
        if (isNewCreation) {
          await Navigator.push<void>(
            context,
            MaterialPageRoute(builder: (_) => PdfSuccessScreen(doc: d)),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                zipIt
                    ? '${t('savedToPhone')} (${formatBytes(files.first.lengthSync())})'
                    : '${t('pdfSaved')} (${formatBytes(files.first.lengthSync())})',
              ),
            ),
          );
        }
      }
    }
  } catch (e) {
    closeProgress();
    if (!cancelled && context.mounted) {
      await showDialog<void>(
        context: context,
        builder: (_) => AlertDialog(
          title: Text(t('couldNotFinish')),
          content: SingleChildScrollView(child: SelectableText('$e')),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(t('ok')),
            ),
          ],
        ),
      );
    }
  } finally {
    status.dispose();
  }
}

void _checkThen(
  BuildContext ctx,
  ExportFormat format,
  bool protectWithPassword,
  TextEditingController pw1,
  TextEditingController pw2,
  TextEditingController size,
  _Action action,
) {
  String? problem;
  if (format.isPdf && protectWithPassword) {
    if (pw1.text.isEmpty) {
      problem = t('password');
    } else if (pw1.text != pw2.text) {
      problem = 'Passwords do not match';
    }
  }
  if (format == ExportFormat.pdfSmall &&
      ((double.tryParse(size.text) ?? 0) <= 0)) {
    problem = 'Enter a valid target size';
  }
  if (problem != null) {
    ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(problem)));
    return;
  }
  Navigator.pop(ctx, action);
}

/// Rough size of what will be made, shown in the save sheet. Pictures that are already
/// JPEG keep their size; PNG is bigger; a smaller PDF stops at the size the user chose.
int _estimateBytes(ScanDoc d, ExportFormat f, int pictureBytes, double targetBytes) {
  final pdf = d.pdfSizeBytes ?? pictureBytes;
  switch (f) {
    case ExportFormat.pdf:
      return pdf;
    case ExportFormat.pdfSmall:
      return targetBytes > 0 && targetBytes < pdf ? targetBytes.round() : pdf;
    case ExportFormat.jpg:
      return pictureBytes;
    case ExportFormat.png:
      return pictureBytes * 3;
    case ExportFormat.txt:
      return d.text.length;
  }
}

/// Puts the prepared files into one ZIP file in the temporary folder.
Future<File> _zipFiles(List<File> files, String exportName) async {
  final zip = Archive();
  for (final f in files) {
    final b = await f.readAsBytes();
    zip.addFile(ArchiveFile(f.path.split('/').last, b.length, b));
  }
  final dir = await getTemporaryDirectory();
  final safe = exportName.replaceAll(RegExp(r'[^A-Za-z0-9 _.-]'), '_');
  final out = File('${dir.path}/$safe.zip');
  await out.writeAsBytes(ZipEncoder().encode(zip), flush: true);
  return out;
}

/// Builds the file(s) to share or save, in the temporary folder.
Future<List<File>> _prepare(
  ScanDoc d,
  String exportName,
  ExportFormat format,
  bool masked,
  bool watermark,
  String password,
  int maxBytes,
  ValueNotifier<String> status, {
  PdfPageSizeMode pageSize = PdfPageSizeMode.fit,
  PdfMarginMode marginMode = PdfMarginMode.none,
  bool Function()? isCancelled,
}) async {
  final dir = await getTemporaryDirectory();
  final safe = exportName.replaceAll(RegExp(r'[^A-Za-z0-9 _.-]'), '_');
  final tag = [
    if (d.hasMask && format != ExportFormat.txt) masked ? 'masked' : 'unmasked',
    if (d.hasWatermark && !watermark && format != ExportFormat.txt)
      'no watermark',
  ].join(', ');

  if (format == ExportFormat.txt) {
    if (d.text.trim().isEmpty) {
      throw StateError('This document has no text. Save it with OCR on.');
    }
    final f = File('${dir.path}/$safe.txt');
    await f.writeAsString(d.text);
    return [f];
  }

  // Fast path: reuse saved doc.pdf directly for ordinary unmodified PDF exports.
  if (format == ExportFormat.pdf &&
      password.isEmpty &&
      pageSize == PdfPageSizeMode.fit &&
      marginMode == PdfMarginMode.none &&
      (!d.hasMask || masked) &&
      (!d.hasWatermark || watermark) &&
      d.pdf.existsSync()) {
    status.value = 'Preparing PDF…';
    final tags = [if (tag.isNotEmpty) tag];
    final out = File(
      '${dir.path}/$safe${tags.isEmpty ? '' : ' (${tags.join(', ')})'}.pdf',
    );
    await d.pdf.copy(out.path);
    return [out];
  }

  final saves = Store.loadPages(d);
  final pages = <Uint8List>[];
  for (var i = 0; i < saves.length; i++) {
    status.value = 'Preparing page ${i + 1} of ${saves.length}';
    pages.add(
      await Store.renderPage(saves[i], masked: masked, watermark: watermark),
    );
  }

  if (format.isPdf) {
    status.value = 'Building the PDF';
    final ocr = Store.loadOcr(
      d,
    ); // read from the masked pages, so no hidden digits in it
    var bytes = await buildPdf(
      pages,
      ocr: ocr,
      password: password,
      pageSize: pageSize,
      marginMode: marginMode,
    );
    if (format == ExportFormat.pdfSmall) {
      Uint8List? best;
      var n = 0;
      for (final (scale, quality) in _attempts) {
        if (isCancelled?.call() == true) throw StateError('Cancelled');
        status.value = 'Making it smaller (try ${++n} of ${_attempts.length})';
        final small = [
          for (final p in pages) await recompress(p, scale, quality),
        ];
        final pdf = await buildPdf(small, ocr: ocr, password: password);
        if (best == null || pdf.length < best.length) best = pdf;
        if (pdf.length <= maxBytes) break;
      }
      bytes = best!;
      if (bytes.length > maxBytes) {
        status.value =
            'Smallest possible is ${(bytes.length / 1048576).toStringAsFixed(2)} MB';
      }
    }
    final tags = [
      if (tag.isNotEmpty) tag,
      if (password.isNotEmpty) 'protected',
    ];
    final f = File(
      '${dir.path}/$safe${tags.isEmpty ? '' : ' (${tags.join(', ')})'}.pdf',
    );
    await f.writeAsBytes(bytes);
    return [f];
  }

  final ext = format == ExportFormat.png ? 'png' : 'jpg';
  final files = <File>[];
  for (var i = 0; i < pages.length; i++) {
    status.value = 'Saving picture ${i + 1} of ${pages.length}';
    final f = File(
      '${dir.path}/$safe${tag.isEmpty ? '' : ' ($tag)'} page ${i + 1}.$ext',
    );
    await f.writeAsBytes(
      format == ExportFormat.png ? await jpgToPng(pages[i]) : pages[i],
    );
    files.add(f);
  }
  return files;
}

/// Saves a copy of one document straight to a place the user picks on the phone (Documents, Downloads, Drive,
/// or the Files app on iPhone). A scan becomes a PDF; a Word or text file is copied as it is.
/// Returns true when it was saved.
Future<bool> saveDocToPhone(BuildContext context, ScanDoc d) async {
  try {
    final List<File> files;
    if (d.isFile) {
      files = [d.file];
    } else {
      files = await _prepare(d, d.name, ExportFormat.pdf, true, true, '', 1 << 40, ValueNotifier<String>(''));
    }
    final ok = await _save(files);
    if (ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('savedToPhone')), persist: false, duration: const Duration(seconds: 3)));
    }
    return ok;
  } catch (e) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'), persist: false));
    return false;
  }
}

/// Lets the user choose where on the phone to save (Downloads, Documents, Drive...).
/// Several pictures go into one ZIP file. Returns false when the user cancelled.
Future<bool> _save(List<File> files) async {
  late String name;
  late Uint8List bytes;
  late String mime;
  if (files.length == 1) {
    name = files.first.path.split('/').last;
    bytes = await files.first.readAsBytes();
    mime = name.endsWith('.pdf')
        ? 'application/pdf'
        : name.endsWith('.zip')
        ? 'application/zip'
        : name.endsWith('.docx')
            ? 'application/vnd.openxmlformats-officedocument.wordprocessingml.document'
            : (name.endsWith('.txt') ? 'text/plain' : 'image/*');
  } else {
    final zip = Archive();
    for (final f in files) {
      final b = await f.readAsBytes();
      zip.addFile(ArchiveFile(f.path.split('/').last, b.length, b));
    }
    final encoded = ZipEncoder().encode(zip);
    bytes = Uint8List.fromList(encoded);
    name =
        '${files.first.path.split('/').last.replaceAll(RegExp(r' page \d+\.\w+$'), '')}.zip';
    mime = 'application/zip';
  }
  final saved = await FilePicker.saveFile(
    fileName: name,
    bytes: bytes,
    mimeType: mime,
    dialogTitle: 'Save to',
  );
  return saved != null;
}

/// Saves a ready file in My Files and offers Share. Several files go in one ZIP.
Future<void> deliverFile(BuildContext context, File f) => deliverFiles(context, [f]);

/// Same as [deliverFile] for several files. Several files are saved together in one ZIP.
Future<void> deliverFiles(BuildContext context, List<File> files) async {
  File out = files.first;
  if (files.length > 1) {
    final zip = Archive();
    for (final f in files) {
      final b = await f.readAsBytes();
      zip.addFile(ArchiveFile(f.path.split('/').last, b.length, b));
    }
    final dir = await getTemporaryDirectory();
    final name = files.first.path.split('/').last.replaceAll(RegExp(r' page \d+\.\w+$'), '');
    out = File('${dir.path}/${name.replaceAll(RegExp(r'\.\w+$'), '')}.zip');
    await out.writeAsBytes(ZipEncoder().encode(zip), flush: true);
  }
  await Store.saveFile(out);
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      persist: false,
      duration: const Duration(seconds: 3),
      content: Text(t('savedInMyFiles')),
      action: SnackBarAction(
        label: t('shareBtn'),
        onPressed: () => SharePlus.instance.share(ShareParams(files: [XFile(out.path)])),
      ),
    ),
  );
}
