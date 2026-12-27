import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pdf_maker/smart_scan.dart';

img.Image _fill(int w, int h, int r, int g, int b) {
  final im = img.Image(width: w, height: h, numChannels: 3);
  img.fill(im, color: img.ColorRgb8(r, g, b));
  return im;
}

void _blob(img.Image im, int x0, int y0, int x1, int y1) {
  for (var y = y0; y < y1; y++) {
    for (var x = x0; x < x1; x++) {
      im.setPixelRgb(x, y, 200, 150, 120); // skin tone
    }
  }
}

void main() {
  test('a skin coloured wall in a street photo is not painted over', () {
    final scene = _fill(400, 500, 70, 110, 190); // blue sky and shade, not paper
    _blob(scene, 200, 150, 400, 330); // a big beige wall that touches the edge
    final out = removeFingers(scene);
    expect(out.getPixel(300, 250).r, 200);
    expect(out.getPixel(300, 250).g, 150);
  });

  test('a finger at the edge of a white page is still removed', () {
    final page = _fill(400, 500, 240, 240, 236);
    _blob(page, 0, 200, 60, 300); // a finger, about 3 percent of the picture
    final out = removeFingers(page);
    expect(out.getPixel(20, 250).r, greaterThan(225));
    expect(out.getPixel(20, 250).b, greaterThan(215));
  });
}
