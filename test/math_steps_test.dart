import 'package:flutter_test/flutter_test.dart';
import 'package:pdf_maker/math_steps.dart';

void main() {
  pickMathTests();
  test('brackets then times', () {
    final r = solveWithSteps('(25 + 15) × 2');
    expect(r.answer, '80');
    expect(r.steps, ['25 + 15 = 40', '40 × 2 = 80']);
  });
  test('order of work', () {
    final r = solveWithSteps('18 ÷ 3 + 7');
    expect(r.steps, ['18 ÷ 3 = 6', '6 + 7 = 13']);
  });
  test('quadratic', () {
    final r = solveWithSteps('x^2 - 5x + 6 = 0');
    expect(r.answer, 'x = 2 or x = 3');
    expect(r.steps.length, greaterThanOrEqualTo(4));
  });
  test('linear', () {
    final r = solveWithSteps('2x + 3 = 11');
    expect(r.answer, 'x = 4');
  });
  test('sqrt and power', () {
    final r = solveWithSteps('√49 + 2^3');
    expect(r.answer, '15');
  });
  test('clean ocr', () {
    expect(cleanMathText('5r+ 6z- 1-0.'), '5x+ 6x- 1= 0');
    expect(cleanMathText('5x2+6x-1=0'), '5x^2+6x-1=0');
    expect(cleanMathText('1O+5'), '10+5');
  });
}

void pickMathTests() {
  group('pickMathText', () {
    test('takes the line that can be solved, not the page title', () {
      final r = pickMathText([
        ['Sum and Product of Roots - Examples', 'roots of 5r+ 6z- 1-0.'],
      ]);
      expect(solveWithSteps(r).answer, isNotEmpty);
    });
    test('prefers the reading that solves over one that does not', () {
      final r = pickMathText([
        ['E5a + 62 1=0'],
        ['(25 + 15) × 2'],
      ]);
      expect(r, contains('25'));
      expect(solveWithSteps(r).answer, contains('80'));
    });
    test('an unreadable picture still returns its best text to edit', () {
      expect(pickMathText([['E5a + 62 1=0']]), isNotEmpty);
    });
  });
}
