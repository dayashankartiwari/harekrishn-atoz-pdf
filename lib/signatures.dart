import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';

import 'smart_scan.dart' show flattenShading;

/// Signatures kept on the phone so they can be put on any page again.
class SignatureLibrary {
  SignatureLibrary._();

  static const _keep = 12;

  static Future<Directory> _dir() async {
    final root = await getApplicationDocumentsDirectory();
    final d = Directory('${root.path}/signatures');
    if (!d.existsSync()) await d.create(recursive: true);
    return d;
  }

  /// Saved signatures, newest first.
  static Future<List<File>> list() async {
    final files = (await _dir())
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.png'))
        .toList()
      ..sort((a, b) => b.path.compareTo(a.path));
    return files;
  }

  static Future<void> save(Uint8List png) async {
    final d = await _dir();
    await File('${d.path}/${DateTime.now().microsecondsSinceEpoch}.png').writeAsBytes(png, flush: true);
    final all = await list();
    for (final old in all.skip(_keep)) {
      await old.delete();
    }
  }

  static Future<void> delete(File f) => f.delete();
}

/// Turns a photo of a signature into a transparent picture of just the signature. [rgb] (0xRRGGBB) is the ink
/// colour, or [keepInkColour] to keep the colour the ink has in the photo. Everything that is not the signature
/// (the screen edge, the table, other text) is cut away. Null when no ink is found.
const keepInkColour = -1;

Future<Uint8List?> signatureFromPhoto(Uint8List photo, int rgb) =>
    compute(_photoToSignature, (photo, rgb));

/// The signature in a mask of ink pixels (1 = ink): the biggest sparse group of strokes that does not touch the
/// picture edge. Strokes close to each other are one group, so a long name is not split. A solid dark area
/// (a screen frame, a shadow) is not a signature.
class SignatureCluster {
  SignatureCluster(this.x0, this.y0, this.x1, this.y1, this.inGroup);

  /// Tight box around the ink of the group, in pixels (x1 and y1 are inclusive).
  final int x0, y0, x1, y1;

  /// True for a pixel that belongs to the group.
  final bool Function(int x, int y) inGroup;
}

SignatureCluster? findSignatureCluster(Uint8List ink, int w, int h) {
  final cell = math.max(1, math.max(w, h) ~/ 160);
  final gw = (w + cell - 1) ~/ cell, gh = (h + cell - 1) ~/ cell;
  final mass = Int32List(gw * gh);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      if (ink[y * w + x] != 0) mass[(y ~/ cell) * gw + x ~/ cell]++;
    }
  }
  final need = cell > 1 ? 2 : 1;
  const r = 3;
  final dil = Uint8List(gw * gh);
  for (var gy = 0; gy < gh; gy++) {
    for (var gx = 0; gx < gw; gx++) {
      if (mass[gy * gw + gx] < need) continue;
      for (var dy = -r; dy <= r; dy++) {
        final yy = gy + dy;
        if (yy < 0 || yy >= gh) continue;
        for (var dx = -r; dx <= r; dx++) {
          final xx = gx + dx;
          if (xx >= 0 && xx < gw) dil[yy * gw + xx] = 1;
        }
      }
    }
  }
  final label = Int32List(gw * gh)..fillRange(0, gw * gh, -1);
  final comps = <_Comp>[];
  for (var start = 0; start < gw * gh; start++) {
    if (dil[start] == 0 || label[start] != -1) continue;
    final id = comps.length;
    final c = _Comp();
    final stack = <int>[start];
    label[start] = id;
    while (stack.isNotEmpty) {
      final g = stack.removeLast();
      final gx = g % gw, gy = g ~/ gw;
      if (mass[g] >= need) {
        c.mass += mass[g];
        if (gx <= 1 || gy <= 1 || gx >= gw - 2 || gy >= gh - 2) c.edge = true;
      }
      for (final (dx, dy) in const [(1, 0), (-1, 0), (0, 1), (0, -1)]) {
        final nx = gx + dx, ny = gy + dy;
        if (nx < 0 || ny < 0 || nx >= gw || ny >= gh) continue;
        final n = ny * gw + nx;
        if (dil[n] != 0 && label[n] == -1) {
          label[n] = id;
          stack.add(n);
        }
      }
    }
    comps.add(c);
  }
  if (comps.isEmpty) return null;
  // Tight box of the real ink of each group.
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      if (ink[y * w + x] == 0) continue;
      final id = label[(y ~/ cell) * gw + x ~/ cell];
      if (id < 0) continue;
      comps[id].add(x, y);
    }
  }
  final minMass = math.max(8, (w * h * 0.0002).round());
  _Comp? best;
  var bestScore = 0;
  for (final pass in [0, 1]) {
    for (final c in comps) {
      if (c.mass < minMass || c.x1 < c.x0) continue;
      final box = (c.x1 - c.x0 + 1) * (c.y1 - c.y0 + 1);
      if (c.mass / box > 0.55) continue; // a solid area, not strokes
      if (pass == 0 && c.edge) continue; // touches the picture edge
      if (c.mass > bestScore) {
        best = c;
        bestScore = c.mass;
      }
    }
    if (best != null) break;
  }
  if (best == null) return null;
  final id = comps.indexOf(best);
  return SignatureCluster(best.x0, best.y0, best.x1, best.y1, (x, y) => label[(y ~/ cell) * gw + x ~/ cell] == id);
}

class _Comp {
  int mass = 0;
  bool edge = false;
  int x0 = 1 << 30, y0 = 1 << 30, x1 = -1, y1 = -1;

  void add(int x, int y) {
    if (x < x0) x0 = x;
    if (y < y0) y0 = y;
    if (x > x1) x1 = x;
    if (y > y1) y1 = y;
  }
}

/// Live: where the signature is in a small grey picture, as fractions (left, top, right, bottom), or null.
(double, double, double, double)? findSignatureLive(img.Image gray) {
  final w = gray.width, h = gray.height;
  final px = gray.getBytes(order: img.ChannelOrder.rgb);
  final lum = Uint8List(w * h);
  for (var i = 0; i < w * h; i++) {
    lum[i] = px[i * 3];
  }
  final ii = Int32List((w + 1) * (h + 1));
  for (var y = 0; y < h; y++) {
    var row = 0;
    for (var x = 0; x < w; x++) {
      row += lum[y * w + x];
      ii[(y + 1) * (w + 1) + x + 1] = ii[y * (w + 1) + x + 1] + row;
    }
  }
  final rad = math.max(4, w ~/ 20);
  final ink = Uint8List(w * h);
  for (var y = 0; y < h; y++) {
    final ya = math.max(0, y - rad), yb = math.min(h, y + rad + 1);
    for (var x = 0; x < w; x++) {
      final xa = math.max(0, x - rad), xb = math.min(w, x + rad + 1);
      final sum = ii[yb * (w + 1) + xb] - ii[ya * (w + 1) + xb] - ii[yb * (w + 1) + xa] + ii[ya * (w + 1) + xa];
      final mean = sum / ((xb - xa) * (yb - ya));
      if (lum[y * w + x] < mean - 28) ink[y * w + x] = 1;
    }
  }
  final c = findSignatureCluster(ink, w, h);
  if (c == null) return null;
  return (c.x0 / w, c.y0 / h, (c.x1 + 1) / w, (c.y1 + 1) / h);
}

Uint8List? _photoToSignature((Uint8List, int) a) {
  var im = img.decodeImage(a.$1);
  if (im == null) return null;
  im = img.bakeOrientation(im);
  final big = math.max(im.width, im.height);
  if (big > 1400) {
    final k = 1400 / big;
    im = img.copyResize(im, width: (im.width * k).round(), height: (im.height * k).round(), interpolation: img.Interpolation.average);
  }
  final flat = flattenShading(im);
  final w = flat.width, h = flat.height;
  final px = flat.getBytes(order: img.ChannelOrder.rgb);
  final orig = im.getBytes(order: img.ChannelOrder.rgb);
  final alpha = Uint8List(w * h);
  final ink = Uint8List(w * h);
  for (var i = 0; i < w * h; i++) {
    final lum = 0.299 * px[i * 3] + 0.587 * px[i * 3 + 1] + 0.114 * px[i * 3 + 2];
    var v = ((235 - lum) / (235 - 110) * 255).round().clamp(0, 255);
    if (v < 40) v = 0; // paper grain and dust
    alpha[i] = v;
    if (v > 100) ink[i] = 1;
  }
  var cluster = findSignatureCluster(ink, w, h);
  int minX, maxX, minY, maxY;
  bool Function(int, int) keep;
  if (cluster != null) {
    minX = cluster.x0;
    maxX = cluster.x1;
    minY = cluster.y0;
    maxY = cluster.y1;
    keep = cluster.inGroup;
  } else {
    // No clear group: the outline of all the ink, rows and columns with real ink pixels.
    final rowN = List<int>.filled(h, 0), colN = List<int>.filled(w, 0);
    for (var i = 0; i < w * h; i++) {
      if (ink[i] != 0) {
        colN[i % w]++;
        rowN[i ~/ w]++;
      }
    }
    minX = colN.indexWhere((n) => n >= 2);
    maxX = colN.lastIndexWhere((n) => n >= 2);
    minY = rowN.indexWhere((n) => n >= 2);
    maxY = rowN.lastIndexWhere((n) => n >= 2);
    if (minX < 0 || minY < 0) return null;
    keep = (x, y) => true;
  }
  // A safe margin so no long tail, dot or flourish is cut.
  final pad = (math.max(maxX - minX, maxY - minY) * 0.04).round().clamp(10, 48);
  final x0 = math.max(0, minX - pad), y0 = math.max(0, minY - pad);
  final x1 = math.min(w - 1, maxX + pad), y1 = math.min(h - 1, maxY + pad);
  final out = img.Image(width: x1 - x0 + 1, height: y1 - y0 + 1, numChannels: 4);
  final fixed = a.$2 != keepInkColour;
  final fr = (a.$2 >> 16) & 0xFF, fg = (a.$2 >> 8) & 0xFF, fb = a.$2 & 0xFF;
  for (var y = y0; y <= y1; y++) {
    for (var x = x0; x <= x1; x++) {
      final i = y * w + x;
      final al = keep(x, y) ? alpha[i] : 0;
      if (fixed) {
        out.setPixelRgba(x - x0, y - y0, fr, fg, fb, al);
      } else {
        // The ink colour without the paper behind it: take the paper away in proportion to the transparency.
        final f = al / 255.0;
        int c(int ch) => f < 0.05 ? 0 : (((orig[i * 3 + ch] - (1 - f) * 245) / f).round().clamp(0, 255));
        out.setPixelRgba(x - x0, y - y0, c(0), c(1), c(2), al);
      }
    }
  }
  return img.encodePng(out);
}

/// The same ink in another colour (0xRRGGBB). The transparency is kept.
Uint8List recolorSignature(Uint8List png, int rgb) {
  final im = img.decodePng(png);
  if (im == null) return png;
  final r = (rgb >> 16) & 0xFF, g = (rgb >> 8) & 0xFF, b = rgb & 0xFF;
  for (final p in im) {
    p
      ..r = r
      ..g = g
      ..b = b;
  }
  return img.encodePng(im);
}
