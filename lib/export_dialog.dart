import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'imaging.dart';
import 'l10n.dart';
import 'pdf_builder.dart';
import 'store.dart';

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

enum _Action { share, save }

// Keeps the full pixel size as long as possible: lower JPEG quality first, then shrink.
const _attempts = [(1.0, 92), (1.0, 85), (1.0, 78), (0.85, 75), (0.7, 70), (0.55, 60), (0.45, 50), (0.35, 40)];

/// Share a document (WhatsApp, Gmail, Drive and so on) or save it on the phone, as PDF
/// (optionally smaller and password protected), pictures, or text. Masked or unmasked
/// copy when the document has mask boxes. The library copy is never changed.
Future<void> exportDialog(BuildContext context, ScanDoc d, {ExportFormat format = ExportFormat.pdf}) async {
  var masked = true;
  var watermark = true;
  final pw1 = TextEditingController(), pw2 = TextEditingController();
  final size = TextEditingController(text: '1');
  final action = await showDialog<_Action>(
    context: context,
    builder: (_) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        title: Text(t('shareTitle')),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownButton<ExportFormat>(
              isExpanded: true,
              value: format,
              items: [for (final f in ExportFormat.values) DropdownMenuItem(value: f, child: Text(f.label))],
              onChanged: (v) => set(() => format = v!),
            ),
            if (format == ExportFormat.pdfSmall) ...[
              Wrap(spacing: 8, children: [
                for (final mb in ['10', '5', '2', '1'])
                  ActionChip(label: Text('$mb MB'), onPressed: () => set(() => size.text = mb)),
              ]),
              TextField(
                  controller: size,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: t('maxSize'))),
            ],
            if (d.hasMask && format != ExportFormat.txt)
              RadioGroup<bool>(
                groupValue: masked,
                onChanged: (v) => set(() => masked = v!),
                child: Column(children: [
                  RadioListTile<bool>(
                      value: true, title: Text(t('masked')), subtitle: Text(t('maskedSub'))),
                  RadioListTile<bool>(value: false, title: Text(t('unmasked')), subtitle: Text(t('unmaskedSub'))),
                ]),
              ),
            if (d.hasWatermark && format != ExportFormat.txt)
              CheckboxListTile(
                  title: Text(t('includeWatermark')),
                  value: watermark,
                  onChanged: (v) => set(() => watermark = v!)),
            if (format.isPdf) ...[
              TextField(
                  controller: pw1,
                  obscureText: true,
                  decoration: InputDecoration(labelText: t('password'))),
              TextField(
                  controller: pw2,
                  obscureText: true,
                  decoration: InputDecoration(labelText: t('repeatPassword'))),
            ],
          ]),
        ),
        actionsOverflowButtonSpacing: 4,
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(t('cancel'))),
          OutlinedButton.icon(
            icon: const Icon(Icons.download),
            label: Text(t('saveToPhone')),
            onPressed: () => _checkThen(ctx, format, pw1, pw2, size, _Action.save),
          ),
          FilledButton.icon(
            icon: const Icon(Icons.share),
            label: Text(t('shareBtn')),
            onPressed: () => _checkThen(ctx, format, pw1, pw2, size, _Action.share),
          ),
        ],
      ),
    ),
  );
  final password = pw1.text;
  final maxBytes = ((double.tryParse(size.text) ?? 1) * 1024 * 1024).round();
  pw1.dispose();
  pw2.dispose();
  size.dispose();
  if (action == null || !context.mounted) return;

  // Show that something is happening: a big PDF can take a while.
  final status = ValueNotifier<String>('Preparing...');
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(children: [
          const CircularProgressIndicator(),
          const SizedBox(width: 20),
          Expanded(child: ValueListenableBuilder<String>(valueListenable: status, builder: (_, v, _) => Text(v))),
        ]),
      ),
    ),
  );
  var progressOpen = true;
  void closeProgress() {
    if (progressOpen && context.mounted) Navigator.of(context, rootNavigator: true).pop();
    progressOpen = false;
  }

  try {
    final files = await _prepare(d, format, masked, watermark, password, maxBytes, status);
    closeProgress();
    if (!context.mounted) return;
    if (action == _Action.share) {
      await SharePlus.instance.share(ShareParams(files: [for (final f in files) XFile(f.path)]));
    } else {
      final saved = await _save(files);
      if (saved && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(t('savedMsg'))));
      }
    }
  } catch (e) {
    closeProgress();
    if (context.mounted) {
      await showDialog<void>(
        context: context,
        builder: (_) => AlertDialog(
          title: Text(t('couldNotFinish')),
          content: SingleChildScrollView(child: SelectableText('$e')),
          actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(t('ok')))],
        ),
      );
    }
  } finally {
    status.dispose();
  }
}

void _checkThen(BuildContext ctx, ExportFormat format, TextEditingController pw1, TextEditingController pw2,
    TextEditingController size, _Action action) {
  String? problem;
  if (format.isPdf && pw1.text != pw2.text) problem = 'Passwords do not match';
  if (format == ExportFormat.pdfSmall && ((double.tryParse(size.text) ?? 0) <= 0)) {
    problem = 'Enter a size in MB, for example 1';
  }
  if (problem != null) {
    ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(problem)));
    return;
  }
  Navigator.pop(ctx, action);
}

/// Builds the file(s) to share or save, in the temporary folder.
Future<List<File>> _prepare(ScanDoc d, ExportFormat format, bool masked, bool watermark, String password,
    int maxBytes, ValueNotifier<String> status) async {
  final dir = await getTemporaryDirectory();
  final safe = d.name.replaceAll(RegExp(r'[^A-Za-z0-9 _.-]'), '_');
  final tag = [
    if (d.hasMask && format != ExportFormat.txt) masked ? 'masked' : 'unmasked',
    if (d.hasWatermark && !watermark && format != ExportFormat.txt) 'no watermark',
  ].join(', ');

  if (format == ExportFormat.txt) {
    if (d.text.trim().isEmpty) throw StateError('This document has no text. Save it with OCR on.');
    final f = File('${dir.path}/$safe.txt');
    await f.writeAsString(d.text);
    return [f];
  }

  final saves = Store.loadPages(d);
  final pages = <Uint8List>[];
  for (var i = 0; i < saves.length; i++) {
    status.value = 'Preparing page ${i + 1} of ${saves.length}';
    pages.add(await Store.renderPage(saves[i], masked: masked, watermark: watermark));
  }

  if (format.isPdf) {
    status.value = 'Building the PDF';
    final ocr = Store.loadOcr(d); // read from the masked pages, so no hidden digits in it
    var bytes = await buildPdf(pages, ocr: ocr, password: password);
    if (format == ExportFormat.pdfSmall) {
      Uint8List? best;
      var n = 0;
      for (final (scale, quality) in _attempts) {
        status.value = 'Making it smaller (try ${++n} of ${_attempts.length})';
        final small = [for (final p in pages) await recompress(p, scale, quality)];
        final pdf = await buildPdf(small, ocr: ocr, password: password);
        if (best == null || pdf.length < best.length) best = pdf;
        if (pdf.length <= maxBytes) break;
      }
      bytes = best!;
      if (bytes.length > maxBytes) {
        status.value = 'Smallest possible is ${(bytes.length / 1048576).toStringAsFixed(2)} MB';
      }
    }
    final tags = [if (tag.isNotEmpty) tag, if (password.isNotEmpty) 'protected'];
    final f = File('${dir.path}/$safe${tags.isEmpty ? '' : ' (${tags.join(', ')})'}.pdf');
    await f.writeAsBytes(bytes);
    return [f];
  }

  final ext = format == ExportFormat.png ? 'png' : 'jpg';
  final files = <File>[];
  for (var i = 0; i < pages.length; i++) {
    status.value = 'Saving picture ${i + 1} of ${pages.length}';
    final f = File('${dir.path}/$safe${tag.isEmpty ? '' : ' ($tag)'} page ${i + 1}.$ext');
    await f.writeAsBytes(format == ExportFormat.png ? await jpgToPng(pages[i]) : pages[i]);
    files.add(f);
  }
  return files;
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
    mime = name.endsWith('.pdf') ? 'application/pdf' : (name.endsWith('.txt') ? 'text/plain' : 'image/*');
  } else {
    final zip = Archive();
    for (final f in files) {
      final b = await f.readAsBytes();
      zip.addFile(ArchiveFile(f.path.split('/').last, b.length, b));
    }
    final encoded = ZipEncoder().encode(zip);
    bytes = Uint8List.fromList(encoded);
    name = '${files.first.path.split('/').last.replaceAll(RegExp(r' page \d+\.\w+$'), '')}.zip';
    mime = 'application/zip';
  }
  final saved = await FilePicker.saveFile(fileName: name, bytes: bytes, mimeType: mime, dialogTitle: 'Save to');
  return saved != null;
}

/// Asks whether to save a ready file on the phone or share it, then does it.
Future<void> deliverFile(BuildContext context, File f) async {
  final action = await showDialog<_Action>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(t('shareTitle')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(t('cancel'))),
        OutlinedButton.icon(
            icon: const Icon(Icons.download),
            label: Text(t('saveToPhone')),
            onPressed: () => Navigator.pop(ctx, _Action.save)),
        FilledButton.icon(
            icon: const Icon(Icons.share), label: Text(t('shareBtn')), onPressed: () => Navigator.pop(ctx, _Action.share)),
      ],
    ),
  );
  if (action == null || !context.mounted) return;
  if (action == _Action.share) {
    await SharePlus.instance.share(ShareParams(files: [XFile(f.path)]));
  } else if (await _save([f]) && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('savedMsg'))));
  }
}
