import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

/// ScanFam page, heart and scan-line brand mark.
class BrandMark extends StatelessWidget {
  const BrandMark({
    super.key,
    this.size = 84,
    this.framed = false,
  });

  final double size;

  /// When true, renders inside the blue-indigo rounded-square app icon frame.
  final bool framed;

  @override
  Widget build(BuildContext context) {
    final svg = SvgPicture.asset(
      framed ? 'assets/brand/scanfam_logo.svg' : 'assets/brand/scanfam_logo_fg.svg',
      width: size,
      height: size,
      fit: BoxFit.contain,
    );
    if (!framed) return svg;
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.23),
      child: svg,
    );
  }
}
