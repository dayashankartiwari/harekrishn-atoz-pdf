import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pdf_maker/signatures.dart';

void main() {
  test('finds only the signature, not the screen frame or toolbar text', () {
    const w = 800, h = 600;
    final ink = Uint8List(w * h);
    void dot(int x, int y, int r) {
      for (var dy = -r; dy <= r; dy++) {
        for (var dx = -r; dx <= r; dx++) {
          final xx = x + dx, yy = y + dy;
          if (xx >= 0 && yy >= 0 && xx < w && yy < h) ink[yy * w + xx] = 1;
        }
      }
    }

    for (var x = 0; x < w; x++) {
      for (var y = 0; y < 25; y++) {
        ink[y * w + x] = 1;
        ink[(h - 1 - y) * w + x] = 1;
      }
    }
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < 25; x++) {
        ink[y * w + x] = 1;
        ink[y * w + w - 1 - x] = 1;
      }
    }
    for (var k = 0; k < 5; k++) {
      for (var x = 60 + k * 120; x < 150 + k * 120; x += 6) {
        dot(x, 70, 2);
      }
    }
    for (var t = 0; t < 600; t++) {
      dot((250 + t * 0.55).round(), 300 + (40 * math.sin(t / 18.0)).round(), 2);
    }
    for (var x = 300; x < 520; x++) {
      dot(x, 360, 1);
    }
    final c = findSignatureCluster(ink, w, h)!;
    expect(c.x0, inInclusiveRange(240, 255));
    expect(c.y0, inInclusiveRange(250, 265));
    expect(c.x1, inInclusiveRange(575, 590));
    expect(c.y1, inInclusiveRange(355, 365)); // the thin tail is inside the box
  });

  test('a picture with only solid dark areas has no signature', () {
    const w = 400, h = 300;
    final ink = Uint8List(w * h);
    for (var y = 100; y < 200; y++) {
      for (var x = 100; x < 300; x++) {
        ink[y * w + x] = 1;
      }
    }
    expect(findSignatureCluster(ink, w, h), isNull);
  });
}
