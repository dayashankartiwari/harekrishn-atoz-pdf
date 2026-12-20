import 'package:material_ui/material_ui.dart';

import 'scanfam_mark.dart';

/// The ScanFam logo in the colours of the current theme.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 84, this.framed = false});

  final double size;

  /// Kept for callers; the logo is no longer put on a tile.
  final bool framed;

  @override
  Widget build(BuildContext context) => ScanFamMark(size: size);
}
