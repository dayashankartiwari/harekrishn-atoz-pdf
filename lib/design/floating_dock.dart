import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'glass_surface.dart';
import 'tokens.dart';

/// Floating glass bottom dock: Home · Files · Scan · Tools · Search.
/// Inset 16 horizontally, 10 above bottom safe area, body height 68,
/// central Scan button 56 with 10px rise, 5 equal touch columns.
class FloatingDock extends StatelessWidget {
  const FloatingDock({
    super.key,
    required this.currentIndex,
    required this.onSelect,
    required this.onScan,
    required this.labels,
    required this.scanLabel,
  });

  /// Tab index among [0: Home, 1: Files, 2: Tools, 3: Search].
  final int currentIndex;
  final ValueChanged<int> onSelect;
  final VoidCallback onScan;

  /// Labels for [Home, Files, Tools, Search].
  final List<String> labels;
  final String scanLabel;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final bottomPad = MediaQuery.paddingOf(context).bottom;
    final reduceMotion = shouldReduceMotion(context);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final dockHeight = textScale > 1.3 ? 76.0 : FloatingDockMetrics.bodyHeight;

    final items = [
      (0, Icons.home_outlined, Icons.home_rounded, labels[0]),
      (1, Icons.folder_outlined, Icons.folder_rounded, labels[1]),
      (-1, Icons.document_scanner_outlined, Icons.document_scanner_rounded, scanLabel),
      (2, Icons.grid_view_outlined, Icons.grid_view_rounded, labels[2]),
      (3, Icons.search_rounded, Icons.search_rounded, labels[3]),
    ];

    return Padding(
      padding: EdgeInsets.fromLTRB(
        FloatingDockMetrics.horizontalInset,
        0,
        FloatingDockMetrics.horizontalInset,
        FloatingDockMetrics.bottomGap + bottomPad,
      ),
      child: SizedBox(
        height: dockHeight + FloatingDockMetrics.rise,
        child: Stack(
          alignment: Alignment.bottomCenter,
          clipBehavior: Clip.none,
          children: [
            SizedBox(
              height: dockHeight,
              child: GlassSurface(
                level: GlassLevel.floating,
                radius: 999,
                elevatedShadow: true,
                child: Row(
                  children: [
                    for (final (idx, offIcon, onIcon, label) in items)
                      Expanded(
                        child: idx < 0
                            ? const SizedBox.expand()
                            : _DockTab(
                                label: label,
                                icon: currentIndex == idx ? onIcon : offIcon,
                                active: currentIndex == idx,
                                reduceMotion: reduceMotion,
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  onSelect(idx);
                                },
                              ),
                      ),
                  ],
                ),
              ),
            ),
            Positioned(
              top: 0,
              child: Semantics(
                button: true,
                label: scanLabel,
                child: Tooltip(
                  message: scanLabel,
                  child: Material(
                    color: tk.capture,
                    shape: const CircleBorder(),
                    elevation: 6,
                    shadowColor: tk.capture.withValues(alpha: 0.45),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () {
                        HapticFeedback.mediumImpact();
                        onScan();
                      },
                      child: SizedBox(
                        width: FloatingDockMetrics.scanButtonSize,
                        height: FloatingDockMetrics.scanButtonSize,
                        child: Icon(
                          Icons.document_scanner_rounded,
                          size: 26,
                          color: tk.onPrimary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DockTab extends StatelessWidget {
  const _DockTab({
    required this.label,
    required this.icon,
    required this.active,
    required this.reduceMotion,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool active;
  final bool reduceMotion;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return Semantics(
      selected: active,
      button: true,
      label: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Center(
          child: AnimatedContainer(
            duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: active ? tk.primary.withValues(alpha: 0.16) : Colors.transparent,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 22, color: active ? tk.primary : tk.textSupporting),
                const SizedBox(height: 2),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.nav(context, active: active),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
