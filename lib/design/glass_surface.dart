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
            ? solidPanelColor(context)
            : widget.level == GlassLevel.floating
                ? tk.dockFill
                : tk.glassFill);
    final Color effectiveBorder = widget.borderColor ??
        (opaque
            ? solidBorderColor(context)
            : widget.level == GlassLevel.floating ? tk.dockBorder : tk.glassBorder);

    Widget body = Container(
      decoration: BoxDecoration(
        color: effectiveFill,
        borderRadius: borderRadius,
        border: Border.all(color: effectiveBorder, width: 1),
        boxShadow: widget.elevatedShadow && !opaque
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

/// Bottom sheet with a frosted glass panel. Same arguments as [showModalBottomSheet] that the
/// app uses. The panel blurs what is behind it and keeps a fine light edge on top.
Future<T?> showGlassSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  bool showDragHandle = true,
  bool isDismissible = true,
  bool enableDrag = true,
  Color? backgroundColor, // kept for call sites, the glass panel sets its own colour
  ShapeBorder? shape, // same
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: isScrollControlled,
  isDismissible: isDismissible,
  enableDrag: enableDrag,
  backgroundColor: Colors.transparent,
  elevation: 0,
  barrierColor: const Color(0x590A1023),
  builder: (ctx) => _GlassSheetShell(showHandle: showDragHandle, child: builder(ctx)),
);

class _GlassSheetShell extends StatelessWidget {
  const _GlassSheetShell({required this.showHandle, required this.child});

  final bool showHandle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final opaque = shouldUseOpaqueFallback(context);
    const radius = BorderRadius.vertical(top: Radius.circular(34));
    final fill = dark ? const Color(0xE0121C38) : const Color(0xD1FFFFFF);
    final edge = opaque ? solidBorderColor(context) : (dark ? const Color(0x29FFFFFF) : Colors.white);
    Widget panel = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        color: opaque ? solidPanelColor(context) : fill,
        border: Border(top: BorderSide(color: edge), left: BorderSide(color: edge), right: BorderSide(color: edge)),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showHandle)
              Container(
                margin: const EdgeInsets.only(top: 12, bottom: 6),
                width: 44,
                height: 5,
                decoration: BoxDecoration(
                  color: tk.textSupporting.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            Flexible(child: child),
            const SizedBox(height: 14),
          ],
        ),
      ),
    );
    if (!opaque) {
      panel = BackdropFilter(filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28), child: panel);
    }
    return ClipRRect(borderRadius: radius, child: panel);
  }
}
