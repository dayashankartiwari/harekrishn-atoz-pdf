import 'package:material_ui/material_ui.dart';

/// The ScanFam logo image.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 84, this.framed = false});

  final double size;

  /// When true, the corners are rounded like an app icon.
  final bool framed;

  @override
  Widget build(BuildContext context) {
    final image = Image.asset(
      'assets/brand/scanfam_logo.png',
      width: size,
      height: size,
      fit: BoxFit.cover,
    );
    if (!framed) return image;
    return ClipRRect(borderRadius: BorderRadius.circular(size * 0.23), child: image);
  }
}
