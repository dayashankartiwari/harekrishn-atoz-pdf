import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pdf_maker/count_objects.dart';

img.Image _discs(List<(int, int)> at, int r, {required bool darkOnLight, bool shadow = true}) {
  final im = img.Image(width: 600, height: 450);
  for (var y = 0; y < im.height; y++) {
    for (var x = 0; x < im.width; x++) {
      final base = darkOnLight ? 215 : 40;
      final shade = shadow ? (x / im.width * 30).round() : 0;
      final v = (base + (darkOnLight ? -shade : shade)).clamp(0, 255);
      im.setPixelRgb(x, y, v, v, v);
    }
  }
  final fill = darkOnLight ? 60 : 225;
  for (final (cx, cy) in at) {
    for (var y = cy - r; y <= cy + r; y++) {
      for (var x = cx - r; x <= cx + r; x++) {
        if ((x - cx) * (x - cx) + (y - cy) * (y - cy) <= r * r && x >= 0 && y >= 0 && x < im.width && y < im.height) {
          im.setPixelRgb(x, y, fill, fill, fill);
        }
      }
    }
  }
  return im;
}

List<(int, int)> _grid(int cols, int rows, {int gap = 70}) =>
    [for (var j = 0; j < rows; j++) for (var i = 0; i < cols; i++) (60 + i * gap, 60 + j * gap)];

void main() {
  test('counts dark objects on a light surface with a shadow', () {
    final pts = _grid(7, 5);
    final n = countObjects(_discs(pts, 16, darkOnLight: true)).length;
    expect(n, inInclusiveRange(33, 37), reason: 'drew 35');
  });

  test('counts bright objects on a dark surface', () {
    final pts = _grid(6, 4);
    final n = countObjects(_discs(pts, 18, darkOnLight: false), dark: false).length;
    expect(n, inInclusiveRange(22, 26), reason: 'drew 24');
  });

  test('splits objects that touch', () {
    final pts = <(int, int)>[];
    for (var j = 0; j < 3; j++) {
      for (var i = 0; i < 5; i++) {
        final x = 60 + i * 110, y = 70 + j * 120;
        pts.add((x, y));
        if (i.isEven) pts.add((x + 24, y)); // second disc overlaps the first
      }
    }
    final n = countObjects(_discs(pts, 16, darkOnLight: true)).length;
    expect(n, inInclusiveRange((pts.length * 0.85).floor(), (pts.length * 1.15).ceil()), reason: 'drew ${pts.length}');
  });

  test('an empty surface gives zero and the spots lie inside the picture', () {
    expect(countObjects(_discs(const [], 10, darkOnLight: true)), isEmpty);
    final spots = countObjects(_discs(_grid(4, 3), 16, darkOnLight: true));
    expect(spots.every((s) => s.x > 0 && s.x < 1 && s.y > 0 && s.y < 1), isTrue);
    expect(math.max(0, spots.length), greaterThan(0));
  });
}
