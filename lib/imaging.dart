import 'text_box.dart' show TextBoxSpec;
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import 'doc_detect.dart';
import 'ocr.dart' show readImageDimensions;
import 'vision/vision_engine.dart';

enum PageFilter { original, magic, grayscale, blackWhite, clean, smart, sharp }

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

/// Decodes the photo with the phone's own decoder (turns it upright from its tag, shrinks it so its
/// long side is at most [maxSide]) and returns raw RGBA pixels. No PNG or JPEG round trip, and a
/// 48 MP photo is never decoded whole in Dart.
Future<(Uint8List, int, int)> decodeNativeRgba(Uint8List bytes, int maxSide) async {
  final (w, h) = await readImageDimensions(bytes);
  int? targetW;
  int? targetH;
  if (w >= h && w > maxSide) {
    targetW = maxSide;
  } else if (h > w && h > maxSide) {
    targetH = maxSide;
  }
  final codec = await ui.instantiateImageCodec(
    bytes,
    targetWidth: targetW,
    targetHeight: targetH,
  );
  try {
    final frame = await codec.getNextFrame();
    final image = frame.image;
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (data == null) throw const FormatException('Could not read the photo');
      return (data.buffer.asUint8List(), image.width, image.height);
    } finally {
      image.dispose();
    }
  } finally {
    codec.dispose();
  }
}

Future<Uint8List> rotate90(Uint8List bytes) => compute(_rotate, bytes);

Uint8List _rotate(Uint8List bytes) => img.encodeJpg(
  img.copyRotate(img.decodeImage(bytes)!, angle: 90),
  quality: 100,
);

/// Fast native hardware-downsampled preview decoder using `dart:ui` codec
/// (automatically applies EXIF orientation and avoids full-res Dart decode).
Future<Uint8List> makeFastPreview(Uint8List bytes, [int maxSide = 1100]) async {
  try {
    final (w, h) = await readImageDimensions(bytes);
    int? targetW;
    int? targetH;
    if (w >= h && w > maxSide) {
      targetW = maxSide;
    } else if (h > w && h > maxSide) {
      targetH = maxSide;
    }
    final codec = await ui.instantiateImageCodec(
      bytes,
      targetWidth: targetW,
      targetHeight: targetH,
    );
    final frame = await codec.getNextFrame();
    final uiImg = frame.image;
    final data = await uiImg.toByteData(format: ui.ImageByteFormat.png);
    uiImg.dispose();
    codec.dispose();
    if (data != null) return data.buffer.asUint8List();
  } catch (_) {}
  return makePreview(bytes, maxSide);
}

/// Fast JPEG resize/compression off the UI thread for Recommended / Small PDF presets.
Future<Uint8List> compressForPdf(
  Uint8List bytes, {
  int maxSide = 1800,
  int quality = 84,
}) => compute(_compressPdfImg, (bytes, maxSide, quality));

Uint8List _compressPdfImg((Uint8List, int, int) a) {
  final im = img.decodeImage(a.$1);
  if (im == null) return a.$1;
  final m = im.width > im.height ? im.width : im.height;
  final resized = m <= a.$2
      ? im
      : img.copyResize(
          im,
          width: (im.width * (a.$2 / m)).round(),
          height: (im.height * (a.$2 / m)).round(),
          interpolation: img.Interpolation.average,
        );
  return img.encodeJpg(resized, quality: a.$3);
}

/// Small copy for fast on-screen editing (long side at most [side] pixels, never enlarged).
Future<Uint8List> makePreview(Uint8List bytes, [int side = 1100]) =>
    compute(_preview, (bytes, side));

Uint8List _preview((Uint8List, int) a) {
  final im = img.decodeImage(a.$1)!;
  final m = im.width > im.height ? im.width : im.height;
  if (m <= a.$2) return a.$1;
  final k = a.$2 / m;
  return img.encodeJpg(
    img.copyResize(
      im,
      width: (im.width * k).round(),
      height: (im.height * k).round(),
      interpolation: img.Interpolation.average,
    ),
    quality: 92,
  );
}

/// Turns the photo [turns] times 90 degrees clockwise, in one decode and one encode.
Future<Uint8List> rotateTurns(Uint8List bytes, int turns) =>
    turns % 4 == 0 ? Future.value(bytes) : compute(_turns, (bytes, turns % 4));

Uint8List _turns((Uint8List, int) a) => img.encodeJpg(
  img.copyRotate(img.decodeImage(a.$1)!, angle: 90.0 * a.$2),
  quality: 92,
);

Future<Uint8List> applyFilter(Uint8List bytes, PageFilter f) =>
    f == PageFilter.original
    ? Future.value(bytes)
    : compute(_filter, (bytes, f));

/// Applies [f] plus optional [brightness] (-0.5..0.5) and [contrast] (0.5..1.8) off the UI thread.
Future<Uint8List> applyFilterAndAdjust(
  Uint8List bytes,
  PageFilter f, {
  double brightness = 0.0,
  double contrast = 1.0,
}) {
  final noFilter = f == PageFilter.original;
  final noAdjust = brightness.abs() < 0.005 && (contrast - 1.0).abs() < 0.005;
  if (noFilter && noAdjust) return Future.value(bytes);
  return compute(_filterAndAdjust, (bytes, f, brightness, contrast));
}

Uint8List _filterAndAdjust((Uint8List, PageFilter, double, double) a) {
  final filtered = a.$2 == PageFilter.original ? a.$1 : _filter((a.$1, a.$2));
  final b = a.$3;
  final c = a.$4;
  if (b.abs() < 0.005 && (c - 1.0).abs() < 0.005) return filtered;
  final im = img.decodeImage(filtered)!;
  final px = im.getBytes(order: img.ChannelOrder.rgb);
  final shift = b * 255.0;
  final lut = Uint8List(256);
  for (var v = 0; v < 256; v++) {
    lut[v] = (((v - 128) * c + 128) + shift).round().clamp(0, 255);
  }
  for (var k = 0; k < px.length; k++) {
    px[k] = lut[px[k]];
  }
  return img.encodeJpg(
    img.Image.fromBytes(
      width: im.width,
      height: im.height,
      bytes: px.buffer,
      numChannels: 3,
    ),
    quality: 96,
  );
}

Uint8List _filter((Uint8List, PageFilter) a) {
  final im = img.decodeImage(a.$1)!;
  final w = im.width, h = im.height;
  final px = im.getBytes(order: img.ChannelOrder.rgb); // r, g, b, r, g, b ...
  switch (a.$2) {
    case PageFilter.original:
      break;
    case PageFilter.magic:
      // More contrast and a little brighter and more colourful. One tight loop, no per-pixel objects.
      final lut = Uint8List(256);
      for (var v = 0; v < 256; v++) {
        lut[v] = (((v - 128) * 1.35 + 128) * 1.08).round().clamp(0, 255);
      }
      for (var k = 0; k < px.length; k += 3) {
        final r = lut[px[k]], g = lut[px[k + 1]], b = lut[px[k + 2]];
        final gray = 0.299 * r + 0.587 * g + 0.114 * b;
        px[k] = (gray + (r - gray) * 1.15).round().clamp(0, 255);
        px[k + 1] = (gray + (g - gray) * 1.15).round().clamp(0, 255);
        px[k + 2] = (gray + (b - gray) * 1.15).round().clamp(0, 255);
      }
    case PageFilter.grayscale:
      for (var k = 0; k < px.length; k += 3) {
        final gray = (0.299 * px[k] + 0.587 * px[k + 1] + 0.114 * px[k + 2])
            .round();
        px[k] = px[k + 1] = px[k + 2] = gray;
      }
    case PageFilter.clean:
      _flattenPaper(px, w, h);
      _sharpen(px, w, h);
    case PageFilter.blackWhite:
      _adaptiveBlackWhite(px, w, h);
    case PageFilter.sharp:
      // Colours stay as they are. Edges get the full sharpening, so slightly soft text and photos are crisper.
      _sharpen(px, w, h, full: true);
    case PageFilter.smart:
      final res = VisionEngine.enhanceSmart(
        img.Image.fromBytes(width: w, height: h, bytes: px.buffer, numChannels: 3),
      );
      px.setAll(0, res.value.getBytes(order: img.ChannelOrder.rgb));
  }
  return img.encodeJpg(
    img.Image.fromBytes(width: w, height: h, bytes: px.buffer, numChannels: 3),
    quality: 100,
  );
}

/// Adaptive local-mean thresholding using an integral image so faint printed
/// text and low-contrast ink remain crisp while paper background turns white.
void _adaptiveBlackWhite(Uint8List px, int w, int h) {
  final gray = Uint8List(w * h);
  for (var i = 0, p = 0; i < gray.length; i++, p += 3) {
    gray[i] = (0.299 * px[p] + 0.587 * px[p + 1] + 0.114 * px[p + 2]).round();
  }
  final stride = w + 1;
  final integral = Int64List((w + 1) * (h + 1));
  for (var y = 0; y < h; y++) {
    var rowSum = 0;
    final rowIn = y * w;
    final rowOut = (y + 1) * stride;
    final prevOut = y * stride;
    for (var x = 0; x < w; x++) {
      rowSum += gray[rowIn + x];
      integral[rowOut + x + 1] = integral[prevOut + x + 1] + rowSum;
    }
  }
  final r = math.max(10, math.min(w, h) ~/ 30);
  for (var y = 0; y < h; y++) {
    final y0 = math.max(0, y - r);
    final y1 = math.min(h - 1, y + r);
    for (var x = 0; x < w; x++) {
      final x0 = math.max(0, x - r);
      final x1 = math.min(w - 1, x + r);
      final area = (x1 - x0 + 1) * (y1 - y0 + 1);
      final sum =
          integral[(y1 + 1) * stride + (x1 + 1)] -
          integral[y0 * stride + (x1 + 1)] -
          integral[(y1 + 1) * stride + x0] +
          integral[y0 * stride + x0];
      final localMean = sum / area;
      final g = gray[y * w + x];
      final v = (g < localMean * 0.90 || g < 95) ? 0 : 255;
      final p = (y * w + x) * 3;
      px[p] = px[p + 1] = px[p + 2] = v;
    }
  }
}

/// Makes the paper white and even: finds the paper colour in every area (shadows, yellow tint),
/// divides it out, then deepens the ink a little. Looks like a document made on a computer.
void _flattenPaper(Uint8List px, int w, int h) {
  const k = 8;
  final sw = (w + k - 1) ~/ k, sh = (h + k - 1) ~/ k;
  // Brightest part of each block, per colour: text is dark, so this is the paper.
  final bg = List.generate(3, (_) => Float32List(sw * sh));
  for (var by = 0; by < sh; by++) {
    for (var bx = 0; bx < sw; bx++) {
      final x0 = bx * k,
          y0 = by * k,
          x1 = x0 + k < w ? x0 + k : w,
          y1 = y0 + k < h ? y0 + k : h;
      for (var c = 0; c < 3; c++) {
        var best = 0;
        // Looks at every 2nd pixel: enough to find the paper, and faster.
        for (var y = y0; y < y1; y += 2) {
          for (var x = x0; x < x1; x += 2) {
            final v = px[(y * w + x) * 3 + c];
            if (v > best) best = v;
          }
        }
        bg[c][by * sw + bx] = best.toDouble();
      }
    }
  }
  // Smooth the paper map so there are no block edges.
  for (var c = 0; c < 3; c++) {
    var src = bg[c];
    for (var pass = 0; pass < 2; pass++) {
      final dst = Float32List(sw * sh);
      for (var y = 0; y < sh; y++) {
        for (var x = 0; x < sw; x++) {
          var sum = 0.0, n = 0;
          for (var dy = -1; dy <= 1; dy++) {
            for (var dx = -1; dx <= 1; dx++) {
              final yy = y + dy, xx = x + dx;
              if (yy < 0 || xx < 0 || yy >= sh || xx >= sw) continue;
              sum += src[yy * sw + xx];
              n++;
            }
          }
          dst[y * sw + x] = sum / n;
        }
      }
      src = dst;
    }
    bg[c] = src;
  }
  final lut = Uint8List(256);
  for (var v = 0; v < 256; v++) {
    lut[v] = ((v - 14) * 255 / 226).round().clamp(0, 255);
  }
  for (var y = 0; y < h; y++) {
    final fy = (y + 0.5) / k - 0.5;
    final y0 = fy.floor().clamp(0, sh - 1),
        y1 = (y0 + 1).clamp(0, sh - 1),
        ty = (fy - y0).clamp(0.0, 1.0);
    for (var x = 0; x < w; x++) {
      final fx = (x + 0.5) / k - 0.5;
      final x0 = fx.floor().clamp(0, sw - 1),
          x1 = (x0 + 1).clamp(0, sw - 1),
          tx = (fx - x0).clamp(0.0, 1.0);
      final i = (y * w + x) * 3;
      for (var c = 0; c < 3; c++) {
        final b = bg[c];
        final top = b[y0 * sw + x0] * (1 - tx) + b[y0 * sw + x1] * tx;
        final bot = b[y1 * sw + x0] * (1 - tx) + b[y1 * sw + x1] * tx;
        final paper = top * (1 - ty) + bot * ty;
        final v = paper < 40
            ? px[i + c]
            : (px[i + c] * 255 / paper).round().clamp(0, 255);
        px[i + c] = lut[v];
      }
    }
  }
}

/// Gentle sharpening (half strength) so small print stays crisp, like text made on a computer.
void _sharpen(Uint8List px, int w, int h, {bool full = false}) {
  final src = Uint8List.fromList(px);
  final row = w * 3;
  for (var y = 1; y < h - 1; y++) {
    for (var x = 1; x < w - 1; x++) {
      final i = y * row + x * 3;
      for (var c = 0; c < 3; c++) {
        final j = i + c;
        final v =
            5 * src[j] - src[j - 3] - src[j + 3] - src[j - row] - src[j + row];
        final o = full ? v : src[j] + ((v - src[j]) >> 1);
        px[j] = o < 0 ? 0 : (o > 255 ? 255 : o);
      }
    }
  }
}

/// Plain colour picture, stretched to any box. Used to cover old text.
Uint8List solidPng(int r, int g, int b) {
  final im = img.Image(width: 4, height: 4, numChannels: 4);
  img.fill(im, color: img.ColorRgba8(r, g, b, 255));
  return img.encodePng(im);
}

/// Paper colour (around the box) and ink colour (darkest part inside the box) of a text line, in pixels.
Future<(List<int>, List<int>)> sampleLineColours(
  Uint8List jpg,
  double l,
  double t,
  double r,
  double b,
) => compute(_sampleColours, (jpg, l, t, r, b));

(List<int>, List<int>) _sampleColours(
  (Uint8List, double, double, double, double) a,
) {
  final im = img.decodeImage(a.$1)!;
  int cl(double v, int max) => v.round().clamp(0, max);
  final l = cl(a.$2, im.width - 1),
      t = cl(a.$3, im.height - 1),
      r = cl(a.$4, im.width - 1),
      b = cl(a.$5, im.height - 1);
  final paper = <List<int>>[], ink = <(double, List<int>)>[];
  for (var y = t; y <= b; y++) {
    for (var x = l; x <= r; x++) {
      final p = im.getPixel(x, y);
      final rgb = [p.r.toInt(), p.g.toInt(), p.b.toInt()];
      final lum = 0.299 * rgb[0] + 0.587 * rgb[1] + 0.114 * rgb[2];
      ink.add((lum, rgb));
    }
  }
  // Paper: a thin ring just outside the box.
  for (var x = l; x <= r; x += 2) {
    for (final y in [t - 3, b + 3]) {
      if (y < 0 || y >= im.height) continue;
      final p = im.getPixel(x, y);
      paper.add([p.r.toInt(), p.g.toInt(), p.b.toInt()]);
    }
  }
  List<int> avg(List<List<int>> v, List<int> fallback) {
    if (v.isEmpty) return fallback;
    return [
      for (var c = 0; c < 3; c++)
        v.map((e) => e[c]).reduce((x, y) => x + y) ~/ v.length,
    ];
  }

  ink.sort((x, y) => x.$1.compareTo(y.$1));
  final darkest = ink
      .take((ink.length * 0.08).ceil().clamp(1, ink.length))
      .map((e) => e.$2)
      .toList();
  final lightest = ink.reversed
      .take((ink.length * 0.3).ceil().clamp(1, ink.length))
      .map((e) => e.$2)
      .toList();
  return (
    avg(paper.isEmpty ? lightest : paper, [255, 255, 255]),
    avg(darkest, [0, 0, 0]),
  );
}

/// A [mask] overlay is a black box that hides a field. It is left out of the
/// "unmasked" copy of a document.
class PageOverlay {
  PageOverlay(
    this.png,
    this.fx,
    this.fy,
    this.fw,
    this.aspect, {
    this.mask = false,
    this.watermark = false,
    this.text,
    this.renderW,
  });

  final Uint8List png;
  double fx, fy, fw;
  double aspect; // height / width the picture is drawn at
  final bool mask;

  /// Added by the Watermark tool. Can be removed again, and left out when sharing.
  final bool watermark;

  /// How a text box was styled, so it can be edited again. Null for other overlays.
  final TextBoxSpec? text;

  /// Pixel width the text box picture was drawn at, to keep its size on the page when the style changes.
  final int? renderW;
}

Uint8List maskPng() {
  final im = img.Image(width: 8, height: 8, numChannels: 4);
  img.fill(im, color: img.ColorRgba8(0, 0, 0, 255));
  return img.encodePng(im);
}

Future<Uint8List> bakeOverlays(Uint8List page, List<PageOverlay> overlays) {
  if (overlays.isEmpty) return Future.value(page);
  final data = overlays
      .map((o) => (o.png, o.fx, o.fy, o.fw, o.aspect))
      .toList();
  return compute(_bake, (page, data));
}

Uint8List _bake(
  (Uint8List, List<(Uint8List, double, double, double, double)>) a,
) {
  final im = img.decodeImage(a.$1)!;
  for (final (png, fx, fy, fw, aspect) in a.$2) {
    final w = (fw * im.width).round();
    final o = img.copyResize(
      img.decodePng(png)!,
      width: w,
      height: (w * aspect).round().clamp(1, 100000),
      interpolation: img.Interpolation.nearest,
    );
    img.compositeImage(
      im,
      o,
      dstX: (fx * im.width).round(),
      dstY: (fy * im.height).round(),
    );
  }
  return img.encodeJpg(im, quality: 100);
}

/// Turns an overlay with its page by 90 degrees clockwise. [pageAspect] is the
/// page height / width before the turn.
Future<PageOverlay> rotateOverlay(PageOverlay o, double pageAspect) async {
  final png = await compute(_rotatePng, o.png);
  final heightFrac =
      o.fw * o.aspect / pageAspect; // overlay height / page height
  return PageOverlay(
    png,
    1 - o.fy - heightFrac,
    o.fx,
    heightFrac,
    1 / o.aspect,
    mask: o.mask,
    watermark: o.watermark,
  );
}

Uint8List _rotatePng(Uint8List png) =>
    img.encodePng(img.copyRotate(img.decodePng(png)!, angle: 90));

/// Puts the front (and back) of an ID card on one white A4-shaped page. The phone's own decoder shrinks each
/// photo (long side at most 1800 px, turned upright) and draws the page, so it takes about a second.
Future<Uint8List> composeIdCard(Uint8List front, Uint8List? back) async {
  final cards = <ui.Image>[];
  try {
    for (final b in [front, ?back]) {
      final (rgba, w, h) = await decodeNativeRgba(b, 1800);
      final done = Completer<ui.Image>();
      ui.decodeImageFromPixels(rgba, w, h, ui.PixelFormat.rgba8888, done.complete);
      cards.add(await done.future);
    }
    final cardW = cards.map((c) => c.width).reduce(math.max);
    final w = (cardW / 0.8).round(), gap = (cardW * 0.1).round();
    final heights = [for (final c in cards) (c.height * cardW / c.width).round()];
    final total = heights.fold<int>(0, (s, h) => s + h) + gap * (cards.length - 1);
    final h = math.max((w * 1.414).round(), total + gap * 2);
    final rec = ui.PictureRecorder();
    final canvas = ui.Canvas(rec);
    canvas.drawRect(ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()), ui.Paint()..color = const ui.Color(0xFFFFFFFF));
    var y = (h - total) / 2;
    for (var i = 0; i < cards.length; i++) {
      final c = cards[i];
      canvas.drawImageRect(
        c,
        ui.Rect.fromLTWH(0, 0, c.width.toDouble(), c.height.toDouble()),
        ui.Rect.fromLTWH((w - cardW) / 2, y, cardW.toDouble(), heights[i].toDouble()),
        ui.Paint()..filterQuality = ui.FilterQuality.high,
      );
      y += heights[i] + gap;
    }
    final page = await rec.endRecording().toImage(w, h);
    try {
      final data = await page.toByteData(format: ui.ImageByteFormat.png);
      return data!.buffer.asUint8List();
    } finally {
      page.dispose();
    }
  } finally {
    for (final c in cards) {
      c.dispose();
    }
  }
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

/// Looks for the document in a photo. Null when there is no clear one.
Future<Quad?> detectQuad(Uint8List jpg) => compute(_detect, jpg);

Quad? _detect(Uint8List jpg) => detectDocument(img.decodeImage(jpg)!);

/// Cuts the photo to the four corners and straightens it. Saved at JPEG quality 100.
Future<Uint8List> cropToQuad(Uint8List jpg, Quad q) {
  if (q.isFull) return Future.value(jpg);
  return compute(_crop, (jpg, q));
}

Uint8List _crop((Uint8List, Quad) a) =>
    img.encodeJpg(warpQuad(img.decodeImage(a.$1)!, a.$2), quality: 92);
