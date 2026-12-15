import 'dart:ui';

import 'package:flutter/material.dart';

/// Icon colours: soft but clear, used in turn so every tool has its own colour.
const palette = <Color>[
  Color(0xFF38A3FF), // blue
  Color(0xFFA78BFA), // violet
  Color(0xFF2DD4BF), // teal
  Color(0xFFFFB84D), // amber
  Color(0xFFFF7A9C), // rose
  Color(0xFF4ADE80), // green
  Color(0xFFFB923C), // orange
  Color(0xFF22D3EE), // cyan
];

Color accent(int i) => palette[i % palette.length];

/// Frosted-glass panel: blurs what is behind it, with a thin light border.
class GlassCard extends StatelessWidget {
  const GlassCard({super.key, required this.child, this.onTap, this.margin = EdgeInsets.zero, this.radius = 18});

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry margin;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final r = BorderRadius.circular(radius);
    return Padding(
      padding: margin,
      child: ClipRRect(
        borderRadius: r,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: r,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: dark
                    ? [Colors.white.withValues(alpha: 0.12), Colors.white.withValues(alpha: 0.04)]
                    : [Colors.white.withValues(alpha: 0.85), Colors.white.withValues(alpha: 0.55)],
              ),
              border: Border.all(color: Colors.white.withValues(alpha: dark ? 0.14 : 0.7), width: 1),
            ),
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(onTap: onTap, borderRadius: r, child: child),
            ),
          ),
        ),
      ),
    );
  }
}

/// Soft coloured glow on the dark or light page, so the glass has something to blur.
class GlassBackground extends StatelessWidget {
  const GlassBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? const [Color(0xFF0B1020), Color(0xFF151B3A), Color(0xFF0E1A2B)]
              : const [Color(0xFFEAF2FF), Color(0xFFF3ECFF), Color(0xFFE8F7F4)],
        ),
      ),
      child: Stack(children: [
        Positioned(top: -80, right: -60, child: _blob(const Color(0xFF38A3FF), dark)),
        Positioned(bottom: 120, left: -90, child: _blob(const Color(0xFFA78BFA), dark)),
        child,
      ]),
    );
  }

  Widget _blob(Color c, bool dark) => Container(
        width: 260,
        height: 260,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(colors: [c.withValues(alpha: dark ? 0.28 : 0.30), c.withValues(alpha: 0)]),
        ),
      );
}
