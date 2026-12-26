import 'package:material_ui/material_ui.dart';

import 'sf_icons.dart';
import 'tokens.dart';

/// The pastel colours of style N, one pair (tile colour, symbol colour) per hue.
enum NHue { blue, pink, green, orange, violet, yellow }

bool _dark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;

/// Tile colour and symbol colour of a hue, for the current theme.
(Color bg, Color fg) nHue(BuildContext c, NHue h) {
  if (_dark(c)) {
    return switch (h) {
      NHue.blue => (const Color(0x336E96FF), const Color(0xFF9DB8FF)),
      NHue.pink => (const Color(0x33FF78AA), const Color(0xFFFF9DBF)),
      NHue.green => (const Color(0x3346DCAA), const Color(0xFF6FE3BA)),
      NHue.orange => (const Color(0x33FFAA5A), const Color(0xFFFFB871)),
      NHue.violet => (const Color(0x33A082FF), const Color(0xFFC0AAFF)),
      NHue.yellow => (const Color(0x33FFD75A), const Color(0xFFFFD96A)),
    };
  }
  return switch (h) {
    NHue.blue => (const Color(0xFFDCE8FF), const Color(0xFF2F5BD8)),
    NHue.pink => (const Color(0xFFFFDCE8), const Color(0xFFD6336C)),
    NHue.green => (const Color(0xFFDDF5EA), const Color(0xFF12906A)),
    NHue.orange => (const Color(0xFFFFEBD2), const Color(0xFFB85A00)),
    NHue.violet => (const Color(0xFFE9E0FF), const Color(0xFF6B46D8)),
    NHue.yellow => (const Color(0xFFFFF3C9), const Color(0xFF8F6A00)),
  };
}

/// Hue of each tool, so a tool has the same colour on every screen.
NHue hueOfTool(String id) => switch (id) {
      'scan_doc' || 'merge_pdfs' || 'compress_pdf' || 'remove_watermark' || 'solve_math' || 'image_to_docx' || 'pdf_to_docx' || 'to_word' => NHue.blue,
      'id_card' || 'split_pdf' || 'write_hand' || 'lock_pdf' || 'pdf_to_images' || 'docx_to_images' || 'to_image' => NHue.pink,
      'extract_text' || 'reorder_pdf' || 'unlock_pdf' || 'import_photos' || 'to_text' => NHue.green,
      'edit_pdf' || 'add_text' || 'stamp' || 'mask_details' || 'open_file' || 'docx_to_pdf' || 'to_pdf' => NHue.orange,
      'qr_scan' || 'sign_pdf' || 'doodle' || 'unmask_pdf' || 'print_pdf' || 'import_files' || 'to_excel' => NHue.violet,
      _ => NHue.yellow,
    };

/// Frosted card used for every tile, row and panel: white at 62 percent, white edge, soft shadow.
class NGlass extends StatelessWidget {
  const NGlass({
    super.key,
    required this.child,
    this.radius = 22,
    this.padding,
    this.onTap,
    this.onLongPress,
    this.fill,
    this.height,
    this.border,
  });

  final Widget child;
  final double radius;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Color? fill;
  final double? height;
  final Color? border;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final br = BorderRadius.circular(radius);
    final solid = shouldUseOpaqueFallback(context);
    return CustomPaint(
      painter: NOuterShadow(
        radius: radius,
        color: solid
            ? const Color(0x00000000)
            : _dark(context) ? const Color(0x59000000) : const Color(0x1A3C5AA0),
      ),
      child: Container(
      height: height,
      decoration: BoxDecoration(
        color: solid ? solidPanelColor(context) : (fill ?? tk.glassFill),
        borderRadius: br,
        border: border != null
            ? Border.all(color: border!, width: 2)
            : Border.all(color: solid ? solidBorderColor(context) : tk.glassBorder),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: br,
          onTap: onTap,
          onLongPress: onLongPress,
          child: Padding(padding: padding ?? EdgeInsets.zero, child: child),
        ),
      ),
    ),
    );
  }
}

/// Soft drop shadow painted only outside the rounded box, like a CSS box-shadow. Flutter's own
/// BoxShadow also paints under a see-through fill, which turns glass cards grey.
class NOuterShadow extends CustomPainter {
  const NOuterShadow({required this.radius, required this.color, this.blur = 22, this.dy = 10});

  final double radius;
  final Color color;
  final double blur;
  final double dy;

  @override
  void paint(Canvas canvas, Size size) {
    final rr = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius));
    canvas.save();
    canvas.clipPath(
      Path.combine(PathOperation.difference, Path()..addRect(Rect.fromLTWH(-200, -200, size.width + 400, size.height + 400)), Path()..addRRect(rr)),
    );
    canvas.drawRRect(
      rr.shift(Offset(0, dy)),
      Paint()
        ..color = color
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur / 2),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(NOuterShadow old) => old.radius != radius || old.color != color;
}

/// Rounded pastel tile holding a symbol. 46 px with 17 px corners in the canvas.
class NIconTile extends StatelessWidget {
  const NIconTile({super.key, this.icon, this.sf, required this.hue, this.size = 46})
      : assert(icon != null || sf != null);

  final IconData? icon;

  /// Name of a canvas icon (see sf_icons.dart); used instead of [icon] when set.
  final String? sf;
  final NHue hue;
  final double size;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = nHue(context, hue);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(size * 0.37)),
      child: sf != null
          ? SfIcon(sf!, size: size * 0.56, color: fg)
          : Icon(icon, size: size * 0.56, color: fg),
    );
  }
}

/// Small grey label over a big bold title, as at the top of every screen.
class NHeader extends StatelessWidget {
  const NHeader({super.key, required this.label, required this.title, this.trailing});

  final String label;
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: TextStyle(fontSize: 14, color: tk.textSupporting)),
              Text(
                title,
                style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: tk.textPrimary, height: 1.15),
              ),
            ],
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

/// Rounded search field look, 52 px high.
class NSearchPill extends StatelessWidget {
  const NSearchPill({super.key, required this.hint, this.onTap, this.controller, this.onChanged});

  final String hint;
  final VoidCallback? onTap;
  final TextEditingController? controller;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final inner = Row(children: [
      Icon(Icons.search_rounded, size: 20, color: tk.textSupporting),
      const SizedBox(width: 10),
      Expanded(
        child: controller == null
            ? Text(hint, style: TextStyle(fontSize: 15, color: tk.textSupporting))
            : TextField(
                controller: controller,
                onChanged: onChanged,
                decoration: InputDecoration(
                  hintText: hint,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                  isDense: true,
                ),
              ),
      ),
    ]);
    return NGlass(radius: 26, height: 52, padding: const EdgeInsets.symmetric(horizontal: 20), onTap: onTap, child: inner);
  }
}

/// The big blue to violet call-to-action card.
class NCtaCard extends StatelessWidget {
  const NCtaCard({super.key, required this.title, required this.subtitle, required this.icon, required this.onTap});

  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = _dark(context);
    return Container(
      height: 96,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(32),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? const [Color(0xFF4C7BFF), Color(0xFF7A56F0)]
              : const [Color(0xF26E96FF), Color(0xE6916EFF)],
        ),
        boxShadow: const [BoxShadow(color: Color(0x475A64E6), blurRadius: 30, offset: Offset(0, 14))],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(32),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22),
            child: Row(children: [
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: Colors.white)),
                    const SizedBox(height: 2),
                    Text(subtitle, style: const TextStyle(fontSize: 13.5, color: Color(0xFFEEF1FF))),
                  ],
                ),
              ),
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(color: const Color(0x47FFFFFF), borderRadius: BorderRadius.circular(20)),
                child: Icon(icon, size: 30, color: Colors.white),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
