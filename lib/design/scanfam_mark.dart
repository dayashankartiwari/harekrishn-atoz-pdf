import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// The ScanFam logo, drawn in one colour so it can follow the theme. Parts: the printer body,
/// the page tray (drawn as a path so it can slide), the word, and the green light.
class MarkImages {
  MarkImages(this.body, this.text, this.glyph);

  final ui.Image body;
  final ui.Image text;
  final ui.Image glyph;

  static MarkImages? _cache;
  static Future<MarkImages>? _loading;

  static MarkImages? get cached => _cache;

  static Future<MarkImages> load() => _loading ??= () async {
    Future<ui.Image> one(String name) async {
      final d = await rootBundle.load('assets/brand/$name');
      return decodeImageFromList(d.buffer.asUint8List());
    }

    final m = MarkImages(
      await one('mark_body.png'),
      await one('mark_text.png'),
      await one('mark_glyph.png'),
    );
    _cache = m;
    return m;
  }();
}

const markGreen = Color(0xFF22C55E);
const _markBlue = Color(0xFF06B6D4);
const _markRed = Color(0xFFEF4444);

/// Ink colour of the logo for a theme brightness.
Color markInk(Brightness b) =>
    b == Brightness.dark ? const Color(0xFFB8C8FF) : const Color(0xFF3B3FD0);

/// Paints the logo. [t] runs 0 to 1: the printer pops in, the page slides out of the slot, the
/// word rolls up into the label and the light blinks. At 1 the logo is complete.
class MarkPainter extends CustomPainter {
  MarkPainter(this.images, this.ink, {this.t = 1});

  final MarkImages images;
  final Color ink;
  final double t;

  static double _ease(double x) {
    final v = x.clamp(0.0, 1.0);
    return v * v * (3 - 2 * v);
  }

  static final Path _tray = Path()
    ..moveTo(357, 634)
    ..lineTo(334, 780)
    ..quadraticBezierTo(328, 806, 360, 806)
    ..lineTo(664, 806)
    ..quadraticBezierTo(696, 806, 689, 780)
    ..lineTo(664, 634);

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 1024;
    final pop = 0.82 + 0.18 * _ease(t / 0.2);
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(scale * pop);
    canvas.translate(-512, -512);

    final tint = Paint()
      ..colorFilter = ColorFilter.mode(ink, BlendMode.srcIn)
      ..filterQuality = FilterQuality.high;
    final full = Rect.fromLTWH(0, 0, 1024, 1024);
    final src = Rect.fromLTWH(
      0,
      0,
      images.body.width.toDouble(),
      images.body.height.toDouble(),
    );
    canvas.drawImageRect(images.body, src, full, tint);

    // Page tray slides down out of the slot.
    final slide = _ease((t - 0.15) / 0.45);
    canvas.save();
    canvas.clipRect(const Rect.fromLTRB(0, 631, 1024, 1024));
    canvas.translate(0, (1 - slide) * -210);
    final pen = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 16
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(_tray, pen);
    canvas.drawLine(const Offset(419, 684), const Offset(604, 684), pen);
    canvas.drawLine(const Offset(412, 734), const Offset(612, 734), pen);
    canvas.restore();

    // The word rolls up into the label and stays inside it.
    final p = _ease((t - 0.62) / 0.3);
    const box = Rect.fromLTRB(356, 486, 744, 582);
    canvas.save();
    canvas.clipRect(box);
    canvas.translate(0, (1 - p) * box.height);
    canvas.drawImageRect(images.text, src, full, tint);
    canvas.restore();

    // Light: blinks green, blue, red while the logo builds, then stays green.
    final u = ((t - 0.05) / 0.8).clamp(0.0, 1.0);
    final on = u >= 1 || math.sin(u * 2 * math.pi * 7) > 0;
    if (t > 0.05 && on) {
      // Each blink changes colour: green, blue, red, then green again and stays.
      final blink = (u * 7).floor() % 3;
      final dot = u >= 1 ? markGreen : const [markGreen, _markBlue, _markRed][blink];
      canvas.drawCircle(const Offset(288, 520), 15, Paint()..color = dot);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(MarkPainter old) =>
      old.t != t || old.ink != ink || old.images != images;
}

/// The finished logo, in the colour that suits the current theme.
class ScanFamMark extends StatelessWidget {
  const ScanFamMark({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    final ink = markInk(Theme.of(context).brightness);
    final cached = MarkImages.cached;
    if (cached != null) {
      return CustomPaint(size: Size.square(size), painter: MarkPainter(cached, ink));
    }
    return FutureBuilder<MarkImages>(
      future: MarkImages.load(),
      builder: (_, snap) => SizedBox(
        width: size,
        height: size,
        child: snap.hasData
            ? CustomPaint(painter: MarkPainter(snap.data!, ink))
            : null,
      ),
    );
  }
}

/// A bold, tightly framed printer for small sizes (header, lists) where the full logo is too thin.
class GlyphPainter extends CustomPainter {
  GlyphPainter(this.images, this.ink);

  final MarkImages images;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final src = Rect.fromLTWH(
      0,
      0,
      images.glyph.width.toDouble(),
      images.glyph.height.toDouble(),
    );
    canvas.drawImageRect(
      images.glyph,
      src,
      Offset.zero & size,
      Paint()
        ..colorFilter = ColorFilter.mode(ink, BlendMode.srcIn)
        ..filterQuality = FilterQuality.high,
    );
    canvas.drawCircle(
      Offset(size.width * 0.18723, size.height * 0.51533),
      size.width * 13.6 / 1024,
      Paint()..color = markGreen,
    );
  }

  @override
  bool shouldRepaint(GlyphPainter old) => old.ink != ink || old.images != images;
}

/// The small bold logo, in the colour that suits the current theme.
class ScanFamGlyph extends StatelessWidget {
  const ScanFamGlyph({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    final ink = markInk(Theme.of(context).brightness);
    return FutureBuilder<MarkImages>(
      future: MarkImages.load(),
      initialData: MarkImages.cached,
      builder: (_, snap) => SizedBox(
        width: size,
        height: size,
        child: snap.hasData
            ? CustomPaint(painter: GlyphPainter(snap.data!, ink))
            : null,
      ),
    );
  }
}
