import 'package:material_ui/material_ui.dart';

/// Original folded-corner PDF document emblem (~84dp) matching the deep graphite launch theme.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 84});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _BrandMarkPainter(),
      ),
    );
  }
}

class _BrandMarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final left = w * 0.16;
    final right = w * 0.84;
    final top = h * 0.10;
    final bottom = h * 0.90;
    final fold = w * 0.22;
    final r = w * 0.08;

    final docPath = Path()
      ..moveTo(left + r, top)
      ..lineTo(right - fold, top)
      ..lineTo(right, top + fold)
      ..lineTo(right, bottom - r)
      ..quadraticBezierTo(right, bottom, right - r, bottom)
      ..lineTo(left + r, bottom)
      ..quadraticBezierTo(left, bottom, left, bottom - r)
      ..lineTo(left, top + r)
      ..quadraticBezierTo(left, top, left + r, top)
      ..close();

    canvas.drawPath(docPath, Paint()..color = const Color(0xFF1F2736));
    canvas.drawPath(
      docPath,
      Paint()
        ..color = const Color(0xFF86B5FF).withValues(alpha: 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );

    final foldPath = Path()
      ..moveTo(right - fold, top)
      ..lineTo(right - fold, top + fold - r * 0.4)
      ..quadraticBezierTo(
        right - fold,
        top + fold,
        right - fold + r * 0.4,
        top + fold,
      )
      ..lineTo(right, top + fold)
      ..close();
    canvas.drawPath(foldPath, Paint()..color = const Color(0xFF86B5FF).withValues(alpha: 0.28));

    // Accent pill badge with "PDF"
    final badgeRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.27, h * 0.46, w * 0.46, h * 0.22),
      Radius.circular(w * 0.05),
    );
    canvas.drawRRect(badgeRect, Paint()..color = const Color(0xFF86B5FF));

    final tp = TextPainter(
      text: TextSpan(
        text: 'PDF',
        style: TextStyle(
          color: const Color(0xFF10213A),
          fontSize: w * 0.145,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.8,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(
      canvas,
      Offset((w - tp.width) / 2, h * 0.57 - tp.height / 2),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
