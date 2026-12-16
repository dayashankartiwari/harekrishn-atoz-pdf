import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pdf_maker/imaging.dart';
import 'package:pdf_maker/ocr.dart';
import 'package:pdf_maker/onboarding.dart';
import 'package:pdf_maker/store.dart';

Uint8List _colourJpg(int w, int h) {
  final im = img.Image(width: w, height: h);
  img.fillRect(im, x1: 0, y1: 0, x2: w ~/ 2, y2: h, color: img.ColorRgb8(220, 40, 40));
  img.fillRect(im, x1: w ~/ 2, y1: 0, x2: w, y2: h, color: img.ColorRgb8(30, 120, 230));
  return Uint8List.fromList(img.encodeJpg(im, quality: 92));
}

Uint8List _samplePng(int w, int h) {
  final im = img.Image(width: w, height: h);
  img.fill(im, color: img.ColorRgb8(100, 180, 90));
  return Uint8List.fromList(img.encodePng(im));
}

int _median(List<int> values) {
  final sorted = List<int>.of(values)..sort();
  return sorted[sorted.length ~/ 2];
}

void main() {
  late Directory tempRoot;

  setUp(() async {
    tempRoot = await Directory.systemTemp.createTemp('atoz_rev03_1_');
    await Store.initAt(tempRoot);
  });

  tearDown(() async {
    freshLook.value = true;
    if (tempRoot.existsSync()) {
      await tempRoot.delete(recursive: true);
    }
  });

  test('readImageDimensions reads JPEG and PNG headers accurately without full decode', () async {
    final jpg = _colourJpg(640, 480);
    final png = _samplePng(320, 240);

    expect(await readImageDimensions(jpg), (640, 480));
    expect(await readImageDimensions(png), (320, 240));
  });

  test('PageFilter.original preserves source colour bytes identically', () async {
    final jpg = _colourJpg(200, 150);
    final out = await applyFilterAndAdjust(jpg, PageFilter.original, brightness: 0.0, contrast: 1.0);
    expect(identical(out, jpg), isTrue);

    // Even if legacy freshLook is true, Store.save with PageSave(jpg) keeps original colour.
    freshLook.value = true;
    final doc = await Store.save(
      name: 'Colour Photo',
      folder: '',
      pages: [PageSave(jpg)],
    );
    final loaded = Store.loadPages(doc);
    expect(loaded.length, 1);
    expect(loaded.first.filter, PageFilter.original);
    expect(loaded.first.finalJpg, jpg);
  });

  test('12MP JPEG benchmark (readImageDimensions, normalizeImage, makePreview, Store.save)', () async {
    final jpg12Mp = _colourJpg(4000, 3000);
    final dimTimes = <int>[];
    final normTimes = <int>[];
    final prevTimes = <int>[];
    final saveTimes = <int>[];

    for (var r = 0; r < 3; r++) {
      final sw = Stopwatch()..start();
      await readImageDimensions(jpg12Mp);
      dimTimes.add(sw.elapsedMilliseconds);

      sw
        ..reset()
        ..start();
      await normalizeImage(jpg12Mp);
      normTimes.add(sw.elapsedMilliseconds);

      sw
        ..reset()
        ..start();
      await makePreview(jpg12Mp);
      prevTimes.add(sw.elapsedMilliseconds);

      sw
        ..reset()
        ..start();
      await Store.save(
        name: 'Bench $r',
        folder: '',
        pages: [PageSave(jpg12Mp)],
      );
      saveTimes.add(sw.elapsedMilliseconds);
    }

    // ignore: avoid_print
    print('12MP median timings (ms): dims=${_median(dimTimes)}, '
        'normalize=${_median(normTimes)}, preview=${_median(prevTimes)}, '
        'save=${_median(saveTimes)}');

    expect(_median(dimTimes), lessThan(50));
    expect(_median(saveTimes), lessThan(2000));
  });
}
