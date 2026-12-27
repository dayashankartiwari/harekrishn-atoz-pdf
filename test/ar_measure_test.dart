import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math_64.dart';
import 'package:pdf_maker/ar_measure.dart';

void main() {
  test('rectangle 0.6 x 0.4 on a table: area and flat shape', () {
    final m = ArMeasure([Vector3(0, 0, 0), Vector3(0.6, 0, 0), Vector3(0.6, 0, 0.4), Vector3(0, 0, 0.4)]);
    expect(m.area, closeTo(0.24, 1e-9));
    expect(m.perimeter, closeTo(2.0, 1e-9));
    final f = m.flat;
    final w = f.map((e) => e.x).reduce(math.max) - f.map((e) => e.x).reduce(math.min);
    final h = f.map((e) => e.y).reduce(math.max) - f.map((e) => e.y).reduce(math.min);
    expect([w, h]..sort(), [closeTo(0.4, 1e-6), closeTo(0.6, 1e-6)]);
  });

  for (final turn in [0, 1, 2, 3]) {
    test('projector learns the lens and screen turn $turn', () {
      const W = 1080.0, H = 2200.0, F = 1500.0;
      final pose = Matrix4.identity()..setTranslation(Vector3(0.1, 0.2, 0.0))..rotateX(-0.9)..rotateY(0.2);
      Offset2 shoot(Vector3 p) {
        final inv = Matrix4.copy(pose)..invert();
        final c = inv.transform3(Vector3.copy(p));
        var x = c.x / -c.z, y = -c.y / -c.z;
        for (var i = 0; i < turn; i++) {
          final nx = -y, ny = x;
          x = nx;
          y = ny;
        }
        return Offset2(W / 2 + x * F, H / 2 + y * F);
      }
      final pts = [Vector3(-0.3, -1.0, -1.5), Vector3(0.4, -1.0, -1.6), Vector3(0.3, -1.0, -2.2), Vector3(-0.2, -1.0, -2.1)];
      final proj = ArProjector(W, H);
      for (final p in pts.take(2)) {
        final s = shoot(p);
        proj.addTap(pose, p, s.x, s.y);
      }
      expect(proj.ready, isTrue);
      final pose2 = Matrix4.copy(pose)..translate(0.05, 0.0, -0.05);
      for (final p in pts) {
        final a = proj.project(pose, p)!;
        final b = shoot(p);
        expect((a.$1 - b.x).abs() + (a.$2 - b.y).abs(), lessThan(3));
      }
      expect(proj.project(pose2, pts[2]), isNotNull);
    });
  }
}

class Offset2 {
  Offset2(this.x, this.y);
  final double x, y;
}
