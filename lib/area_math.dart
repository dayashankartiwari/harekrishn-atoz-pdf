import 'dart:math' as math;

/// A point in the picture, in pixels or in 0 to 1 picture units.
typedef Pt = (double, double);

/// Maps points of a photo onto a flat surface in real units, using a reference rectangle of known size
/// that lies on that surface. The four reference corners are given in the photo, clockwise from top left.
class FlatMeasure {
  FlatMeasure._(this._h);

  final List<double> _h;

  /// [refW] and [refH] are the real width (top edge) and height (left edge) of the reference.
  /// Returns null when the corners do not make a usable four sided shape.
  static FlatMeasure? fromReference(List<Pt> corners, double refW, double refH) {
    if (corners.length != 4 || refW <= 0 || refH <= 0) return null;
    final dst = <Pt>[(0, 0), (refW, 0), (refW, refH), (0, refH)];
    final a = List.generate(8, (_) => List<double>.filled(9, 0));
    for (var i = 0; i < 4; i++) {
      final (x, y) = corners[i];
      final (u, v) = dst[i];
      a[2 * i] = [x, y, 1, 0, 0, 0, -u * x, -u * y, u];
      a[2 * i + 1] = [0, 0, 0, x, y, 1, -v * x, -v * y, v];
    }
    final sol = _solve(a);
    if (sol == null) return null;
    return FlatMeasure._([...sol, 1.0]);
  }

  /// A point of the photo in real units.
  Pt map(Pt p) {
    final (x, y) = p;
    final w = _h[6] * x + _h[7] * y + _h[8];
    return ((_h[0] * x + _h[1] * y + _h[2]) / w, (_h[3] * x + _h[4] * y + _h[5]) / w);
  }

  double distance(Pt a, Pt b) {
    final (ax, ay) = map(a);
    final (bx, by) = map(b);
    return math.sqrt((ax - bx) * (ax - bx) + (ay - by) * (ay - by));
  }

  /// Area of the shape with these photo points as corners, in square real units.
  double area(List<Pt> poly) {
    if (poly.length < 3) return 0;
    final m = poly.map(map).toList();
    var s = 0.0;
    for (var i = 0; i < m.length; i++) {
      final (x1, y1) = m[i];
      final (x2, y2) = m[(i + 1) % m.length];
      s += x1 * y2 - x2 * y1;
    }
    return s.abs() / 2;
  }
}

List<double>? _solve(List<List<double>> a) {
  const n = 8;
  for (var c = 0; c < n; c++) {
    var best = c;
    for (var r = c + 1; r < n; r++) {
      if (a[r][c].abs() > a[best][c].abs()) best = r;
    }
    if (a[best][c].abs() < 1e-9) return null;
    final t = a[c];
    a[c] = a[best];
    a[best] = t;
    for (var r = 0; r < n; r++) {
      if (r == c) continue;
      final f = a[r][c] / a[c][c];
      for (var k = c; k <= n; k++) {
        a[r][k] -= f * a[c][k];
      }
    }
  }
  return [for (var i = 0; i < n; i++) a[i][n] / a[i][i]];
}

/// A known flat object to lay on the surface. Sizes are in millimetres.
class RefObject {
  const RefObject(this.key, this.w, this.h);

  final String key;
  final double w, h;
}

const refObjects = [
  RefObject('refA4', 210, 297),
  RefObject('refLetter', 215.9, 279.4),
  RefObject('refCard', 85.6, 53.98),
];

/// Text for a length in millimetres. Metric below 1 m in cm, above in m. [imperial] gives inches and feet.
String lengthText(double mm, {required bool imperial}) {
  if (imperial) {
    final inch = mm / 25.4;
    if (inch < 24) return '${inch.toStringAsFixed(1)} in';
    return '${(inch / 12).toStringAsFixed(2)} ft';
  }
  if (mm < 1000) return '${(mm / 10).toStringAsFixed(1)} cm';
  return '${(mm / 1000).toStringAsFixed(2)} m';
}

String areaText(double mm2, {required bool imperial}) {
  if (imperial) {
    final sqin = mm2 / 645.16;
    if (sqin < 288) return '${sqin.toStringAsFixed(1)} sq in';
    return '${(sqin / 144).toStringAsFixed(2)} sq ft';
  }
  if (mm2 < 1e6) return '${(mm2 / 100).toStringAsFixed(1)} cm²';
  return '${(mm2 / 1e6).toStringAsFixed(2)} m²';
}
