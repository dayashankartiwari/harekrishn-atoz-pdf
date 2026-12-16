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
  Widget build(BuildContext context) => ColoredBox(
        color: AppTokens.of(context).canvas,
        child: child,
      );
}
