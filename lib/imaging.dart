
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

enum PageFilter { original, magic, grayscale, blackWhite }

/// Keeps the picture exactly as it is. Only a photo that carries a "turn me"
/// tag is turned and saved again, at the highest JPEG quality. Never resized.
Future<Uint8List> normalizeImage(Uint8List bytes) => compute(_normalize, bytes);

Uint8List _normalize(Uint8List bytes) {
  final im = img.decodeImage(bytes);
  if (im == null) throw const FormatException('Not an image');
  final turn = im.exif.imageIfd.orientation;
  if (turn == null || turn == 1) return bytes;
  return img.encodeJpg(img.bakeOrientation(im), quality: 100);
}

Future<Uint8List> rotate90(Uint8List bytes) => compute(_rotate, bytes);

Uint8List _rotate(Uint8List bytes) =>
    img.encodeJpg(img.copyRotate(img.decodeImage(bytes)!, angle: 90),
        quality: 100);

Future<Uint8List> applyFilter(Uint8List bytes, PageFilter f) =>
    f == PageFilter.original ? Future.value(bytes) : compute(_filter, (bytes, f));

Uint8List _filter((Uint8List, PageFilter) a) {
  var im = img.decodeImage(a.$1)!;
  switch (a.$2) {
    case PageFilter.original:
      break;
    case PageFilter.magic:
      im = img.adjustColor(im, contrast: 1.35, brightness: 1.08, saturation: 1.15);
    case PageFilter.grayscale:
      im = img.grayscale(im);
    case PageFilter.blackWhite:
      im = img.luminanceThreshold(img.grayscale(img.adjustColor(im, contrast: 1.3)),
          threshold: 0.55);
  }
  return img.encodeJpg(im, quality: 100);
}

/// A picture (signature, text, highlight) placed on a page.
/// [fx], [fy] are the top-left corner and [fw] the width, all as fractions of the page.
/// A [mask] overlay is a black box that hides a field. It is left out of the
/// "unmasked" copy of a document.
class PageOverlay {
  PageOverlay(this.png, this.fx, this.fy, this.fw, this.aspect,
      {this.mask = false, this.watermark = false});

  final Uint8List png;
  double fx, fy, fw;
  double aspect; // height / width the picture is drawn at
  final bool mask;

  /// Added by the Watermark tool. Can be removed again, and left out when sharing.
  final bool watermark;
}

Uint8List maskPng() {
  final im = img.Image(width: 8, height: 8, numChannels: 4);
  img.fill(im, color: img.ColorRgba8(0, 0, 0, 255));
  return img.encodePng(im);
}

Future<Uint8List> bakeOverlays(Uint8List page, List<PageOverlay> overlays) {
  if (overlays.isEmpty) return Future.value(page);
  final data = overlays.map((o) => (o.png, o.fx, o.fy, o.fw, o.aspect)).toList();
  return compute(_bake, (page, data));
}

Uint8List _bake((Uint8List, List<(Uint8List, double, double, double, double)>) a) {
  final im = img.decodeImage(a.$1)!;
  for (final (png, fx, fy, fw, aspect) in a.$2) {
    final w = (fw * im.width).round();
    final o = img.copyResize(img.decodePng(png)!,
        width: w, height: (w * aspect).round().clamp(1, 100000), interpolation: img.Interpolation.nearest);
    img.compositeImage(im, o,
        dstX: (fx * im.width).round(), dstY: (fy * im.height).round());
  }
  return img.encodeJpg(im, quality: 100);
}

/// Turns an overlay with its page by 90 degrees clockwise. [pageAspect] is the
/// page height / width before the turn.
Future<PageOverlay> rotateOverlay(PageOverlay o, double pageAspect) async {
  final png = await compute(_rotatePng, o.png);
  final heightFrac = o.fw * o.aspect / pageAspect; // overlay height / page height
  return PageOverlay(png, 1 - o.fy - heightFrac, o.fx, heightFrac, 1 / o.aspect,
      mask: o.mask, watermark: o.watermark);
}

Uint8List _rotatePng(Uint8List png) =>
    img.encodePng(img.copyRotate(img.decodePng(png)!, angle: 90));

/// Puts the front (and back) of an ID card on one white A4-shaped page, without shrinking the scans.
Future<Uint8List> composeIdCard(Uint8List front, Uint8List? back) =>
    compute(_compose, (front, back));

Uint8List _compose((Uint8List, Uint8List?) a) {
  // Cards keep the full size of the widest scan. The page is built around them.
  final cards0 = [a.$1, if (a.$2 != null) a.$2!].map((b) => img.decodeImage(b)!).toList();
  final cardW = cards0.map((c) => c.width).reduce((x, y) => x > y ? x : y);
  final cards = cards0.map((c) => c.width == cardW ? c : img.copyResize(c, width: cardW)).toList();
  final w = (cardW / 0.8).round(), gap = (cardW * 0.1).round();
  final total = cards.fold<int>(0, (s, c) => s + c.height) + gap * (cards.length - 1);
  final h = ((w * 1.414).round()).clamp(total + gap * 2, 100000);
  final page = img.Image(width: w, height: h);
  img.fill(page, color: img.ColorRgb8(255, 255, 255));
  var y = ((h - total) / 2).round();
  for (final c in cards) {
    img.compositeImage(page, c, dstX: (w - cardW) ~/ 2, dstY: y);
    y += c.height + gap;
  }
  return img.encodeJpg(page, quality: 100);
}

/// Smaller copy of a JPG: scaled down and saved at lower quality.
Future<Uint8List> recompress(Uint8List jpg, double scale, int quality) =>
    compute(_recompress, (jpg, scale, quality));

Uint8List _recompress((Uint8List, double, int) a) {
  var im = img.decodeImage(a.$1)!;
  if (a.$2 < 1) im = img.copyResize(im, width: (im.width * a.$2).round());
  return img.encodeJpg(im, quality: a.$3);
}

Future<Uint8List> jpgToPng(Uint8List jpg) => compute(_toPng, jpg);

Uint8List _toPng(Uint8List jpg) => img.encodePng(img.decodeImage(jpg)!);
