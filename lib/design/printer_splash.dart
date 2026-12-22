import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n.dart';
import '../onboarding.dart' show themeKey;
import '../ui.dart' show GlassBackground;
import 'scanfam_mark.dart';

import 'tokens.dart' show reducedEffects, reducedEffectsKey;

/// Start screen: the ScanFam logo builds itself. It follows the saved theme (system, light or
/// dark; light if nothing is saved). With reduced motion or Reduced Effects the finished logo
/// shows at once and completes immediately.
class PrinterSplash extends StatefulWidget {
  const PrinterSplash({super.key, this.onComplete});

  /// Called once the animation completes (or immediately when reduced motion /
  /// Reduced Effects is enabled, or if asset loading fails).
  final VoidCallback? onComplete;

  @override
  State<PrinterSplash> createState() => _PrinterSplashState();
}

class _PrinterSplashState extends State<PrinterSplash>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 4600),
    animationBehavior: AnimationBehavior.preserve,
  );
  MarkImages? _images;
  Brightness? _mode;
  bool _reducedPref = false;
  bool _started = false;
  bool _notified = false;
  bool _assetFailed = false;
  bool _loggedFirstFrame = false;
  bool _holdingStatic = false;
  int _animTicks = 0;
  int _animStartMs = 0;
  String _lastDiag = '';
  Timer? _staticHoldTimer;

  void _recordDiag(String diag) {
    _lastDiag = diag;
    debugPrint(diag);
    // Persist latest non-personal splash diagnostic so physical iOS issues
    // can be inspected read-only without a live debugger attached.
    SharedPreferences.getInstance()
        .then((p) => p.setString('last_splash_diag', diag))
        .catchError((_) => false);
  }

  void _notifyDone(String reason) {
    if (_notified) return;
    _notified = true;
    final elapsed = _animStartMs > 0
        ? DateTime.now().millisecondsSinceEpoch - _animStartMs
        : -1;
    final msg = '[SPLASH] anim_complete reason=$reason elapsedMs=$elapsed '
        'ticks=$_animTicks holdingStatic=$_holdingStatic '
        't=${DateTime.now().millisecondsSinceEpoch} | $_lastDiag';
    _recordDiag(msg);
    widget.onComplete?.call();
  }

  @override
  void initState() {
    super.initState();
    debugPrint('[SPLASH] printer_init t=${DateTime.now().millisecondsSinceEpoch}');
    _ctrl.addListener(() {
      if (!_holdingStatic) _animTicks++;
    });
    _ctrl.addStatusListener((status) {
      if (status == AnimationStatus.completed && !_holdingStatic) {
        _notifyDone('animation_completed');
      }
    });
    _images = MarkImages.cached;
    if (_images != null) {
      debugPrint('[SPLASH] assets_ready cached=true t=${DateTime.now().millisecondsSinceEpoch}');
    } else {
      MarkImages.load().then((m) {
        debugPrint('[SPLASH] assets_ready cached=false t=${DateTime.now().millisecondsSinceEpoch}');
        if (mounted) setState(() => _images = m);
      }).catchError((Object e) {
        debugPrint('[SPLASH] asset_error=$e t=${DateTime.now().millisecondsSinceEpoch}');
        if (mounted) setState(() => _assetFailed = true);
        _staticHoldTimer?.cancel();
        _staticHoldTimer = Timer(
          const Duration(milliseconds: 300),
          () => _notifyDone('asset_error'),
        );
      });
    }
    SharedPreferences.getInstance().then((p) {
      final saved = p.getString(themeKey);
      final system = ui.PlatformDispatcher.instance.platformBrightness;
      final b = switch (saved) {
        'light' => Brightness.light,
        'system' => system,
        'dark' => Brightness.dark,
        _ => Brightness.light,
      };
      final red = p.getBool(reducedEffectsKey) ?? reducedEffects.value;
      debugPrint(
        '[SPLASH] prefs_loaded mode=${b.name} savedTheme=${saved ?? "none"} '
        'reducedEffects=$red t=${DateTime.now().millisecondsSinceEpoch}',
      );
      if (mounted) {
        setState(() {
          _mode = b;
          _reducedPref = red;
        });
      }
    }).catchError((Object e) {
      debugPrint('[SPLASH] prefs_error=$e t=${DateTime.now().millisecondsSinceEpoch}');
      if (mounted) {
        setState(() {
          _mode = ui.PlatformDispatcher.instance.platformBrightness;
          _reducedPref = reducedEffects.value;
        });
      }
    });
  }

  @override
  void dispose() {
    _staticHoldTimer?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  void _maybeStart() {
    if (_started || _images == null || _mode == null) return;
    _started = true;
    final sysReduce = ui.PlatformDispatcher.instance.accessibilityFeatures.reduceMotion;
    final mediaDisable = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final skipAnim = sysReduce || mediaDisable || _reducedPref;
    final staticReason = skipAnim
        ? [
            if (sysReduce) 'sysReduce',
            if (mediaDisable) 'mediaDisable',
            if (_reducedPref) 'reducedPref',
          ].join('+')
        : 'none';
    _animStartMs = DateTime.now().millisecondsSinceEpoch;
    _recordDiag(
      '[SPLASH] anim_start skipAnim=$skipAnim staticReason=$staticReason '
      'sysReduce=$sysReduce mediaDisable=$mediaDisable '
      'reducedEffects=$_reducedPref t=$_animStartMs',
    );
    if (skipAnim) {
      _holdingStatic = true;
      _ctrl.value = 1;
      // Show a legible static ScanFam brand screen instead of skipping branding.
      _staticHoldTimer?.cancel();
      _staticHoldTimer = Timer(
        const Duration(milliseconds: 1200),
        () => _notifyDone('reduced_motion_hold:$staticReason'),
      );
    } else {
      _holdingStatic = false;
      _animTicks = 0;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _notified) return;
        _ctrl.forward(from: 0);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final mode = _mode;
    final images = _images;
    if (_assetFailed) {
      final sysDark = ui.PlatformDispatcher.instance.platformBrightness == Brightness.dark;
      return Theme(
        data: ThemeData(brightness: sysDark ? Brightness.dark : Brightness.light),
        child: const GlassBackground(child: SizedBox.expand()),
      );
    }
    if (mode == null || images == null) {
      final sysDark = ui.PlatformDispatcher.instance.platformBrightness == Brightness.dark;
      return Theme(
        data: ThemeData(brightness: sysDark ? Brightness.dark : Brightness.light),
        child: const GlassBackground(child: SizedBox.expand()),
      );
    }
    if (!_loggedFirstFrame) {
      _loggedFirstFrame = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        debugPrint('[SPLASH] first_splash_frame t=${DateTime.now().millisecondsSinceEpoch}');
      });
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
