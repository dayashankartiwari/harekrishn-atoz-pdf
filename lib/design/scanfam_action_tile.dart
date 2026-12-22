import 'package:material_ui/material_ui.dart';

import 'n_widgets.dart';
import 'tokens.dart';

/// Internal compile-time switch for Option C action tile geometry.
/// Set `--dart-define=SCANFAM_OPTION_C=false` to roll back to the previous
/// local Home and Tools card layout without reverting any other changes.
const bool kScanFamOptionC = bool.fromEnvironment(
  'SCANFAM_OPTION_C',
  defaultValue: true,
);

/// Internal compile-time switch for the Home 4×2 shortcut grid.
/// Set `--dart-define=SCANFAM_HOME_4X2=false` to restore the Option C 88 dp
/// 3×2 Home layout without reverting any other changes.
const bool kScanFamHome4x2 = bool.fromEnvironment(
  'SCANFAM_HOME_4X2',
  defaultValue: true,
);

/// Shared responsive layout metrics for [ScanFamActionTile] grids.
@immutable
class ScanFamActionGridMetrics {
  const ScanFamActionGridMetrics({
    required this.columns,
    required this.tileWidth,
    required this.tileHeight,
    required this.horizontalSpacing,
    required this.verticalSpacing,
    required this.radius,
    required this.iconSize,
    required this.iconToLabelGap,
    required this.labelFontSize,
    required this.labelMaxLines,
    required this.padding,
  });

  final int columns;
  final double tileWidth;
  final double tileHeight;
  final double horizontalSpacing;
  final double verticalSpacing;
  final double radius;
  final double iconSize;
  final double iconToLabelGap;
  final double labelFontSize;
  final int labelMaxLines;
  final EdgeInsetsGeometry padding;

  /// Option C Home 4×2 shortcut grid:
  /// 4 columns, 2 rows, target 76–88 dp × 90 dp, 10–12 dp horizontal / 12 dp
  /// vertical gap, 16 dp corner radius, existing 46 dp icon container preserved
  /// where space permits. Aligns closely with the search section and scales
  /// gracefully on narrow phones and large accessibility text.
  factory ScanFamActionGridMetrics.home4x2({
    required double maxWidth,
    required double textScale,
  }) {
    const cols = 4;
    final hGap = maxWidth >= 380 ? 12.0 : 10.0;
    const vGap = 12.0;
    const radius = 16.0;
    final availableTileW = (maxWidth - hGap * (cols - 1)) / cols;
    final tileW = availableTileW.clamp(60.0, 88.0);
    final iconSize = tileW >= 74.0 ? 46.0 : 40.0;
    const gap = 5.0;
    final fontSize = tileW >= 74.0 ? 12.0 : 11.0;
    final scaledLabel = fontSize * textScale;
    final extraH = scaledLabel > fontSize ? (scaledLabel - fontSize) * 1.45 : 0.0;
    final tileH = 90.0 + extraH;
    return ScanFamActionGridMetrics(
      columns: cols,
      tileWidth: tileW,
      tileHeight: tileH,
      horizontalSpacing: hGap,
      verticalSpacing: vGap,
      radius: radius,
      iconSize: iconSize,
      iconToLabelGap: gap,
      labelFontSize: fontSize,
      labelMaxLines: 1,
      padding: EdgeInsets.symmetric(
        horizontal: tileW >= 74.0 ? 4 : 2,
        vertical: 7,
      ),
    );
  }

  /// Option C Home shortcut grid (3×2 rollback mode):
  /// 3 columns, 2 rows, target 88 × 94 dp (never stretched wider than 88 dp),
  /// 14 dp horizontal / 12 dp vertical gap, 16 dp corner radius, existing 46 dp
  /// icon container preserved. Remaining width is split equally across outer
  /// margins by centering the grid.
  factory ScanFamActionGridMetrics.home({
    required double maxWidth,
    required double textScale,
  }) {
    const cols = 3;
    const hGap = 14.0;
    const vGap = 12.0;
    const radius = 16.0;
    const iconSize = 46.0;
    const gap = 6.0;
    const fontSize = 13.0;
    final availableTileW = (maxWidth - hGap * (cols - 1)) / cols;
    final tileW = availableTileW.clamp(72.0, 88.0);
    final scaledLabel = fontSize * textScale;
    final extraH = scaledLabel > fontSize ? (scaledLabel - fontSize) * 1.45 : 0.0;
    final tileH = 94.0 + extraH;
    return ScanFamActionGridMetrics(
      columns: cols,
      tileWidth: tileW,
      tileHeight: tileH,
      horizontalSpacing: hGap,
      verticalSpacing: vGap,
      radius: radius,
      iconSize: iconSize,
      iconToLabelGap: gap,
      labelFontSize: fontSize,
      labelMaxLines: 1,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
    );
  }

  /// Option C Tools grid:
  /// 4 columns at standard phone widths, target 88 × 86 dp, 10 dp horizontal /
  /// 12 dp vertical gap, 16 dp corner radius, two-line labels, existing 36 dp icon
  /// container preserved. Adapts columns cleanly for narrow widths, tablets, and
  /// large accessibility text.
  factory ScanFamActionGridMetrics.tools({
    required double maxWidth,
    required double textScale,
  }) {
    const hGap = 10.0;
    const vGap = 12.0;
    const radius = 16.0;
    const iconSize = 36.0;
    const gap = 6.0;
    const fontSize = 10.5;
    int cols;
    if (textScale >= 1.5 || maxWidth < 300) {
      cols = 3;
    } else if (maxWidth >= 520) {
      // Keep tiles near the 88 dp target width on wide screens / tablets.
      cols = ((maxWidth + hGap) / (88.0 + hGap)).floor().clamp(4, 6);
    } else {
      cols = 4;
    }
    final tileW = (maxWidth - hGap * (cols - 1)) / cols;
    final scaledLine = fontSize * 1.15 * textScale;
    final extraH = textScale > 1.0 ? (scaledLine - fontSize * 1.15) * 2.2 : 0.0;
    final tileH = 86.0 + extraH;
    return ScanFamActionGridMetrics(
      columns: cols,
      tileWidth: tileW,
      tileHeight: tileH,
      horizontalSpacing: hGap,
      verticalSpacing: vGap,
      radius: radius,
      iconSize: iconSize,
      iconToLabelGap: gap,
      labelFontSize: fontSize,
      labelMaxLines: 2,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
    );
  }
}

/// Reusable Option C card displaying an existing [NIconTile] above its label
/// inside a rounded [NGlass] surface. Strictly preserves icon artwork, colours,
/// typography, light/dark/reduced-effects rendering, and tap/long-press actions.
class ScanFamActionTile extends StatelessWidget {
  const ScanFamActionTile({
    super.key,
    required this.sfIcon,
    required this.hue,
    required this.label,
    required this.metrics,
    this.onTap,
    this.onLongPress,
  });

  final String sfIcon;
  final NHue hue;
  final String label;
  final ScanFamActionGridMetrics metrics;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return Semantics(
      button: true,
      label: label,
      child: NGlass(
        radius: metrics.radius,
        height: metrics.tileHeight,
        padding: metrics.padding,
        onTap: onTap,
        onLongPress: onLongPress,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            NIconTile(sf: sfIcon, hue: hue, size: metrics.iconSize),
            SizedBox(height: metrics.iconToLabelGap),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: metrics.labelMaxLines,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: tk.textPrimary,
                fontSize: metrics.labelFontSize,
                fontWeight: FontWeight.w700,
                height: metrics.labelMaxLines > 1 ? 1.15 : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
