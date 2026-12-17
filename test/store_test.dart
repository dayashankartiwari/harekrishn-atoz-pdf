import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pdf_maker/pdf_builder.dart';
import 'package:pdf_maker/store.dart';

Uint8List _sampleJpg() {
  final im = img.Image(width: 40, height: 60);
  img.fill(im, color: img.ColorRgb8(240, 240, 240));
  return Uint8List.fromList(img.encodeJpg(im, quality: 90));
}

void main() {
  late Directory tempRoot;

  setUp(() async {
    tempRoot = await Directory.systemTemp.createTemp('atoz_store_test_');
    await Store.initAt(tempRoot);
  });

  tearDown(() async {
    if (tempRoot.existsSync()) {
      await tempRoot.delete(recursive: true);
    }
  });

  test('saves, loads, renames, favourites, tags and deletes documents', () async {
    final jpg = _sampleJpg();
    final saved = await Store.save(
      name: 'Receipt 01',
      folder: '',
      pages: [PageSave(jpg)],
      ocr: [OcrPage(40, 60, [('Total 500', const Rect.fromLTWH(2, 4, 20, 10))])],
      text: 'Total 500',
    );

    expect(saved.name, 'Receipt 01');
    expect(saved.pages, 1);
    expect(saved.pdf.existsSync(), isTrue);
    expect(saved.pdfSizeBytes, greaterThan(0));
    expect(saved.favourite, isFalse);
    expect(saved.tags, isEmpty);

    await Store.setFavourite(saved, true);
    await Store.setTags(saved, ['Finance', 'Tax']);
    await Store.rename(saved, 'Tax Receipt');

    final listed = Store.list('');
    expect(listed.length, 1);
    expect(listed.first.name, 'Tax Receipt');
    expect(listed.first.favourite, isTrue);
    expect(listed.first.tags, ['Finance', 'Tax']);

    final loadedPages = Store.loadPages(listed.first);
    expect(loadedPages.length, 1);
    final loadedOcr = Store.loadOcr(listed.first);
    expect(loadedOcr?.first.text, 'Total 500');

    await Store.delete(listed.first);
    expect(Store.list(''), isEmpty);
  });

  test('reads legacy meta.json without favourite or tags', () async {
    final docDir = Directory('${tempRoot.path}/legacy_1')..createSync();
    await File('${docDir.path}/p0.jpg').writeAsBytes(_sampleJpg());
    await File('${docDir.path}/doc.pdf').writeAsBytes([0x25, 0x50, 0x44, 0x46]);
    await File('${docDir.path}/meta.json').writeAsString(jsonEncode({
      'name': 'Legacy Scan',
      'created': '2025-01-01T10:00:00.000',
      'pages': 1,
      'text': 'Hello legacy',
      'pageMeta': [
        {'base': false, 'filter': 'original', 'overlays': []}
      ],
      'locked': false,
    }));

    final docs = Store.list('');
    expect(docs.length, 1);
    expect(docs.first.name, 'Legacy Scan');
    expect(docs.first.favourite, isFalse);
    expect(docs.first.tags, isEmpty);
  });

  test('ignores staging directories and excludes Safe from Store.all()', () async {
    final jpg = _sampleJpg();
    await Store.save(name: 'Public Doc', folder: '', pages: [PageSave(jpg)]);
    await Store.save(name: 'Secret Doc', folder: Store.safeFolder, pages: [PageSave(jpg)]);
    Directory('${tempRoot.path}/.staging_orphaned').createSync();

    expect(Store.folders(), ['Safe']);
    final all = Store.all();
    expect(all.map((d) => d.name), ['Public Doc']);
    final safeDocs = Store.list(Store.safeFolder);
    expect(safeDocs.map((d) => d.name), ['Secret Doc']);
  });
}
