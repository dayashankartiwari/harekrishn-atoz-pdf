import 'package:material_ui/material_ui.dart';

const splashNavy = Color(0xFF00092F);
const _neon = Color(0xFF4FC3FF);

/// Start screen: a neon printer prints the ScanFam logo page. The page slides out of the slot
/// and settles in the middle. With reduced motion the finished picture shows at once.
class PrinterSplash extends StatefulWidget {
  const PrinterSplash({super.key});

  @override
  State<PrinterSplash> createState() => _PrinterSplashState();
}

class _PrinterSplashState extends State<PrinterSplash>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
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
    final size = MediaQuery.sizeOf(context);
    final short = size.shortestSide;
    final printerW = short * 0.82;
    final printerH = short * 0.30;
    final pageW = short * 0.62;
    final pageH = pageW; // the logo is square

    return Scaffold(
      backgroundColor: splashNavy,
      body: Center(
        child: AnimatedBuilder(
          animation: _ctrl,
          builder: (context, _) {
            // 0 to 0.8: the page slides out. 0.8 to 1: it settles with a small bounce.
            final slide = Curves.easeInOut.transform(
              (_ctrl.value / 0.8).clamp(0.0, 1.0),
            );
            final settle = ((_ctrl.value - 0.8) / 0.2).clamp(0.0, 1.0);
            final bounce = (1 - settle) * 0;
            final shake = _ctrl.value < 0.8
                ? ((_ctrl.value * 40).floor().isEven ? 1.2 : -1.2)
                : 0.0;
            final dy = -pageH * (1 - slide) + bounce;
            final glow = 0.35 + 0.3 * Curves.easeOut.transform(settle);
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: printerW,
                  height: printerH,
                  child: CustomPaint(painter: _PrinterPainter(glow: glow)),
                ),
                // Only the part below the slot is visible, so the page appears to come out of it.
                ClipRect(
                  child: SizedBox(
                    width: pageW + 40,
                    height: pageH + 8,
                    child: Transform.translate(
                      offset: Offset(shake, dy),
                      child: Align(
                        alignment: Alignment.topCenter,
                        child: Container(
                          width: pageW,
                          height: pageH,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: [
                              BoxShadow(
                                color: _neon.withValues(alpha: glow),
                                blurRadius: 26,
                              ),
                            ],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(16),
                            child: Image.asset(
                              'assets/brand/scanfam_logo.png',
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                      ),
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

class _PrinterPainter extends CustomPainter {
  _PrinterPainter({required this.glow});

  final double glow;

  @override
  void paint(Canvas canvas, Size size) {
    final body = RRect.fromRectAndRadius(
      Rect.fromLTWH(3, size.height * 0.18, size.width - 6, size.height * 0.82),
      Radius.circular(size.height * 0.2),
    );
    final glowPaint = Paint()
      ..color = _neon.withValues(alpha: glow)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 12
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12);
    final line = Paint()
      ..color = const Color(0xFFBFE8FF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    canvas.drawRRect(body, glowPaint);
    canvas.drawRRect(body, line);

    // Paper feeder on top.
    final feed = Rect.fromLTWH(
      size.width * 0.22,
      0,
      size.width * 0.56,
      size.height * 0.3,
    );
    final feedPath = Path()
      ..moveTo(feed.left, feed.bottom)
      ..lineTo(feed.left, feed.top + 8)
      ..quadraticBezierTo(feed.left, feed.top, feed.left + 8, feed.top)
      ..lineTo(feed.right - 8, feed.top)
      ..quadraticBezierTo(feed.right, feed.top, feed.right, feed.top + 8)
      ..lineTo(feed.right, feed.bottom);
    canvas.drawPath(feedPath, glowPaint..strokeWidth = 8);
    canvas.drawPath(feedPath, line);

    // Status light and the output slot.
    canvas.drawCircle(
      Offset(size.width * 0.12, size.height * 0.45),
      size.height * 0.06,
      line,
    );
    final slotY = size.height - 4;
    final slot = Paint()
      ..color = const Color(0xFFBFE8FF)
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(size.width * 0.16, slotY),
      Offset(size.width * 0.84, slotY),
      slot,
    );
  }

  @override
  bool shouldRepaint(_PrinterPainter old) => old.glow != glow;
}
