import 'package:flutter_test/flutter_test.dart';
import 'package:pdf_maker/area_math.dart';

void main() {
  // A made-up camera view of a flat floor: this maps real mm (u, v) to photo pixels (x, y).
  Pt photo(double u, double v) {
    final w = 1 + 0.0004 * u + 0.0009 * v;
    return ((0.6 * u + 0.2 * v + 120) / w, (0.05 * u + 0.5 * v + 80) / w);
  }

  test('reference object gives lengths and area of other things on the same floor', () {
    // An A4 sheet (210 x 297) lies at (400, 300) on the floor.
    final ref = [photo(400, 300), photo(610, 300), photo(610, 597), photo(400, 597)];
    final m = FlatMeasure.fromReference(ref, 210, 297)!;
    // A 1000 x 600 mm table top elsewhere on the floor.
    final table = [photo(1000, 200), photo(2000, 200), photo(2000, 800), photo(1000, 800)];
    expect(m.distance(table[0], table[1]), closeTo(1000, 1));
    expect(m.distance(table[1], table[2]), closeTo(600, 1));
    expect(m.area(table), closeTo(600000, 600));
  });

  test('a bad reference gives null', () {
    expect(FlatMeasure.fromReference([(0, 0), (1, 1), (2, 2), (3, 3)], 210, 297), isNull);
  });

  test('text for lengths and areas', () {
    expect(lengthText(850, imperial: false), '85.0 cm');
    expect(lengthText(2500, imperial: false), '2.50 m');
    expect(lengthText(254, imperial: true), '10.0 in');
    expect(areaText(2.5e6, imperial: false), '2.50 m²');
  });
}
