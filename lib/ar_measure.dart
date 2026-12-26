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

  /// The points laid flat on their own plane, in metres, centred on their middle. For drawing the shape to scale.
  List<Vector2> get flat {
    if (points.isEmpty) return const [];
    final c = points.fold(Vector3.zero(), (a, b) => a + b) / points.length.toDouble();
    if (points.length < 3) {
      final d = points.last - points.first;
      final len = d.length;
      return [for (final p in points) Vector2((p - c).dot(len == 0 ? Vector3(1, 0, 0) : d / len), 0)];
    }
    var n = Vector3.zero();
    for (var i = 0; i < points.length; i++) {
      n += (points[i] - c).cross(points[(i + 1) % points.length] - c);
    }
    if (n.length == 0) return [for (final p in points) Vector2(p.x - c.x, p.z - c.z)];
    n.normalize();
    final helper = n.x.abs() < 0.9 ? Vector3(1, 0, 0) : Vector3(0, 1, 0);
    final u = helper.cross(n)..normalize();
    final v = n.cross(u);
    return [for (final p in points) Vector2((p - c).dot(u), (p - c).dot(v))];
  }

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

/// Works out where a point of the real world lands on the screen, from the camera pose that
/// the AR session reports. The lens angle and the screen turn differ between phones, so both are found from the
/// taps themselves: each tap gives a world point and the place on the screen where the finger was.
class ArProjector {
  ArProjector(this.width, this.height);

  final double width, height;
  double _f = 0;
  int _turn = 0;
  bool get ready => _f > 0;

  final _samples = <(Matrix4 pose, Vector3 world, double dx, double dy)>[];

  /// Camera space as x right, y up, z backwards (AR pose). Returns the offset from the screen centre for turn [k].
  static (double, double)? _model(Matrix4 pose, Vector3 world, int k) {
    final inv = Matrix4.copy(pose)..invert();
    final c = inv.transform3(Vector3.copy(world));
    if (c.z >= -0.05) return null;
    var x = c.x / -c.z, y = -c.y / -c.z;
    for (var i = 0; i < k; i++) {
      final nx = -y, ny = x;
      x = nx;
      y = ny;
    }
    return (x, y);
  }

  /// A tap at ([sx], [sy]) hit [world] while the camera was at [pose].
  void addTap(Matrix4 pose, Vector3 world, double sx, double sy) {
    _samples.add((pose, world, sx - width / 2, sy - height / 2));
    _fit();
  }

  void _fit() {
    var bestErr = double.infinity;
    for (var k = 0; k < 4; k++) {
      var num = 0.0, den = 0.0;
      final m = <(double, double, double, double)>[];
      for (final s in _samples) {
        final r = _model(s.$1, s.$2, k);
        if (r == null) continue;
        m.add((r.$1, r.$2, s.$3, s.$4));
        num += r.$1 * s.$3 + r.$2 * s.$4;
        den += r.$1 * r.$1 + r.$2 * r.$2;
      }
      if (m.isEmpty || den < 1e-9) continue;
      final f = num / den;
      if (f < width * 0.3 || f > width * 3) continue;
      var err = 0.0;
      for (final e in m) {
        final ex = e.$1 * f - e.$3, ey = e.$2 * f - e.$4;
        err += math.sqrt(ex * ex + ey * ey);
      }
      err /= m.length;
      if (err < bestErr) {
        bestErr = err;
        _f = f;
        _turn = k;
      }
    }
    if (bestErr > width * 0.2) _f = 0;
  }

  /// Screen position of [world], or null when it is behind the camera or the projector is not fitted yet.
  (double, double)? project(Matrix4 pose, Vector3 world) {
    if (!ready) return null;
    final r = _model(pose, world, _turn);
    if (r == null) return null;
    return (width / 2 + r.$1 * _f, height / 2 + r.$2 * _f);
  }
}
