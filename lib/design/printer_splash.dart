import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Start screen: the ScanFam logo itself. The printer fades in, its light blinks green and the
/// page slides out of the slot. With reduced motion the finished logo shows at once.
class PrinterSplash extends StatefulWidget {
  const PrinterSplash({super.key});

  @override
  State<PrinterSplash> createState() => _PrinterSplashState();
}

class _PrinterSplashState extends State<PrinterSplash>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2800),
  );
  ui.Image? _logo;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    rootBundle.load('assets/brand/scanfam_logo.png').then((d) async {
      final img = await decodeImageFromList(d.buffer.asUint8List());
      if (mounted) setState(() => _logo = img);
    });
  }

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
    _logo?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final side = MediaQuery.sizeOf(context).shortestSide * 0.8;
    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: _logo == null
            ? const SizedBox.shrink()
            : AnimatedBuilder(
                animation: _ctrl,
                builder: (_, _) => SizedBox(
                  width: side,
                  height: side,
                  child: CustomPaint(
                    painter: _LogoPainter(_logo!, _ctrl.value),
                  ),
                ),
              ),
      ),
    );
  }
}

/// Draws the logo picture in layers: the printer, the page that slides out of the slot, and a
/// green light that blinks and then stays on.
class _LogoPainter extends CustomPainter {
  _LogoPainter(this.logo, this.t);

  final ui.Image logo;
  final double t;

  // Page area under the slot, in logo picture pixels (the logo is 1024 x 1024).
  static const _paper = Rect.fromLTRB(340, 632, 686, 830);
  static const _light = Offset(288, 520);

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 1024;
    canvas.save();
    canvas.scale(k);
    final fade = Curves.easeOut.transform((t / 0.25).clamp(0.0, 1.0));
    final slide = Curves.easeInOutCubic.transform(
      ((t - 0.25) / 0.45).clamp(0.0, 1.0),
    );
    final full = logo.width.toDouble();
    final src = Rect.fromLTWH(0, 0, full, logo.height.toDouble());
    final dst = Rect.fromLTWH(0, 0, 1024, 1024);
    final tint = Paint()..color = Colors.white.withValues(alpha: fade);

    // Printer with the picture's own page removed.
    canvas.saveLayer(dst, tint);
    canvas.drawImageRect(
      logo,
      src,
      dst,
      Paint()..filterQuality = FilterQuality.high,
    );
    canvas.drawRect(_paper, Paint()..color = Colors.white);
    canvas.restore();

    // The page, sliding out of the slot.
    final rise = (1 - slide) * _paper.height;
    canvas.save();
    canvas.clipRect(_paper);
    canvas.translate(0, -rise);
    canvas.drawImageRect(
      logo,
      Rect.fromLTWH(
        _paper.left * full / 1024,
        _paper.top * full / 1024,
        _paper.width * full / 1024,
        _paper.height * full / 1024,
      ),
      _paper,
      Paint()..filterQuality = FilterQuality.high,
    );
    canvas.restore();

    // Green light: blinks while the page comes out, then stays on.
    final u = ((t - 0.05) / 0.7).clamp(0.0, 1.0);
    final on = u >= 1 || math.sin(u * 2 * math.pi * 6) > 0;
    if (fade > 0.5 && on) {
      canvas.drawCircle(_light, 15, Paint()..color = const Color(0xFF22C55E));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LogoPainter old) => old.t != t || old.logo != logo;
}
