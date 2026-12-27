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

/// Turns a photo of a signature on paper into a transparent picture of just the ink, drawn in
/// [rgb] (0xRRGGBB). Null when no ink is found.
Future<Uint8List?> signatureFromPhoto(Uint8List photo, int rgb) =>
    compute(_photoToSignature, (photo, rgb));

Uint8List? _photoToSignature((Uint8List, int) a) {
  var im = img.decodeImage(a.$1);
  if (im == null) return null;
  final big = math.max(im.width, im.height);
  if (big > 1400) {
    final k = 1400 / big;
    im = img.copyResize(im, width: (im.width * k).round(), height: (im.height * k).round(), interpolation: img.Interpolation.average);
  }
  final flat = flattenShading(im);
  final w = flat.width, h = flat.height;
  final px = flat.getBytes(order: img.ChannelOrder.rgb);
  final alpha = Uint8List(w * h);
  final rowN = List<int>.filled(h, 0), colN = List<int>.filled(w, 0);
  for (var i = 0; i < w * h; i++) {
    final lum = 0.299 * px[i * 3] + 0.587 * px[i * 3 + 1] + 0.114 * px[i * 3 + 2];
    var v = ((235 - lum) / (235 - 110) * 255).round().clamp(0, 255);
    if (v < 40) v = 0; // paper grain and dust
    alpha[i] = v;
    if (v > 100) {
      colN[i % w]++;
      rowN[i ~/ w]++;
    }
  }
  // The outline of the ink: rows and columns with a few real ink pixels, so lone specks are ignored.
  final minX = colN.indexWhere((n) => n >= 3), maxX = colN.lastIndexWhere((n) => n >= 3);
  final minY = rowN.indexWhere((n) => n >= 3), maxY = rowN.lastIndexWhere((n) => n >= 3);
  if (minX < 0 || minY < 0) return null;
  const pad = 6;
  final x0 = math.max(0, minX - pad), y0 = math.max(0, minY - pad);
  final x1 = math.min(w - 1, maxX + pad), y1 = math.min(h - 1, maxY + pad);
  final out = img.Image(width: x1 - x0 + 1, height: y1 - y0 + 1, numChannels: 4);
  final r = (a.$2 >> 16) & 0xFF, g = (a.$2 >> 8) & 0xFF, b = a.$2 & 0xFF;
  for (var y = y0; y <= y1; y++) {
    for (var x = x0; x <= x1; x++) {
      out.setPixelRgba(x - x0, y - y0, r, g, b, alpha[y * w + x]);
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
