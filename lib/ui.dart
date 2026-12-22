import 'package:material_ui/material_ui.dart';

import 'design/glass_surface.dart';
import 'design/tokens.dart';

/// Legacy palette kept for compatibility; new code should use semantic AppTokens.
const palette = <Color>[
  Color(0xFF76B8FF), // blue
  Color(0xFFC2A4FF), // violet
  Color(0xFF5ADBC1), // sea green
  Color(0xFFF5C273), // amber
  Color(0xFFFF9299), // coral
  Color(0xFF5ADBC1), // green
  Color(0xFFF5C273), // warm amber
  Color(0xFF5ED6ED), // cyan
];

Color accent(int i) => palette[i % palette.length];

/// Translucent panel card; uses Level 2 painted glass so scrolling lists stay smooth.
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.margin = EdgeInsets.zero,
    this.radius = AppRadius.card,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final EdgeInsetsGeometry margin;
  final double radius;

  @override
  Widget build(BuildContext context) => GlassSurface(
        margin: margin,
        radius: radius,
        onTap: onTap,
        onLongPress: onLongPress,
        level: GlassLevel.panel,
        child: child,
      );
}

/// Solid calm canvas matching dark ink or light paper tokens without background blobs.
class GlassBackground extends StatelessWidget {
  const GlassBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    if (shouldUseOpaqueFallback(context)) {
      return ColoredBox(color: flatBackgroundColor(context), child: child);
    }
    final colors = dark
        ? const [Color(0xFF0A1226), Color(0xFF0F1A35), Color(0xFF17142D)]
        : const [Color(0xFFEAF7F2), Color(0xFFEDF3FF), Color(0xFFFFF4EC)];
    Widget blob(Color c, double size) => Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(colors: [c, c.withValues(alpha: 0)]),
          ),
        );
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: const Alignment(-0.17, -1),
          end: const Alignment(0.17, 1),
          colors: colors,
          stops: const [0, 0.55, 1],
        ),
      ),
      child: Stack(children: [
        Positioned(
          left: -120,
          top: -110,
          child: blob(dark ? const Color(0x336E96FF) : const Color(0xB3A8E8D0), 460),
        ),
        Positioned(
          right: -150,
          top: 380,
          child: blob(dark ? const Color(0x33A082FF) : const Color(0x8CBBD2FF), 480),
        ),
        Positioned.fill(child: child),
      ]),
    );
  }
}
