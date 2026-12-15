import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:pdfrx/pdfrx.dart';

import 'imaging.dart';

/// Renders every page of a PDF into a JPG. Asks for the password when the PDF needs one.
Future<List<Uint8List>> pdfToPages(BuildContext context, String path) async {
  await pdfrxFlutterInitialize(); // only needed here, so it is not run at app start
  final doc = await PdfDocument.openFile(path, passwordProvider: () async {
    final c = TextEditingController();
    final pw = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('This PDF needs a password'),
        content: TextField(controller: c, obscureText: true, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, c.text), child: const Text('Open')),
        ],
      ),
    );
    c.dispose();
    return pw;
  });
  try {
    final out = <Uint8List>[];
    for (final page in doc.pages) {
      final scale = 300 / 72; // 300 dots per inch, print quality
      final w = (page.width * scale).round(), h = (page.height * scale).round();
      final r = await page.render(fullWidth: w.toDouble(), fullHeight: h.toDouble(), backgroundColor: 0xFFFFFFFF);
      if (r == null) throw StateError('Could not draw a PDF page');
      final im = img.Image.fromBytes(
          width: r.width,
          height: r.height,
          bytes: r.pixels.buffer,
          order: img.ChannelOrder.bgra,
          numChannels: 4);
      out.add(img.encodeJpg(im, quality: 95));
      r.dispose();
    }
    return out;
  } finally {
    await doc.dispose();
  }
}

/// Lets the user pick JPG, PNG and PDF files (device storage, Google Drive, iCloud Drive)
/// and returns every page as a normalised JPG. Pictures go through [cropImages] when given
/// (PDF pages are left as they are).
Future<List<Uint8List>> pickFilesAsPages(BuildContext context,
    {Future<List<Uint8List>> Function(List<Uint8List>)? cropImages}) async {
  final files = await FilePicker.pickFiles(
      type: FileType.custom, allowedExtensions: ['jpg', 'jpeg', 'png', 'pdf']);
  final items = <List<Uint8List>?>[]; // null marks a picture, a list holds PDF pages
  final pictures = <Uint8List>[];
  for (final f in files) {
    final p = f.path;
    if (p == null) throw StateError('Could not read ${f.name}');
    if (p.toLowerCase().endsWith('.pdf')) {
      if (!context.mounted) throw StateError('Screen closed while importing');
      items.add(await pdfToPages(context, p));
    } else {
      items.add(null);
      pictures.add(await normalizeImage(await File(p).readAsBytes()));
    }
  }
  final ready = cropImages == null || pictures.isEmpty ? pictures : await cropImages(pictures);
  var next = 0;
  return [for (final it in items) ...(it ?? [ready[next++]])];
}
