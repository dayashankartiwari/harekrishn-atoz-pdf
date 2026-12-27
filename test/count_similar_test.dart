import 'dart:math' as math;
import 'package:image/image.dart' as img;
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf_maker/count_objects.dart';

img.Image scene() {
  final im = img.Image(width: 600, height: 800);
  final rnd = math.Random(3);
  for (var y = 0; y < 800; y++) {
    for (var x = 0; x < 600; x++) {
      final v = 205 + 25 * math.sin(x / 70 + y / 90) + rnd.nextInt(9);
      im.setPixelRgb(x, y, v.round(), v.round(), (v - 4).round());
    }
  }
  void disc(int cx, int cy, int r, int cr, int cg, int cb) {
    for (var y = cy - r; y <= cy + r; y++) {
      for (var x = cx - r; x <= cx + r; x++) {
        final d = math.sqrt((x - cx) * (x - cx) + (y - cy) * (y - cy));
        if (d <= r) {
          final shade = 1 - 0.25 * (d / r);
          im.setPixelRgb(x, y, (cr * shade).round(), (cg * shade).round(), (cb * shade).round());
        }
      }
    }
  }
  final gold = [for (var i = 0; i < 12; i++) (70 + (i % 4) * 130, 120 + (i ~/ 4) * 170)];
  for (final (x, y) in gold) disc(x, y, 38, 200, 165, 50);
  for (final (x, y) in [(120, 700), (300, 720), (480, 690)]) disc(x, y, 38, 150, 150, 155);
  return im;
}

void main() {
  test('tap a gold coin counts the 12 gold coins only', () {
    final r = countSimilar(scene(), 70 / 600, 120 / 800);
    expect(r.length, 12);
  });
  test('tap a silver coin counts the 3 silver coins', () {
    final r = countSimilar(scene(), 120 / 600, 700 / 800);
    expect(r.length, 3);
  });
  test('tap on the empty surface finds nothing', () {
    final r = countSimilar(scene(), 265 / 600, 375 / 800);
    expect(r.length, lessThan(2));
  });
}
