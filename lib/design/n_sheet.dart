import 'package:material_ui/material_ui.dart';

import 'n_widgets.dart';
import 'sf_icons.dart';
import 'tokens.dart';

bool _isDark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;

/// Big title at the top of a sheet (20 px, extra bold), with an optional grey line below.
class NSheetTitle extends StatelessWidget {
  const NSheetTitle(this.title, {super.key, this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: tk.textPrimary)),
          if (subtitle != null) ...[
            const SizedBox(height: 2),
            Text(subtitle!, style: TextStyle(fontSize: 13, color: tk.textSupporting)),
          ],
        ],
      ),
    );
  }
}

/// A sheet row: pastel tile, bold title, grey line, chevron. 68 px high, 24 px corners.
class NSheetRow extends StatelessWidget {
  const NSheetRow({
    super.key,
    this.icon,
    this.sf,
    required this.hue,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.busy = false,
  });

  final IconData? icon;

  /// Canvas icon name (design/sf_icons.dart); used instead of [icon] when set.
  final String? sf;
  final NHue hue;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 6),
      child: NGlass(
        radius: 24,
        height: 68,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        onTap: onTap,
        child: Row(children: [
          NIconTile(icon: icon, sf: sf, hue: hue, size: 44),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: tk.textPrimary)),
                if (subtitle != null)
                  Text(subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, color: tk.textSupporting)),
              ],
            ),
          ),
          if (busy)
            const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
          else
            Icon(Icons.chevron_right_rounded, size: 22, color: tk.textSupporting),
        ]),
      ),
    );
  }
}

/// Square glass button with an icon (back, close, flash). 44 px, 16 px corners.
class NChipButton extends StatelessWidget {
  const NChipButton({super.key, this.icon, this.sf, required this.onTap, this.size = 44, this.tooltip, this.radius = 16});

  final IconData? icon;
  final String? sf;
  final VoidCallback? onTap;
  final double size;
  final double radius;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return Semantics(
      button: true,
      label: tooltip,
      child: SizedBox(
        width: size,
        height: size,
        child: NGlass(radius: radius, onTap: onTap, child: sf != null ? SfIcon(sf!, size: 22, color: tk.textPrimary) : Icon(icon, size: 22, color: tk.textPrimary)),
      ),
    );
  }
}

/// Blue to violet pill button (Done, Save).
class NGradientButton extends StatelessWidget {
  const NGradientButton({super.key, required this.label, required this.onTap, this.height = 44, this.icon});

  final String label;
  final VoidCallback? onTap;
  final double height;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final dark = _isDark(context);
    final enabled = onTap != null;
    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(height / 2),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: dark
                ? const [Color(0xFF4C7BFF), Color(0xFF7A56F0)]
                : const [Color(0xF26E96FF), Color(0xE6916EFF)],
          ),
          boxShadow: [
            BoxShadow(
              color: dark ? const Color(0x593C50E6) : const Color(0x475A64E6),
              blurRadius: 30,
              offset: const Offset(0, 14),
            ),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(height / 2),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
                if (icon != null) ...[Icon(icon, size: 20, color: Colors.white), const SizedBox(width: 8)],
                Text(label, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Colors.white)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// A pastel tool in a row of tools: 44 px tile with a 10.5 px label under it.
class NToolItem extends StatelessWidget {
  const NToolItem({super.key, this.icon, this.sf, required this.hue, required this.label, required this.onTap, this.selected = false});

  final IconData? icon;
  final String? sf;
  final NHue hue;
  final String label;
  final VoidCallback? onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return Opacity(
      opacity: onTap == null ? 0.45 : 1,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          NIconTile(icon: icon, sf: sf, hue: hue, size: 44),
          const SizedBox(height: 5),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: tk.textPrimary)),
        ]),
      ),
    );
  }
}
