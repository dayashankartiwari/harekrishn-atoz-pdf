import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

enum GlassLevel {
  /// Translucent painted fill with a fine border; safe inside scrolling lists.
  panel,

  /// Tightly-clipped live BackdropFilter (sigma 16) for dock and active sheets.
  floating,
}

/// Reusable frosted-glass surface with optional press feedback.
class GlassSurface extends StatefulWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.margin = EdgeInsets.zero,
    this.padding,
    this.radius = AppRadius.card,
    this.level = GlassLevel.panel,
    this.borderColor,
    this.fillColor,
    this.elevatedShadow = false,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final EdgeInsetsGeometry margin;
  final EdgeInsetsGeometry? padding;
  final double radius;
  final GlassLevel level;
  final Color? borderColor;
  final Color? fillColor;
  final bool elevatedShadow;

  @override
  State<GlassSurface> createState() => _GlassSurfaceState();
}

class _GlassSurfaceState extends State<GlassSurface> {
  bool _pressed = false;

  void _setPressed(bool v) {
    if (_pressed == v || !mounted) return;
    setState(() => _pressed = v);
  }

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final opaque = shouldUseOpaqueFallback(context);
    final reduceMotion = shouldReduceMotion(context);
    final borderRadius = BorderRadius.circular(widget.radius);
    final interactive = widget.onTap != null || widget.onLongPress != null;

    final Color effectiveFill = widget.fillColor ??
        (opaque
            ? tk.panel
            : widget.level == GlassLevel.floating
                ? tk.dockFill
                : tk.glassFill);
    final Color effectiveBorder = widget.borderColor ??
        (widget.level == GlassLevel.floating ? tk.dockBorder : tk.glassBorder);

    Widget body = Container(
      decoration: BoxDecoration(
        color: effectiveFill,
        borderRadius: borderRadius,
        border: Border.all(color: effectiveBorder, width: 1),
        boxShadow: widget.elevatedShadow
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: Theme.of(context).brightness == Brightness.dark ? 0.34 : 0.10),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ]
            : null,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: interactive
            ? InkWell(
                onTap: widget.onTap,
                onLongPress: widget.onLongPress,
                onHighlightChanged: (v) => _setPressed(v),
                borderRadius: borderRadius,
                child: widget.padding != null ? Padding(padding: widget.padding!, child: widget.child) : widget.child,
              )
            : (widget.padding != null ? Padding(padding: widget.padding!, child: widget.child) : widget.child),
      ),
    );

    if (widget.level == GlassLevel.floating && !opaque) {
      body = ClipRRect(
        borderRadius: borderRadius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: body,
        ),
      );
    } else {
      body = ClipRRect(borderRadius: borderRadius, child: body);
    }

    if (interactive && !reduceMotion) {
      body = AnimatedScale(
        scale: _pressed ? 0.98 : 1.0,
        duration: const Duration(milliseconds: 100),
        curve: Curves.easeOut,
        child: body,
      );
    }

    return Padding(padding: widget.margin, child: body);
  }
}
