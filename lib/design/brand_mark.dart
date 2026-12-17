import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

/// Approved Harekrishn AtoZ PDF brand mark: electric blue scanner brackets
/// framing the white AZ ribbon with its cyan triangular fold.
class BrandMark extends StatelessWidget {
  const BrandMark({
    super.key,
    this.size = 84,
    this.framed = false,
  });

  final double size;

  /// When true, renders inside a midnight-navy rounded square (app icon style).
  final bool framed;

  @override
  Widget build(BuildContext context) {
    final svg = SvgPicture.asset(
      framed ? 'assets/brand/app_logo.svg' : 'assets/brand/app_logo_fg.svg',
      width: size,
      height: size,
      fit: BoxFit.contain,
    );
    if (!framed) return svg;
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.22),
      child: svg,
    );
  }
}
