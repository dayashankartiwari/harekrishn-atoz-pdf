import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'imaging.dart';
import 'pdf_builder.dart';
import 'store.dart';

enum ExportFormat {
  pdf('PDF'),
  pdfSmall('PDF, smaller file'),
  jpg('Pictures (JPG)'),
  png('Pictures (PNG)'),
  txt('Text (TXT)');

  const ExportFormat(this.label);

  final String label;
  bool get isPdf => this == pdf || this == pdfSmall;
}

const _attempts = [(1.0, 75), (0.85, 60), (0.7, 50), (0.55, 40), (0.45, 30), (0.35, 25)];

/// Share or save a document as PDF (optionally smaller and password protected),
/// pictures, or text. Masked or unmasked copy when the document has mask boxes.
/// The library copy is never changed.
Future<void> exportDialog(BuildContext context, ScanDoc d) async {
  var format = ExportFormat.pdf;
  var masked = true;
  var watermark = true;
  final pw1 = TextEditingController(), pw2 = TextEditingController();
  final size = TextEditingController(text: '1');
  final ok = await showDialog<bool>(
    context: context,
    builder: (_) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        title: const Text('Share or export'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownButton<ExportFormat>(
              isExpanded: true,
              value: format,
              items: [for (final f in ExportFormat.values) DropdownMenuItem(value: f, child: Text(f.label))],
              onChanged: (v) => set(() => format = v!),
            ),
            if (format == ExportFormat.pdfSmall)
              TextField(
                  controller: size,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Largest size in MB')),
            if (d.hasMask && format != ExportFormat.txt)
              RadioGroup<bool>(
                groupValue: masked,
                onChanged: (v) => set(() => masked = v!),
                child: const Column(children: [
                  RadioListTile<bool>(
                      value: true, title: Text('Masked'), subtitle: Text('Hidden fields stay hidden')),
                  RadioListTile<bool>(value: false, title: Text('Unmasked'), subtitle: Text('Shows everything')),
                ]),
              ),
            if (d.hasWatermark && format != ExportFormat.txt)
              CheckboxListTile(
                  title: const Text('Include watermark'),
                  value: watermark,
                  onChanged: (v) => set(() => watermark = v!)),
            if (format.isPdf) ...[
              TextField(
                  controller: pw1,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Password (leave empty for none)')),
              TextField(
                  controller: pw2,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Repeat password')),
            ],
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              String? problem;
              if (format.isPdf && pw1.text != pw2.text) problem = 'Passwords do not match';
              if (format == ExportFormat.pdfSmall &&
                  ((double.tryParse(size.text) ?? 0) <= 0)) {
                problem = 'Enter a size in MB, for example 1';
              }
              if (problem != null) {
                ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(problem)));
                return;
              }
              Navigator.pop(ctx, true);
            },
            child: const Text('Share'),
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
  if (ok != true) return;

  final dir = await getTemporaryDirectory();
  final safe = d.name.replaceAll(RegExp(r'[^A-Za-z0-9 _.-]'), '_');
  final tag = [
      if (d.hasMask && format != ExportFormat.txt) masked ? 'masked' : 'unmasked',
      if (d.hasWatermark && !watermark && format != ExportFormat.txt) 'no watermark',
    ].join(', ');
  final files = <XFile>[];
  String? note;

  if (format == ExportFormat.txt) {
    if (d.text.trim().isEmpty) throw StateError('This document has no text. Save it with OCR on.');
    final f = File('${dir.path}/$safe.txt');
    await f.writeAsString(d.text);
    files.add(XFile(f.path));
  } else {
    final pages = [for (final p in Store.loadPages(d)) await Store.renderPage(p, masked: masked, watermark: watermark)];
    if (format.isPdf) {
      final ocr = Store.loadOcr(d); // read from the masked pages, so no hidden digits in it
      var bytes = await buildPdf(pages, ocr: ocr, password: password);
      if (format == ExportFormat.pdfSmall) {
        Uint8List? best;
        for (final (scale, quality) in _attempts) {
          final small = [for (final p in pages) await recompress(p, scale, quality)];
          final pdf = await buildPdf(small, ocr: ocr, password: password);
          if (best == null || pdf.length < best.length) best = pdf;
          if (pdf.length <= maxBytes) break;
        }
        bytes = best!;
        if (bytes.length > maxBytes) {
          note = 'Smallest possible is ${(bytes.length / 1048576).toStringAsFixed(2)} MB, above your limit';
        }
      }
      final tags = [if (tag.isNotEmpty) tag, if (password.isNotEmpty) 'protected'];
      final f = File('${dir.path}/$safe${tags.isEmpty ? '' : ' (${tags.join(', ')})'}.pdf');
      await f.writeAsBytes(bytes);
      files.add(XFile(f.path));
    } else {
      final ext = format == ExportFormat.png ? 'png' : 'jpg';
      for (var i = 0; i < pages.length; i++) {
        final f = File('${dir.path}/$safe$tag page ${i + 1}.$ext');
        await f.writeAsBytes(format == ExportFormat.png ? await jpgToPng(pages[i]) : pages[i]);
        files.add(XFile(f.path));
      }
    }
  }
  if (note != null && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(note)));
  }
  await SharePlus.instance.share(ShareParams(files: files));
}
