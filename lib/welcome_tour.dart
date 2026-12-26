import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'design/glass_surface.dart' show showGlassSheet;
import 'design/tokens.dart';
import 'l10n.dart';
import 'library_page.dart';
import 'onboarding.dart' show LanguageList, welcomedKey;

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

bool _isDark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;

const _gradA = Color(0xFF6E96FF);
const _gradB = Color(0xFF916EFF);

/// Six slides: big coloured word and paper cards that scan, sort, find, sign, convert and protect.
class WelcomeTour extends StatefulWidget {
  const WelcomeTour({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  State<WelcomeTour> createState() => _WelcomeTourState();
}

class _WelcomeTourState extends State<WelcomeTour> {
  final _pages = PageController();
  int _index = 0;
  static const _count = 6;
  static const _autoAfter = Duration(seconds: 3);
  Timer? _auto;
  bool _sheetOpen = false;

  @override
  void initState() {
    super.initState();
    _armAuto();
  }

  /// Moves to the next slide by itself after a pause. Any slide change (button, swipe) starts the pause again.
  /// It stops on the last slide, where the person chooses Get started.
  void _armAuto() {
    _auto?.cancel();
    if (_index >= _count - 1 || _sheetOpen) return;
    _auto = Timer(_autoAfter, () {
      if (mounted && _pages.hasClients) {
        _pages.nextPage(duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
      }
    });
  }

  @override
  void dispose() {
    _auto?.cancel();
    _pages.dispose();
    super.dispose();
  }

  void _next() {
    if (_index == _count - 1) {
      widget.onDone();
    } else {
      _pages.nextPage(duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
    }
  }

  Future<void> _pickLanguage() async {
    _sheetOpen = true;
    _auto?.cancel();
    await showGlassSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(child: LanguageList(onPicked: () => Navigator.pop(ctx))),
    );
    _sheetOpen = false;
    if (mounted) _armAuto();
  }

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final titles = [for (var i = 1; i <= _count; i++) t('tourG${i}T')];
    final subs = [for (var i = 1; i <= _count; i++) t('tourG${i}S')];
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: AnimatedContainer(
        duration: const Duration(milliseconds: 500),
        decoration: BoxDecoration(
          gradient: _isDark(context)
              ? null
              : LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    _tints[_index].$1.withValues(alpha: 0.8),
                    _tints[_index].$2.withValues(alpha: 0.8),
                  ],
                ),
        ),
        child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
              child: Row(
                children: [
                  TextButton(
                    onPressed: widget.onDone,
                    child: Text(t('skip'), style: TextStyle(color: tk.textSupporting, fontWeight: FontWeight.w600)),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: _pickLanguage,
                    icon: Icon(Icons.translate_rounded, size: 18, color: tk.textSupporting),
                    label: Text(langs[appLang.value] ?? 'English', style: TextStyle(color: tk.textSupporting)),
                  ),
                ],
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _pages,
                itemCount: _count,
                onPageChanged: (i) {
                  setState(() => _index = i);
                  _armAuto();
                },
                itemBuilder: (_, i) => _Slide(index: i, active: i == _index),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: Column(
                children: [
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 250),
                    child: Text(
                      titles[_index],
                      key: ValueKey('t$_index'),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: tk.textPrimary, fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -0.5),
                    ),
                  ),
                  const SizedBox(height: 8),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 250),
                    child: Text(
                      subs[_index],
                      key: ValueKey('s$_index'),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: tk.textSupporting, fontSize: 15, height: 1.4),
                    ),
                  ),
                  const SizedBox(height: 22),
                  _ContinueButton(
                    label: _index == _count - 1 ? t('tourStart') : t('tourContinue'),
                    onTap: _next,
                  ),
                  const SizedBox(height: 18),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 0; i < _count; i++)
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          width: i == _index ? 24 : 8,
                          height: 8,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(4),
                            color: i == _index ? tk.primary : tk.textSupporting.withValues(alpha: 0.3),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 18),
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

class _ContinueButton extends StatelessWidget {
  const _ContinueButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Container(
        height: 58,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(29),
          gradient: const LinearGradient(colors: [_gradA, _gradB]),
          boxShadow: const [BoxShadow(color: Color(0x475A64E6), blurRadius: 26, offset: Offset(0, 12))],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(29),
            onTap: onTap,
            child: Row(
              children: [
                const SizedBox(width: 62),
                Expanded(
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700),
                  ),
                ),
                Container(
                  width: 42,
                  height: 42,
                  margin: const EdgeInsets.only(right: 8),
                  decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0x40FFFFFF)),
                  child: const Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 22),
                ),
              ],
            ),
          ),
        ),
      );
}

const _tints = <(Color, Color)>[
  (Color(0xFFEAF7F2), Color(0xFFEDF3FF)),
  (Color(0xFFFFF4EC), Color(0xFFFFE9F1)),
  (Color(0xFFEDE6FF), Color(0xFFE6EEFF)),
  (Color(0xFFFFF4EC), Color(0xFFFFE9F1)),
  (Color(0xFFEDE6FF), Color(0xFFE6EEFF)),
  (Color(0xFFE2F6EE), Color(0xFFEAF7F2)),
];

const _wordLight = [
  Color(0xFF2F5BD8), Color(0xFFD6336C), Color(0xFF6B46D8),
  Color(0xFFD6336C), Color(0xFF6B46D8), Color(0xFF12906A),
];
const _wordDark = [
  Color(0xFF9DB8FF), Color(0xFFFF9DBF), Color(0xFFC0AAFF),
  Color(0xFFFF9DBF), Color(0xFFC0AAFF), Color(0xFF6FE3BA),
];

// Card colours: lines tint, then the top bar colour.
const _cardLight = [
  (Color(0xFFDCE8FF), Color(0xFF2F5BD8)),
  (Color(0xFFFFDCE8), Color(0xFFD6336C)),
  (Color(0xFFDDF5EA), Color(0xFF12906A)),
  (Color(0xFFFFEBD2), Color(0xFFB85A00)),
  (Color(0xFFE9E0FF), Color(0xFF6B46D8)),
  (Color(0xFFFFF3C9), Color(0xFF8F6A00)),
];
const _cardDark = [
  Color(0xFF9DB8FF), Color(0xFFFF9DBF), Color(0xFF6FE3BA),
  Color(0xFFFFB871), Color(0xFFC0AAFF), Color(0xFFFFD96A),
];

// Positions on the 390 x 520 stage: scattered, then grid.
const _scatter = [
  Offset(10, 164), Offset(270, 154), Offset(140, 264),
  Offset(20, 344), Offset(270, 334), Offset(150, 414),
];
const _scatterRot = [-18.0, 12.0, -6.0, 10.0, -14.0, 16.0];
const _grid = [
  Offset(40, 164), Offset(147, 164), Offset(254, 164),
  Offset(40, 284), Offset(147, 284), Offset(254, 284),
];
const _matchSpot = Offset(147, 214);
const _matchIndex = 3;

/// Seconds of animation on one page. The last frame stays on screen.
const _pageSeconds = 3.0;

double _sm(double x) {
  final v = x.clamp(0.0, 1.0);
  return v * v * (3 - 2 * v);
}

double _out(double x) {
  final v = x.clamp(0.0, 1.0);
  return 1 - math.pow(1 - v, 3).toDouble();
}

double _back(double x) {
  final v = x.clamp(0.0, 1.0);
  const c = 1.70158;
  return 1 + (c + 1) * math.pow(v - 1, 3) + c * math.pow(v - 1, 2);
}

double _lerp(double a, double b, double k) => a + (b - a) * k;

double _sg(double l, double a, double b) => ((l - a) / (b - a)).clamp(0.0, 1.0);

class _Slide extends StatefulWidget {
  const _Slide({required this.index, required this.active});

  final int index;
  final bool active;

  @override
  State<_Slide> createState() => _SlideState();
}

class _SlideState extends State<_Slide> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: (_pageSeconds * 1000).round()),
  );
  bool _still = false;

  @override
  void initState() {
    super.initState();
    if (widget.active) _c.forward();
  }

  @override
  void didUpdateWidget(_Slide old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) {
      _c.forward(from: 0);
    } else if (!widget.active && old.active) {
      _c.stop();
      _c.value = 0;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = _isDark(context);
    final tk = AppTokens.of(context);
    final word = t('tourG${widget.index + 1}T');
    return Center(
      child: FittedBox(
        fit: BoxFit.contain,
        child: SizedBox(
          width: 390,
          height: 520,
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, _) {
              final l = _still ? _pageSeconds : _c.value * _pageSeconds;
              return _Stage(index: widget.index, l: l, dark: dark, tk: tk, word: word);
            },
          ),
        ),
      ),
    );
  }
}

class _Stage extends StatelessWidget {
  const _Stage({
    required this.index,
    required this.l,
    required this.dark,
    required this.tk,
    required this.word,
  });

  final int index;
  final double l;
  final bool dark;
  final AppTokens tk;
  final String word;

  Widget _card(int j, double x, double y, double rot, double scale, double op, double tick) {
    final bar = dark ? _cardDark[j] : _cardLight[j].$2;
    final line = dark ? _cardDark[j].withValues(alpha: 0.3) : _cardLight[j].$1;
    return Positioned(
      left: x,
      top: y,
      child: Opacity(
        opacity: op.clamp(0.0, 1.0),
        child: Transform.rotate(
          angle: rot * math.pi / 180,
          child: Transform.scale(
            scale: scale.clamp(0.0, 3.0),
            child: Container(
              width: 96,
              height: 96,
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: tk.glassFill,
                borderRadius: BorderRadius.circular(26),
                border: Border.all(color: tk.glassBorder),
                boxShadow: const [BoxShadow(color: Color(0x1A3C5AA0), blurRadius: 22, offset: Offset(0, 10))],
              ),
              child: Stack(
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(width: 40, height: 7, decoration: BoxDecoration(color: bar, borderRadius: BorderRadius.circular(4))),
                      const SizedBox(height: 11),
                      for (final w in const [1.0, 0.8, 1.0, 0.6])
                        Padding(
                          padding: const EdgeInsets.only(bottom: 7),
                          child: FractionallySizedBox(
                            widthFactor: w,
                            child: Container(height: 5, decoration: BoxDecoration(color: line, borderRadius: BorderRadius.circular(3))),
                          ),
                        ),
                    ],
                  ),
                  if (tick > 0)
                    Positioned(
                      right: -7,
                      bottom: -7,
                      child: Opacity(
                        opacity: tick.clamp(0.0, 1.0),
                        child: Container(
                          width: 26,
                          height: 26,
                          decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF12906A)),
                          child: const Icon(Icons.check_rounded, color: Colors.white, size: 18),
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

  @override
  Widget build(BuildContext context) {
    final i = index;
    final children = <Widget>[];

    // The big word.
    final inn = _out(_sg(l, 0, 0.7));
    final wordColor = (dark ? _wordDark : _wordLight)[i];
    final blur = (1 - inn) * 18;
    children.add(
      Positioned(
        left: 0,
        right: 0,
        top: 0,
        child: Opacity(
          opacity: inn.clamp(0.0, 1.0),
          child: Transform.scale(
            scale: 1.25 - 0.25 * inn,
            child: ImageFiltered(
              enabled: blur > 0.3,
              imageFilter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Text(
                    word,
                    maxLines: 1,
                    style: TextStyle(color: wordColor, fontSize: 76, fontWeight: FontWeight.w900, letterSpacing: -2, height: 1.1),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    // Cards.
    for (var j = 0; j < 6; j++) {
      double x, y, rot, scale = 1, op = 1, tick = 0;
      switch (i) {
        case 0:
          final pop = _back(_sg(l, 0.3 + j * 0.2, 0.9 + j * 0.2));
          x = _scatter[j].dx;
          y = _scatter[j].dy + math.sin(l * 2 + j) * 4;
          rot = _scatterRot[j];
          scale = pop;
          op = pop;
        case 1:
          final g = _sm(_sg(l, 0.5, 1.7));
          x = _lerp(_scatter[j].dx, _grid[j].dx, g);
          y = _lerp(_scatter[j].dy, _grid[j].dy, g);
          rot = _lerp(_scatterRot[j], 0, g);
        case 2:
          final f = _sm(_sg(l, 1.9, 2.6));
          x = _grid[j].dx;
          y = _grid[j].dy;
          rot = 0;
          if (j == _matchIndex) {
            scale = 1 + 0.35 * f;
            x = _lerp(_grid[j].dx, _matchSpot.dx, f);
            y = _lerp(_grid[j].dy, _matchSpot.dy, f);
            tick = _sm(_sg(l, 2.5, 3.0));
          } else {
            op = 1 - f;
          }
        case 3:
          x = _matchSpot.dx;
          y = _matchSpot.dy;
          rot = 0;
          scale = 1.35;
          op = j == _matchIndex ? 1 - _sm(_sg(l, 0, 0.4)) : 0;
          tick = op;
        case 4:
          x = _grid[j].dx;
          y = _grid[j].dy;
          rot = 0;
          op = 0;
        default:
          x = _grid[j].dx;
          y = _grid[j].dy;
          rot = 0;
          op = 0.25 * _sm(_sg(l, 0, 0.5));
      }
      if (op <= 0) continue;
      children.add(_card(j, x, y, rot, scale, op, tick));
    }

    // Page extras.
    switch (i) {
      case 0:
        final bar = 100 + _sm(_sg(l, 0.6, 2.6)) * 300;
        children.add(
          Positioned(
            left: 40,
            top: bar,
            width: 310,
            height: 6,
            child: Opacity(
              opacity: (1 - _sm(_sg(l, 2.6, 3.0))) * (l > 0.55 ? 1 : 0),
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(3),
                  gradient: const LinearGradient(colors: [Color(0x006E96FF), Color(0xFF6E96FF), Color(0x006E96FF)]),
                  boxShadow: const [BoxShadow(color: Color(0xFF6E96FF), blurRadius: 20)],
                ),
              ),
            ),
          ),
        );
      case 2:
        const text = 'invoice';
        final n = (_sg(l, 0.4, 1.6) * text.length + 0.001).floor().clamp(0, text.length);
        children.add(
          Positioned(
            left: 50,
            top: 100,
            width: 290,
            height: 44,
            child: Opacity(
              opacity: _sm(_sg(l, 0, 0.4)),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                decoration: BoxDecoration(
                  color: tk.glassFill,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: tk.glassBorder),
                  boxShadow: const [BoxShadow(color: Color(0x1A3C5AA0), blurRadius: 22, offset: Offset(0, 10))],
                ),
                child: Row(
                  children: [
                    Icon(Icons.search_rounded, size: 22, color: tk.textSupporting),
                    const SizedBox(width: 8),
                    Text(text.substring(0, n), style: TextStyle(color: tk.textSupporting, fontSize: 16, fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
            ),
          ),
        );
      case 3:
        children.add(
          Positioned(
            left: 45,
            top: 150,
            width: 300,
            height: 120,
            child: CustomPaint(
              painter: _SigPainter(_sg(l, 0.8, 2.6), dark ? const Color(0xFFFF9DBF) : const Color(0xFFD6336C)),
            ),
          ),
        );
      case 4:
        const names = ['PDF', 'DOC', 'TXT'];
        children.add(
          Positioned(
            left: 0,
            right: 0,
            top: 160,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var j = 0; j < 3; j++) ...[
                  if (j > 0) const SizedBox(width: 12),
                  Builder(builder: (_) {
                    final q = _back(_sg(l, 0.8 + j * 0.25, 1.4 + j * 0.25));
                    return Opacity(
                      opacity: q.clamp(0.0, 1.0),
                      child: Transform.translate(
                        offset: Offset(0, (1 - q.clamp(0.0, 1.0)) * 30),
                        child: Transform.scale(
                          scale: q.clamp(0.0, 1.5),
                          child: Container(
                            width: 86,
                            height: 60,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: tk.glassFill,
                              borderRadius: BorderRadius.circular(22),
                              border: Border.all(color: tk.glassBorder),
                              boxShadow: const [BoxShadow(color: Color(0x1A3C5AA0), blurRadius: 22, offset: Offset(0, 10))],
                            ),
                            child: Text(
                              names[j],
                              style: TextStyle(color: dark ? const Color(0xFFC0AAFF) : const Color(0xFF6B46D8), fontSize: 20, fontWeight: FontWeight.w800),
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ],
              ],
            ),
          ),
        );
      default:
        final q = _back(_sg(l, 0.6, 1.2));
        children.add(
          Positioned(
            left: 0,
            right: 0,
            top: 214,
            child: Center(
              child: Opacity(
                opacity: q.clamp(0.0, 1.0),
                child: Transform.scale(
                  scale: q.clamp(0.0, 1.5),
                  child: Container(
                    width: 96,
                    height: 96,
                    decoration: BoxDecoration(
                      color: dark ? const Color(0x336FE3BA) : const Color(0xFFDDF5EA),
                      borderRadius: BorderRadius.circular(32),
                    ),
                    child: Icon(Icons.lock_rounded, size: 54, color: dark ? const Color(0xFF6FE3BA) : const Color(0xFF12906A)),
                  ),
                ),
              ),
            ),
          ),
        );
    }
    return Stack(clipBehavior: Clip.none, children: children);
  }
}

/// The hand-drawn signature, drawn as far as [p] (0 to 1).
class _SigPainter extends CustomPainter {
  _SigPainter(this.p, this.color);

  final double p;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(10, 80)
      ..cubicTo(40, 0, 70, 0, 60, 60)
      ..cubicTo(50, 120, 90, 110, 120, 40)
      ..cubicTo(150, -30, 150, 10, 160, 70)
      ..cubicTo(170, 130, 200, 100, 230, 30)
      ..cubicTo(260, -40, 260, 40, 290, 80);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final m in path.computeMetrics()) {
      canvas.drawPath(m.extractPath(0, m.length * p), paint);
    }
  }

  @override
  bool shouldRepaint(_SigPainter old) => old.p != p || old.color != color;
}
