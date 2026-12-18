import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'design/brand_mark.dart';
import 'l10n.dart';
import 'library_page.dart';
import 'onboarding.dart' show LanguageList, welcomedKey;

const _bgTop = Color(0xFF030B24);
const _bgBottom = Color(0xFF0B4A8F);
const _cyan = Color(0xFF19B5FF);
const _blue = Color(0xFF2563EB);

/// Shows the welcome tour on the first start, then the app.
class FirstRunGate extends StatefulWidget {
  const FirstRunGate({super.key, required this.prefs, this.initialAction});

  final SharedPreferences prefs;
  final String? initialAction;

  @override
  State<FirstRunGate> createState() => _FirstRunGateState();
}

class _FirstRunGateState extends State<FirstRunGate> {
  late bool _tour = widget.prefs.getBool(welcomedKey) != true;

  @override
  Widget build(BuildContext context) {
    if (!_tour) return LibraryPage(initialAction: widget.initialAction);
    return WelcomeTour(
      onDone: () async {
        await widget.prefs.setBool(welcomedKey, true);
        if (mounted) setState(() => _tour = false);
      },
    );
  }
}

/// Four slides, each with a small animated demo: welcome, scan, edit, export.
class WelcomeTour extends StatefulWidget {
  const WelcomeTour({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  State<WelcomeTour> createState() => _WelcomeTourState();
}

class _WelcomeTourState extends State<WelcomeTour> {
  final _pages = PageController();
  int _index = 0;
  static const _count = 4;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _next() {
    if (_index == _count - 1) {
      widget.onDone();
    } else {
      _pages.nextPage(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOut,
      );
    }
  }

  void _pickLanguage() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: LanguageList(onPicked: () => Navigator.pop(ctx)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final titles = [
      t('welcomeHeadline'),
      t('tour2Title'),
      t('tour3Title'),
      t('tour4Title'),
    ];
    final subs = [t('w1s'), t('tour2Sub'), t('tour3Sub'), t('tour4Sub')];
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [_bgTop, _bgBottom],
            stops: [0.35, 1],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
                  child: TextButton.icon(
                    onPressed: _pickLanguage,
                    icon: const Icon(Icons.translate_rounded, size: 18, color: Colors.white70),
                    label: Text(
                      langs[appLang.value] ?? 'English',
                      style: const TextStyle(color: Colors.white70),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: PageView(
                  controller: _pages,
                  onPageChanged: (i) => setState(() => _index = i),
                  children: const [
                    _WelcomeDemo(),
                    _Phone(child: _ScanDemo()),
                    _Phone(child: _EditDemo()),
                    _Phone(child: _ExportDemo()),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Column(
                  children: [
                    Text(
                      titles[_index],
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 26,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      subs[_index],
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white70, fontSize: 15, height: 1.35),
                    ),
                    const SizedBox(height: 22),
                    SizedBox(
                      width: double.infinity,
                      height: 56,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(colors: [_cyan, _blue]),
                          borderRadius: BorderRadius.circular(28),
                        ),
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(28),
                            onTap: _next,
                            child: Row(
                              children: [
                                const SizedBox(width: 24),
                                const Spacer(),
                                Text(
                                  _index == _count - 1 ? t('tourStart') : t('tourContinue'),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const Spacer(),
                                const Icon(Icons.chevron_right_rounded, color: Colors.white, size: 28),
                                const SizedBox(width: 18),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (var i = 0; i < _count; i++)
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            margin: const EdgeInsets.symmetric(horizontal: 4),
                            width: i == _index ? 9 : 6,
                            height: i == _index ? 9 : 6,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: i == _index ? Colors.white : Colors.white30,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WelcomeDemo extends StatelessWidget {
  const _WelcomeDemo();

  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        boxShadow: [BoxShadow(color: _cyan.withValues(alpha: 0.35), blurRadius: 50)],
      ),
      child: const BrandMark(size: 220, framed: true),
    ),
  );
}

/// A phone outline with a white screen. The demo is drawn inside it.
class _Phone extends StatelessWidget {
  const _Phone({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final phoneW = math.min(w * 0.62, 280.0);
    return Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsets.only(top: 8),
        child: SizedBox(
          width: phoneW,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: const BorderRadius.vertical(top: Radius.circular(36)),
              border: Border.all(color: Colors.white.withValues(alpha: 0.4), width: 3),
              boxShadow: [BoxShadow(color: _cyan.withValues(alpha: 0.3), blurRadius: 40)],
            ),
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(top: Radius.circular(33)),
              child: Stack(
                children: [
                  Positioned.fill(child: child),
                  Align(
                    alignment: Alignment.topCenter,
                    child: Container(
                      margin: const EdgeInsets.only(top: 10),
                      width: phoneW * 0.34,
                      height: 14,
                      decoration: BoxDecoration(
                        color: const Color(0xFFE3E7F0),
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                  // The bottom of the phone fades into the background.
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: Container(
                      height: 110,
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0x000B4A8F), _bgBottom],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Repeats an animation. With reduced motion it shows the finished picture.
mixin _Loop<T extends StatefulWidget> on State<T>, SingleTickerProviderStateMixin<T> {
  Duration get loopTime;
  late final AnimationController ctrl = AnimationController(vsync: this, duration: loopTime);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      ctrl.value = 0.9;
    } else if (!ctrl.isAnimating) {
      ctrl.repeat();
    }
  }

  @override
  void dispose() {
    ctrl.dispose();
    super.dispose();
  }
}

// Shared drawing.

void _paintCleanDoc(Canvas c, Rect r, {double ink = 1}) {
  c.drawRect(r, Paint()..color = Colors.white);
  final w = r.width, h = r.height;
  final blue = Paint()..color = const Color(0xFF1F6FD1);
  final grey = Paint()..color = const Color(0xFF3B4254).withValues(alpha: 0.75 * ink);
  final light = Paint()..color = const Color(0xFF9AA3B5).withValues(alpha: ink);
  // Logo and header.
  c.drawRect(Rect.fromLTWH(r.left + w * 0.08, r.top + h * 0.07, w * 0.07, w * 0.07), blue);
  c.drawRect(
    Rect.fromLTWH(r.left + w * 0.11, r.top + h * 0.085, w * 0.07, w * 0.07),
    Paint()..color = const Color(0xFF58A6FF),
  );
  c.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromLTWH(r.left + w * 0.22, r.top + h * 0.09, w * 0.22, h * 0.012),
      const Radius.circular(3),
    ),
    grey,
  );
  c.drawPath(
    Path()
      ..moveTo(r.right, r.top)
      ..lineTo(r.right - w * 0.25, r.top)
      ..quadraticBezierTo(r.right - w * 0.2, r.top + h * 0.035, r.right - w * 0.05, r.top + h * 0.03)
      ..lineTo(r.right, r.top + h * 0.03)
      ..close(),
    blue,
  );
  // Address lines.
  for (var i = 0; i < 4; i++) {
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(r.left + w * 0.08, r.top + h * (0.2 + i * 0.022), w * (i == 0 ? 0.2 : 0.4 - i * 0.04), h * 0.008),
        const Radius.circular(2),
      ),
      light,
    );
  }
  // Paragraphs.
  for (var p = 0; p < 3; p++) {
    for (var i = 0; i < 4; i++) {
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            r.left + w * 0.08,
            r.top + h * (0.38 + p * 0.15 + i * 0.026),
            w * (i == 3 ? 0.5 : 0.84),
            h * 0.009,
          ),
          const Radius.circular(2),
        ),
        light,
      );
    }
  }
  // Name and footer.
  c.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromLTWH(r.right - w * 0.42, r.top + h * 0.84, w * 0.3, h * 0.011),
      const Radius.circular(2),
    ),
    grey,
  );
  c.drawPath(
    Path()
      ..moveTo(r.left, r.bottom)
      ..lineTo(r.left, r.bottom - h * 0.07)
      ..quadraticBezierTo(r.left + w * 0.05, r.bottom - h * 0.1, r.left + w * 0.2, r.bottom - h * 0.09)
      ..lineTo(r.left + w * 0.6, r.bottom - h * 0.09)
      ..lineTo(r.left + w * 0.6, r.bottom)
      ..close(),
    blue,
  );
}

void _paintPhotoOfDoc(Canvas c, Rect r) {
  // A wooden desk with a crumpled, slightly tilted page held in the picture.
  c.drawRect(
    r,
    Paint()
      ..shader = ui.Gradient.linear(
        r.topLeft,
        r.bottomRight,
        [const Color(0xFF5A3F2C), const Color(0xFF2B1D14)],
      ),
  );
  c.save();
  c.translate(r.center.dx, r.center.dy);
  c.rotate(-0.1);
  final page = Rect.fromCenter(center: Offset.zero, width: r.width * 0.86, height: r.height * 0.9);
  c.drawRect(page, Paint()..color = const Color(0xFFD9D7D0));
  c.clipRect(page);
  c.translate(-page.center.dx, -page.center.dy);
  c.translate(page.center.dx, page.center.dy);
  _paintCleanDoc(c, page, ink: 0.9);
  c.drawRect(page, Paint()..color = const Color(0xFF8A877E).withValues(alpha: 0.35));
  // Creases.
  final crease = Paint()
    ..strokeWidth = 1.4
    ..color = Colors.white.withValues(alpha: 0.35);
  final shade = Paint()
    ..strokeWidth = 1.4
    ..color = Colors.black.withValues(alpha: 0.2);
  for (var i = 0; i < 9; i++) {
    final x = page.left + page.width * (i + 0.5) / 9;
    c.drawLine(Offset(x, page.top), Offset(x + page.width * 0.06 * (i.isEven ? 1 : -1), page.bottom), i.isEven ? crease : shade);
  }
  c.restore();
}

class _ScanDemo extends StatefulWidget {
  const _ScanDemo();

  @override
  State<_ScanDemo> createState() => _ScanDemoState();
}

class _ScanDemoState extends State<_ScanDemo>
    with SingleTickerProviderStateMixin, _Loop<_ScanDemo> {
  @override
  Duration get loopTime => const Duration(milliseconds: 4800);

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: ctrl,
    builder: (_, _) => CustomPaint(painter: _ScanPainter(ctrl.value)),
  );
}

class _ScanPainter extends CustomPainter {
  _ScanPainter(this.u);

  final double u;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    _paintPhotoOfDoc(canvas, r);
    final p = Curves.easeInOut.transform(((u - 0.1) / 0.6).clamp(0.0, 1.0));
    final y = size.height * p;
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, size.width, y));
    _paintCleanDoc(canvas, r.deflate(size.width * 0.07));
    canvas.restore();
    if (p > 0 && p < 1) {
      canvas.drawRect(
        Rect.fromLTWH(0, y - 2, size.width, 4),
        Paint()
          ..color = _cyan
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
      canvas.drawRect(Rect.fromLTWH(0, y - 1, size.width, 2), Paint()..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(_ScanPainter old) => old.u != u;
}

class _EditDemo extends StatefulWidget {
  const _EditDemo();

  @override
  State<_EditDemo> createState() => _EditDemoState();
}

class _EditDemoState extends State<_EditDemo>
    with SingleTickerProviderStateMixin, _Loop<_EditDemo> {
  @override
  Duration get loopTime => const Duration(milliseconds: 6400);

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: ctrl,
    builder: (_, _) => CustomPaint(painter: _EditPainter(ctrl.value)),
  );
}

class _EditPainter extends CustomPainter {
  _EditPainter(this.u);

  final double u;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    _paintCleanDoc(canvas, r);
    // Typed text in a highlighted box.
    const full = 'Dear Mr. Smith';
    final typed = (((u - 0.08) / 0.32).clamp(0.0, 1.0) * full.length).floor();
    final box = RRect.fromRectAndRadius(
      Rect.fromLTWH(size.width * 0.07, size.height * 0.31, size.width * 0.4, size.height * 0.05),
      const Radius.circular(8),
    );
    canvas.drawRRect(box, Paint()..color = Colors.white);
    canvas.drawRRect(
      box,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = _cyan,
    );
    final tp = TextPainter(
      text: TextSpan(
        text: full.substring(0, typed),
        style: TextStyle(color: const Color(0xFF1B2133), fontSize: size.width * 0.052, fontWeight: FontWeight.w600),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(box.left + 8, box.top + (box.height - tp.height) / 2));
    // Signature drawn stroke by stroke.
    final sp = Curves.easeInOut.transform(((u - 0.5) / 0.35).clamp(0.0, 1.0));
    final w = size.width, h = size.height;
    final sig = Path()
      ..moveTo(w * 0.5, h * 0.8)
      ..cubicTo(w * 0.56, h * 0.72, w * 0.62, h * 0.74, w * 0.58, h * 0.79)
      ..cubicTo(w * 0.55, h * 0.83, w * 0.66, h * 0.72, w * 0.72, h * 0.76)
      ..cubicTo(w * 0.78, h * 0.8, w * 0.8, h * 0.74, w * 0.86, h * 0.75)
      ..lineTo(w * 0.93, h * 0.755);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFF111827);
    for (final m in sig.computeMetrics()) {
      canvas.drawPath(m.extractPath(0, m.length * sp), paint);
    }
  }

  @override
  bool shouldRepaint(_EditPainter old) => old.u != u;
}

class _ExportDemo extends StatefulWidget {
  const _ExportDemo();

  @override
  State<_ExportDemo> createState() => _ExportDemoState();
}

class _ExportDemoState extends State<_ExportDemo>
    with SingleTickerProviderStateMixin, _Loop<_ExportDemo> {
  @override
  Duration get loopTime => const Duration(milliseconds: 6000);

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: ctrl,
    builder: (_, _) {
      final picked = (ctrl.value * 3).floor().clamp(0, 2);
      const labels = ['PDF', 'JPG', 'TXT'];
      return Stack(
        children: [
          Positioned.fill(child: CustomPaint(painter: _DocOnlyPainter())),
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            bottom: 0,
            child: Container(color: Colors.white.withValues(alpha: 0.55)),
          ),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
                  decoration: BoxDecoration(
                    color: _blue,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [BoxShadow(color: _blue.withValues(alpha: 0.4), blurRadius: 18)],
                  ),
                  child: Text(
                    labels[picked],
                    style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800),
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < 3; i++)
                      Container(
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                        decoration: BoxDecoration(
                          color: i == picked ? _cyan : const Color(0xFFE8ECF5),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Text(
                          labels[i],
                          style: TextStyle(
                            color: i == picked ? Colors.white : const Color(0xFF3B4254),
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                Icon(
                  Icons.ios_share_rounded,
                  size: 30,
                  color: Color.lerp(const Color(0xFF3B4254), _blue, (math.sin(ctrl.value * 12) + 1) / 2),
                ),
              ],
            ),
          ),
        ],
      );
    },
  );
}

class _DocOnlyPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) => _paintCleanDoc(canvas, Offset.zero & size);

  @override
  bool shouldRepaint(_DocOnlyPainter old) => false;
}
