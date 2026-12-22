import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'n_widgets.dart';
import 'sf_icons.dart';
import 'tokens.dart';

/// Floating pill navigation: Home, My Files, [+], Tools, Settings. 66 px high, 20 px from the sides
/// and the bottom, glass fill, and a soft pill behind the active tab (style N).
class FloatingDock extends StatelessWidget {
  const FloatingDock({
    super.key,
    required this.currentIndex,
    required this.onSelect,
    required this.homeLabel,
    required this.filesLabel,
    required this.toolsLabel,
    required this.settingsLabel,
    required this.addLabel,
    required this.onAdd,
  });

  /// Tab index among [0: Home, 1: Files, 2: Tools, 3: Settings].
  final int currentIndex;
  final ValueChanged<int> onSelect;
  final String homeLabel;
  final String filesLabel;
  final String toolsLabel;
  final String settingsLabel;
  /// Spoken label of the + button (it shows no text under it).
  final String addLabel;

  /// Opens the add sheet. The + button sits in the middle of the bar, centred on its top edge.
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: reducedEffects,
      builder: (context, _, _) {
        final tk = AppTokens.of(context);
        final dark = Theme.of(context).brightness == Brightness.dark;
        final bottomPad = MediaQuery.paddingOf(context).bottom;
        final reduceMotion = shouldReduceMotion(context);
        final opaque = shouldUseOpaqueFallback(context);
        final textScale = MediaQuery.textScalerOf(context).scale(1.0);
        final height = textScale > 1.3 ? 72.0 : 66.0;
        final radius = BorderRadius.circular(height / 2);

        final dockBg = opaque
            ? (dark ? const Color(0xFF141E3C) : const Color(0xFFFFFFFF))
            : tk.dockFill;

        Widget bar = Container(
          height: height,
          decoration: BoxDecoration(
            color: dockBg,
            borderRadius: radius,
            border: Border.all(color: tk.dockBorder),
          ),
          child: Row(
            children: [
              for (final (i, icon, label) in [
                (0, _DockIcon.home, homeLabel),
                (1, _DockIcon.files, filesLabel),
                (-1, null, ''),
                (2, _DockIcon.tools, toolsLabel),
                (3, _DockIcon.settings, settingsLabel),
              ])
                Expanded(
                  child: icon == null
                      ? const SizedBox.shrink()
                      : _NavTab(
                          label: label,
                          icon: icon,
                          active: currentIndex == i,
                          reduceMotion: reduceMotion,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            onSelect(i);
                          },
                        ),
                ),
            ],
          ),
        );
        if (!opaque) {
          bar = ClipRRect(
            borderRadius: radius,
            child: BackdropFilter(filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24), child: bar),
          );
        }
        const button = 58.0;
        final borderColor = dark ? const Color(0xFF17142D) : const Color(0xE6FFFFFF);
        return Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + bottomPad),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: button / 2),
                child: CustomPaint(
                  painter: NOuterShadow(
                    radius: height / 2,
                    color: dark ? const Color(0x59000000) : const Color(0x1A3C5AA0),
                  ),
                  child: bar,
                ),
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: Center(
                  child: Semantics(
                    button: true,
                    label: addLabel,
                    child: GestureDetector(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        onAdd();
                      },
                      child: Container(
                        width: button,
                        height: button,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(20),
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Color(0xFF6E96FF), Color(0xFF916EFF)],
                          ),
                          border: Border.all(color: borderColor, width: 3),
                          boxShadow: const [
                            BoxShadow(color: Color(0x6B5A64E6), blurRadius: 24, offset: Offset(0, 10)),
                          ],
                        ),
                        child: const Center(child: SfIcon('plus', size: 28, color: Colors.white)),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _NavTab extends StatelessWidget {
  const _NavTab({
    required this.label,
    required this.icon,
    required this.active,
    required this.reduceMotion,
    required this.onTap,
  });

  final String label;
  final _DockIcon icon;
  final bool active;
  final bool reduceMotion;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = dark ? const Color(0xFF9DB8FF) : const Color(0xFF2F5BD8);
    final pill = dark ? const Color(0x336E96FF) : const Color(0xFFDCE8FF);
    final fg = active ? accent : tk.textSupporting;
    return Semantics(
      selected: active,
      button: true,
      label: label,
      child: InkWell(
        borderRadius: BorderRadius.circular(33),
        onTap: onTap,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                width: 52,
                height: 30,
                decoration: BoxDecoration(
                  color: active ? pill : Colors.transparent,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Center(
                  child: CustomPaint(
                    size: const Size.square(24),
                    painter: _DockIconPainter(icon, fg, active),
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: fg),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

enum _DockIcon { home, files, tools, settings }

/// Which dock icon [DockTabIcon] draws.
enum DockTab { home, files, tools, settings }

/// The dock's curvy icons as a plain widget, for the tablet navigation rail.
class DockTabIcon extends StatelessWidget {
  const DockTabIcon(this.tab, {super.key, required this.color, this.filled = false, this.size = 24});

  final DockTab tab;
  final Color color;
  final bool filled;
  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _DockIconPainter(_DockIcon.values[tab.index], color, filled),
  );
}

/// Curvy outline icons on a 24-unit grid (round caps and joins). The active icon is also filled
/// at 18 percent.
class _DockIconPainter extends CustomPainter {
  _DockIconPainter(this.icon, this.color, this.filled);

  final _DockIcon icon;
  final Color color;
  final bool filled;

  Path _path() {
    final p = Path();
    Radius r(double v) => Radius.circular(v);
    switch (icon) {
      case _DockIcon.home:
        p
          ..moveTo(4, 11.2)
          ..arcToPoint(const Offset(4.9, 9.3), radius: r(2.4))
          ..lineTo(10.5, 4.8)
          ..arcToPoint(const Offset(13.5, 4.8), radius: r(2.4))
          ..lineTo(19.1, 9.3)
          ..arcToPoint(const Offset(20, 11.2), radius: r(2.4))
          ..lineTo(20, 17)
          ..arcToPoint(const Offset(16.5, 20.5), radius: r(3.5))
          ..lineTo(8.5, 20.5)
          ..arcToPoint(const Offset(4, 17), radius: r(3.5))
          ..close();
      case _DockIcon.files:
        p
          ..moveTo(3, 8.5)
          ..arcToPoint(const Offset(6.5, 5), radius: r(3.5))
          ..lineTo(9.4, 5)
          ..arcToPoint(const Offset(11, 5.8), radius: r(2))
          ..lineTo(11.9, 7)
          ..lineTo(17.5, 7)
          ..arcToPoint(const Offset(21, 10.5), radius: r(3.5))
          ..lineTo(21, 16.5)
          ..arcToPoint(const Offset(17.5, 20), radius: r(3.5))
          ..lineTo(6.5, 20)
          ..arcToPoint(const Offset(3, 16.5), radius: r(3.5))
          ..close();
      case _DockIcon.tools:
        for (final o in const [Offset(3.5, 3.5), Offset(13.5, 3.5), Offset(3.5, 13.5), Offset(13.5, 13.5)]) {
          p.addRRect(RRect.fromRectAndRadius(Rect.fromLTWH(o.dx, o.dy, 7, 7), r(2.8)));
        }
      case _DockIcon.settings:
        for (var k = 0; k < 8; k++) {
          final c = k * math.pi / 4;
          for (final (j, (da, rad)) in const [(-0.30, 7.6), (-0.17, 10.2), (0.17, 10.2), (0.30, 7.6)].indexed) {
            final pt = Offset(12 + rad * math.cos(c + da), 12 + rad * math.sin(c + da));
            if (k == 0 && j == 0) {
              p.moveTo(pt.dx, pt.dy);
            } else {
              p.lineTo(pt.dx, pt.dy);
            }
          }
        }
        p
          ..close()
          ..addOval(Rect.fromCircle(center: const Offset(12, 12), radius: 3));
    }
    return p;
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final path = _path();
    if (filled) {
      canvas.drawPath(path, Paint()..color = color.withValues(alpha: 0.18));
    }
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, stroke);
    if (icon == _DockIcon.home) {
      final door = Path()
        ..moveTo(9.5, 20.5)
        ..lineTo(9.5, 16.5)
        ..arcToPoint(const Offset(14.5, 16.5), radius: const Radius.circular(2.5))
        ..lineTo(14.5, 20.5);
      canvas.drawPath(door, stroke);
    } else if (icon == _DockIcon.files) {
      canvas.drawLine(const Offset(3, 10), const Offset(21, 10), stroke);
    }
  }

  @override
  bool shouldRepaint(_DockIconPainter old) =>
      old.icon != icon || old.color != color || old.filled != filled;
}
