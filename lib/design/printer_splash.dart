
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// Start screen: a black flatbed scanner on white. It fades in, the lid lifts, a page appears on
/// the glass and a scan line sweeps over it. With reduced motion the finished picture shows at once.
class PrinterSplash extends StatefulWidget {
  const PrinterSplash({super.key});

  @override
  State<PrinterSplash> createState() => _ScannerSplashState();
}

class _ScannerSplashState extends State<PrinterSplash>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2800),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _ctrl.value = 1;
    } else {
      _ctrl.forward();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).shortestSide * 0.56;
    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: AnimatedBuilder(
          animation: _ctrl,
          builder: (_, _) {
            final name = ((_ctrl.value - 0.62) / 0.2).clamp(0.0, 1.0);
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: w,
                  height: w * 220 / 260,
                  child: CustomPaint(painter: _ScannerPainter(_ctrl.value)),
                ),
                const SizedBox(height: 22),
                Opacity(
                  opacity: name,
                  child: Text(
                    appBrandWorkingName,
                    style: const TextStyle(
                      color: Colors.black,
                      fontSize: 30,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.5,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ScannerPainter extends CustomPainter {
  _ScannerPainter(this.u);

  final double u;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 260, size.height / 220);
    final fade = (u / 0.15).clamp(0.0, 1.0);
    final lift = Curves.easeInOut.transform(((u - 0.2) / 0.2).clamp(0.0, 1.0));
    final docA = ((u - 0.42) / 0.12).clamp(0.0, 1.0);
    final scan = ((u - 0.5) / 0.35).clamp(0.0, 1.0);
    canvas.saveLayer(
      const Rect.fromLTWH(0, 0, 260, 220),
      Paint()..color = Colors.white.withValues(alpha: fade),
    );
    final black = Paint()..color = Colors.black;
    final white = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Base of the scanner.
    final base = Path()
      ..moveTo(40, 100)
      ..lineTo(220, 100)
      ..lineTo(232, 190)
      ..quadraticBezierTo(233, 204, 218, 204)
      ..lineTo(42, 204)
      ..quadraticBezierTo(27, 204, 28, 190)
      ..close();
    canvas.drawPath(base, black);
    // White edge near the bottom and the status dot.
    canvas.drawLine(const Offset(36, 188), const Offset(224, 188), white..strokeWidth = 3);
    // The green status light blinks while the scanner starts, then stays on.
    final lit = u >= 0.9 || math.sin(u * 2 * math.pi * 6) > 0;
    canvas.drawCircle(
      const Offset(212, 197),
      3.8,
      Paint()..color = const Color(0xFF22C55E).withValues(alpha: lit ? 1 : 0.15),
    );

    // Glass, seen when the lid is up.
    if (lift > 0) {
      final glass = Path()
        ..moveTo(54, 112)
        ..lineTo(206, 112)
        ..lineTo(216, 176)
        ..lineTo(44, 176)
        ..close();
      canvas.drawPath(
        glass,
        white
          ..strokeWidth = 4
          ..color = Colors.white.withValues(alpha: lift),
      );
      // The page on the glass.
      if (docA > 0) {
        canvas.save();
        canvas.clipPath(glass);
        final page = RRect.fromRectAndRadius(
          const Rect.fromLTWH(62, 118, 136, 54),
          const Radius.circular(3),
        );
        canvas.drawRRect(
          page,
          Paint()..color = const Color(0xFFEDEDED).withValues(alpha: docA),
        );
        final bar = Paint()..color = Colors.black.withValues(alpha: 0.75 * docA);
        for (var i = 0; i < 4; i++) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(72, 126 + i * 10.0, i == 3 ? 60 : 116, 4),
              const Radius.circular(2),
            ),
            bar,
          );
        }
        // Scan line with a soft trail.
        if (scan > 0 && scan < 1) {
          final y = 118 + 54 * scan;
          canvas.drawRect(
            Rect.fromLTWH(62, 118, 136, y - 118),
            Paint()..color = Colors.black.withValues(alpha: 0.10),
          );
          canvas.drawRect(Rect.fromLTWH(58, y - 1.5, 144, 3), Paint()..color = Colors.black);
        }
        canvas.restore();
      }
    }

    // Lid: closed it covers the base, open it lifts into a flat visor.
    final top = 100 - 48 * lift;
    final height = 80 - 46 * lift;
    final topHalf = 78 + 8 * lift;
    final botHalf = 96 + 16 * lift;
    final lid = Path()
      ..moveTo(130 - topHalf, top)
      ..lineTo(130 + topHalf, top)
      ..lineTo(130 + botHalf, top + height)
      ..lineTo(130 - botHalf, top + height)
      ..close();
    canvas.drawPath(lid, black);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ScannerPainter old) => old.u != u;
}
