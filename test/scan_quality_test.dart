import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pdf_maker/imaging.dart';

/// Scan quality check. Every page in test_assets/scan_quality is run through every filter, and the numbers
/// are printed as a table. Add a photo to that folder and it joins the table. See docs/SCAN-QUALITY.md.
///
/// sharp  = how crisp the edges are (higher is crisper)
/// range  = difference between the darkest and lightest parts (higher is more contrast)
/// paper  = how white the paper is, 0 to 255 (255 is white)
/// flat   = how even the paper is, standard deviation of the paper (lower is more even)
({double sharp, double range, double paper, double flat}) _measure(img.Image src) {
  final small = src.width > 800 ? img.copyResize(src, width: 800) : src;
  final g = img.grayscale(small);
  final w = g.width, h = g.height;
  final lum = List<double>.generate(w * h, (i) => g.getPixel(i % w, i ~/ w).r.toDouble());
  var sum = 0.0, sum2 = 0.0, n = 0;
  for (var y = 1; y < h - 1; y++) {
    for (var x = 1; x < w - 1; x++) {
      final i = y * w + x;
      final l = lum[i - 1] + lum[i + 1] + lum[i - w] + lum[i + w] - 4 * lum[i];
      sum += l;
      sum2 += l * l;
      n++;
    }
  }
  final sharp = sum2 / n - math.pow(sum / n, 2);
  final sorted = [...lum]..sort();
  double pct(double p) => sorted[((sorted.length - 1) * p).round()];
  final paperPixels = [for (final v in sorted) if (v >= pct(0.5)) v];
  final mean = paperPixels.reduce((a, b) => a + b) / paperPixels.length;
  final variance = paperPixels.fold<double>(0, (s, v) => s + (v - mean) * (v - mean)) / paperPixels.length;
  return (sharp: sharp.toDouble(), range: pct(0.95) - pct(0.05), paper: pct(0.9), flat: math.sqrt(variance));
}

void main() {
  test('scan quality table', () async {
    final dir = Directory('test_assets/scan_quality');
    final files = dir.listSync().whereType<File>().where((f) => RegExp(r'\.(png|jpe?g)$', caseSensitive: false).hasMatch(f.path)).toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    expect(files, isNotEmpty);
    final buf = StringBuffer('\nSCAN QUALITY (sharp / range / paper / flat)\n');
    for (final f in files) {
      final bytes = await f.readAsBytes();
      buf.writeln('\n${f.uri.pathSegments.last}');
      for (final filter in PageFilter.values) {
        final out = await applyFilter(bytes, filter);
        final im = img.decodeImage(out);
        expect(im, isNotNull, reason: '${f.path} with ${filter.name} gave no picture');
        final m = _measure(im!);
        buf.writeln('  ${filter.name.padRight(10)} ${m.sharp.toStringAsFixed(0).padLeft(7)} ${m.range.toStringAsFixed(0).padLeft(5)} ${m.paper.toStringAsFixed(0).padLeft(5)} ${m.flat.toStringAsFixed(1).padLeft(6)}');
      }
    }
    // Printed on purpose: CI shows it in the log.
    debugPrint(buf.toString());
  }, timeout: const Timeout(Duration(minutes: 10)));
}
