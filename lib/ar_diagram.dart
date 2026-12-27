import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'ar_measure.dart';

/// A clean picture of what was measured: the shape drawn to scale, each side with its length,
/// and the area and perimeter underneath. [areaLabel], [perimeterLabel] and [lengthLabel] are the words shown.
Future<Uint8List> buildMeasureDiagram(
  ArMeasure m, {
  required bool metric,
  required String areaLabel,
  required String perimeterLabel,
  required String lengthLabel,
}) async {
  const w = 1080.0, h = 1350.0;
  final rec = ui.PictureRecorder();
  final cv = Canvas(rec);
  cv.drawRect(const Rect.fromLTWH(0, 0, w, h), Paint()..color = const Color(0xFFFFFFFF));

  final flat = m.flat;
  final sides = m.sides;
  final isShape = m.points.length >= 3;
  if (flat.isNotEmpty) {
    var minX = double.infinity, maxX = -double.infinity, minY = double.infinity, maxY = -double.infinity;
    for (final p in flat) {
      minX = math.min(minX, p.x);
      maxX = math.max(maxX, p.x);
      minY = math.min(minY, p.y);
      maxY = math.max(maxY, p.y);
    }
    final bw = math.max(maxX - minX, 1e-6), bh = math.max(maxY - minY, 1e-6);
    const boxW = 760.0, boxH = 700.0;
    final k = math.min(boxW / bw, boxH / bh);
    final ox = w / 2 - (minX + maxX) / 2 * k, oy = 520 - (minY + maxY) / 2 * k;
    Offset at(int i) => Offset(ox + flat[i].x * k, oy + flat[i].y * k);
    final centre = Offset(ox, oy);

    final path = Path()..moveTo(at(0).dx, at(0).dy);
    for (var i = 1; i < flat.length; i++) {
      path.lineTo(at(i).dx, at(i).dy);
    }
    if (isShape) {
      path.close();
      cv.drawPath(path, Paint()..color = const Color(0x1A2F8CFF));
    }
    final line = Paint()
      ..color = const Color(0xFF2F8CFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeJoin = StrokeJoin.round;
    cv.drawPath(path, line);
    final dot = Paint()..color = const Color(0xFF2F8CFF);
    for (var i = 0; i < flat.length; i++) {
      cv.drawCircle(at(i), 11, dot);
    }
    for (var i = 0; i < sides.length; i++) {
      final a = at(i), b = at((i + 1) % flat.length);
      final mid = Offset((a.dx + b.dx) / 2, (a.dy + b.dy) / 2);
      var out = mid - centre;
      if (!isShape) out = const Offset(0, -1);
      final len = out.distance == 0 ? 1.0 : out.distance;
      final lab = Offset(mid.dx + out.dx / len * 46, mid.dy + out.dy / len * 34);
      _text(cv, arLength(sides[i], metric: metric), lab, 40, const Color(0xFF1B2A4E), FontWeight.w600);
    }
  }

  if (isShape) {
    _text(cv, '$areaLabel: ${arArea(m.area, metric: metric)}', const Offset(w / 2, 1060), 64, const Color(0xFF1B2A4E), FontWeight.w800);
    _text(cv, '$perimeterLabel: ${arLength(m.perimeter, metric: metric)}', const Offset(w / 2, 1150), 44, const Color(0xFF55627F), FontWeight.w600);
  } else if (m.points.length == 2) {
    _text(cv, '$lengthLabel: ${arLength(m.length, metric: metric)}', const Offset(w / 2, 1060), 64, const Color(0xFF1B2A4E), FontWeight.w800);
  }

  final img = await rec.endRecording().toImage(w.toInt(), h.toInt());
  final data = await img.toByteData(format: ui.ImageByteFormat.png);
  img.dispose();
  return data!.buffer.asUint8List();
}

void _text(Canvas cv, String s, Offset centre, double size, Color color, FontWeight weight) {
  final tp = TextPainter(
    text: TextSpan(text: s, style: TextStyle(fontSize: size, color: color, fontWeight: weight)),
    textDirection: TextDirection.ltr,
  )..layout(maxWidth: 980);
  tp.paint(cv, centre - Offset(tp.width / 2, tp.height / 2));
}
