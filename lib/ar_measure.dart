import 'dart:math' as math;

import 'package:vector_math/vector_math_64.dart';

/// Length and area from points the AR session placed in the real world (metres).
class ArMeasure {
  ArMeasure(this.points);

  final List<Vector3> points;

  /// Length of each side, in order. With 3 or more points the last side closes the shape.
  List<double> get sides {
    final out = <double>[];
    for (var i = 0; i + 1 < points.length; i++) {
      out.add(points[i].distanceTo(points[i + 1]));
    }
    if (points.length >= 3) out.add(points.last.distanceTo(points.first));
    return out;
  }

  double get length => points.length < 2 ? 0 : points[0].distanceTo(points[1]);

  double get perimeter => sides.fold(0.0, (a, b) => a + b);

  /// Area of the shape in square metres. The points are flattened onto their own plane first.
  double get area {
    if (points.length < 3) return 0;
    var n = Vector3.zero();
    for (var i = 0; i < points.length; i++) {
      final a = points[i], b = points[(i + 1) % points.length];
      n += a.cross(b);
    }
    return n.length / 2;
  }
}

String arLength(double metres, {required bool metric}) {
  if (metric) {
    return metres >= 1 ? '${metres.toStringAsFixed(2)} m' : '${(metres * 100).toStringAsFixed(1)} cm';
  }
  final inch = metres / 0.0254;
  return inch >= 36 ? '${(inch / 12).toStringAsFixed(2)} ft' : '${inch.toStringAsFixed(1)} in';
}

String arArea(double squareMetres, {required bool metric}) {
  if (metric) {
    return squareMetres >= 1 ? '${squareMetres.toStringAsFixed(2)} m²' : '${(squareMetres * 10000).toStringAsFixed(0)} cm²';
  }
  final ft2 = squareMetres / (0.3048 * 0.3048);
  return ft2 >= 1 ? '${ft2.toStringAsFixed(2)} ft²' : '${(squareMetres / (0.0254 * 0.0254)).toStringAsFixed(0)} in²';
}

double roundTo(double v, int digits) {
  final f = math.pow(10, digits);
  return (v * f).round() / f;
}
