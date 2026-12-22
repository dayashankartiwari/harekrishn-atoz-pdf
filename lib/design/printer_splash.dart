import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n.dart';
import '../onboarding.dart' show themeKey;
import '../ui.dart' show GlassBackground;
import 'scanfam_mark.dart';

/// Start screen: the ScanFam logo builds itself. It follows the saved theme (system, light or
/// dark; light if nothing is saved). With reduced motion the finished logo shows at once.
class PrinterSplash extends StatefulWidget {
  const PrinterSplash({super.key});

  @override
  State<PrinterSplash> createState() => _PrinterSplashState();
}

class _PrinterSplashState extends State<PrinterSplash>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 4600),
  );
  MarkImages? _images;
  Brightness? _mode;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    MarkImages.load().then((m) {
      if (mounted) setState(() => _images = m);
    });
    SharedPreferences.getInstance().then((p) {
      final saved = p.getString(themeKey);
      final system = ui.PlatformDispatcher.instance.platformBrightness;
      final b = switch (saved) {
        'light' => Brightness.light,
        'system' => system,
        'dark' => Brightness.dark,
        _ => Brightness.light,
      };
      if (mounted) setState(() => _mode = b);
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _maybeStart() {
    if (_started || _images == null || _mode == null) return;
    _started = true;
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _ctrl.value = 1;
    } else {
      _ctrl.forward();
    }
  }

  @override
  Widget build(BuildContext context) {
    final mode = _mode;
    final images = _images;
    if (mode == null || images == null) {
      final sysDark = ui.PlatformDispatcher.instance.platformBrightness == Brightness.dark;
      return Theme(
        data: ThemeData(brightness: sysDark ? Brightness.dark : Brightness.light),
        child: const GlassBackground(child: SizedBox.expand()),
      );
    }
    _maybeStart();
    final side = MediaQuery.sizeOf(context).shortestSide * 0.8;
    final dark = mode == Brightness.dark;
    final nameColor = dark ? const Color(0xFFF4F7FF) : const Color(0xFF1B2A4E);
    final tagColor = dark ? const Color(0xFFB8C8FF) : const Color(0xFF2F3E66);
    double ease(double x) {
      final v = x.clamp(0.0, 1.0);
      return v * v * (3 - 2 * v);
    }

    return Theme(
      data: ThemeData(brightness: mode),
      child: GlassBackground(
        child: Center(
          child: AnimatedBuilder(
            animation: _ctrl,
            builder: (_, _) {
              // Timeline in seconds: the logo runs 0.3 to 3.1, then the name and the tagline fade in.
              final time = _ctrl.value * 4.6;
              final logoT = ((time - 0.3) / 2.8).clamp(0.0, 1.0);
              final a = ease((time - 2.6) / 0.6);
              final b = ease((time - 3.0) / 0.6);
              return SizedBox(
                width: math.max(side, MediaQuery.sizeOf(context).width),
                height: side + side * 0.4,
                child: Stack(
                  alignment: Alignment.topCenter,
                  children: [
                    Positioned(
                      top: 0,
                      child: CustomPaint(
                        size: Size.square(side),
                        painter: MarkPainter(images, markInk(mode), t: logoT),
                      ),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      top: side * 0.865,
                      child: Opacity(
                        opacity: a,
                        child: Transform.translate(
                          offset: Offset(0, (1 - a) * 14),
                          child: Text(
                            'ScanFam',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 40,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -1,
                              color: nameColor,
              decoration: TextDecoration.none,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      top: side * 0.865 + 58,
                      child: Opacity(
                        opacity: b,
                        child: Text(
                          t('splashTag'),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: tagColor,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
