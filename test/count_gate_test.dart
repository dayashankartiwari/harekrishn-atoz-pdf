import 'dart:math' as math;
import 'package:image/image.dart' as img;
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf_maker/count_objects.dart';
void main() {
  test('coins counted, noise not', () {
    final a = img.Image(width: 600, height: 800)..clear(img.ColorRgb8(220, 220, 220));
    var n = 0;
    for (var r = 0; r < 4; r++) for (var c = 0; c < 3; c++) { img.fillCircle(a, x: 120 + c * 180, y: 140 + r * 170, radius: 45, color: img.ColorRgb8(90, 60, 30)); n++; }
    final got = countObjects(a, dark: true).length;
    expect(got, n);
    final rnd = math.Random(3);
    final b = img.Image(width: 600, height: 800);
    for (final p in b) { final v = rnd.nextInt(256); p..r = v..g = v..b = v; }
    final noise = countObjects(b, dark: true).length;
    expect(noise, 0);
  });
}
