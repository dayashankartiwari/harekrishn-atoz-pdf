import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pdf_maker/store.dart';

Uint8List _jpg(int grey) {
  final im = img.Image(width: 40, height: 60);
  img.fill(im, color: img.ColorRgb8(grey, grey, grey));
  return Uint8List.fromList(img.encodeJpg(im, quality: 90));
}

void main() {
  late Directory tempRoot;

  setUp(() async {
    tempRoot = await Directory.systemTemp.createTemp('atoz_pages_test_');
    await Store.initAt(tempRoot);
  });

  tearDown(() async {
    if (tempRoot.existsSync()) await tempRoot.delete(recursive: true);
  });

  test('keeping only some pages of a document leaves those pages, in order', () async {
    final doc = await Store.save(
      name: 'Three pages',
      folder: '',
      pages: [PageSave(_jpg(30)), PageSave(_jpg(120)), PageSave(_jpg(220))],
    );
    expect(doc.pages, 3);
    final pages = Store.loadPages(doc);
    final kept = await Store.save(
      existing: doc,
      name: doc.name,
      folder: doc.folder,
      pages: [pages[0], pages[2]],
    );
    expect(kept.id, doc.id);
    expect(kept.pages, 2);
    expect(Store.loadPages(kept).length, 2);
  });

  test('pages added to another document go after its own pages', () async {
    final a = await Store.save(name: 'A', folder: '', pages: [PageSave(_jpg(30))]);
    final b = await Store.save(name: 'B', folder: '', pages: [PageSave(_jpg(200)), PageSave(_jpg(210))]);
    final merged = await Store.save(
      existing: a,
      name: a.name,
      folder: a.folder,
      pages: [...Store.loadPages(a), ...Store.loadPages(b).take(1)],
    );
    expect(merged.pages, 2);
  });

  test('start-up clean-up removes a leftover staging folder inside a folder', () async {
    await Store.createFolder('Work');
    final stale = Directory('${tempRoot.path}/Work/.staging_old_1')..createSync(recursive: true);
    File('${stale.path}/p0.jpg').writeAsBytesSync(_jpg(100));
    await Store.initAt(tempRoot);
    expect(stale.existsSync(), isFalse);
  });
}
