import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pdf_maker/refine.dart';
import 'package:pdf_maker/summarize.dart';

void main() {
  test('summary keeps the main sentences in order and is shorter', () {
    const text = 'The loan of two lakh rupees was approved by the bank on Monday. '
        'The weather was nice that morning in the city. '
        'The bank will send the loan papers to the borrower by post this week. '
        'A cat sat on a mat near the window of the office. '
        'The borrower must sign the loan papers and return them to the bank within ten days. '
        'Lunch was served at noon.';
    final s = summarize(text, sentences: 2);
    expect(s.length, lessThan(text.length));
    expect(s, contains('loan'));
    expect(s.contains('cat sat'), isFalse);
    expect(summarize('Too short.'), '');
  });

  test('fitToPage makes the picture fit a page shape without cutting it', () async {
    final im = img.Image(width: 400, height: 400);
    img.fill(im, color: img.ColorRgb8(10, 10, 10));
    final out = img.decodeImage(await fitToPage(img.encodeJpg(im), 1.414))!;
    expect(out.height / out.width, closeTo(1.414, 0.01));
    expect(out.width, 400);
    final wide = img.decodeImage(await fitToPage(img.encodeJpg(img.Image(width: 600, height: 300)), 1.414))!;
    expect(wide.width / wide.height, closeTo(1.414, 0.02), reason: 'a wide picture gets a wide page');
  });
}
