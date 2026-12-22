import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../onboarding.dart' show themeKey;
import 'scanfam_mark.dart';

/// Start screen: the ScanFam logo builds itself. It follows the saved theme (system, light or
/// dark; dark if nothing is saved). With reduced motion the finished logo shows at once.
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
        _ => Brightness.dark,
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
      final sysDark =
          ui.PlatformDispatcher.instance.platformBrightness == Brightness.dark;
      return Scaffold(
        backgroundColor: sysDark
            ? const Color(0xFF0A1330)
            : const Color(0xFFF4F6FF),
      );
    }
    _maybeStart();
    final side = MediaQuery.sizeOf(context).shortestSide * 0.8;
    final bg = mode == Brightness.dark
        ? const Color(0xFF0A1330)
        : const Color(0xFFF4F6FF);
    return Scaffold(
      backgroundColor: bg,
      body: Center(
        child: AnimatedBuilder(
          animation: _ctrl,
          builder: (_, _) => CustomPaint(
            size: Size.square(side),
            painter: MarkPainter(images, markInk(mode), t: _ctrl.value),
          ),
        ),
      ),
    );
  }
}
