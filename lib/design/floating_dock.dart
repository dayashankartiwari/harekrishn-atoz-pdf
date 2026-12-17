import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'glass_surface.dart';
import 'tokens.dart';

/// Revision 04 floating glass dock: Home · Create (+) · Files.
class FloatingDock extends StatelessWidget {
  const FloatingDock({
    super.key,
    required this.currentIndex,
    required this.onSelect,
    required this.onCreate,
    required this.homeLabel,
    required this.filesLabel,
    required this.createLabel,
  });

  /// Tab index among [0: Home, 1: Files].
  final int currentIndex;
  final ValueChanged<int> onSelect;
  final VoidCallback onCreate;
  final String homeLabel;
  final String filesLabel;
  final String createLabel;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final bottomPad = MediaQuery.paddingOf(context).bottom;
    final reduceMotion = shouldReduceMotion(context);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final dockHeight = textScale > 1.3 ? 72.0 : 64.0;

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
                    Expanded(
                      child: _DockTab(
                        label: homeLabel,
                        icon: currentIndex == 0
                            ? Icons.home_rounded
                            : Icons.home_outlined,
                        active: currentIndex == 0,
                        reduceMotion: reduceMotion,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          onSelect(0);
                        },
                      ),
                    ),
                    const SizedBox(width: 76),
                    Expanded(
                      child: _DockTab(
                        label: filesLabel,
                        icon: currentIndex == 1
                            ? Icons.folder_rounded
                            : Icons.folder_outlined,
                        active: currentIndex == 1,
                        reduceMotion: reduceMotion,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          onSelect(1);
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
                label: createLabel,
                child: Tooltip(
                  message: createLabel,
                  child: Material(
                    color: tk.capture,
                    shape: const CircleBorder(),
                    elevation: 4,
                    shadowColor: Colors.black.withValues(alpha: 0.35),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () {
                        HapticFeedback.mediumImpact();
                        onCreate();
                      },
                      child: SizedBox(
                        width: FloatingDockMetrics.scanButtonSize,
                        height: FloatingDockMetrics.scanButtonSize,
                        child: const Icon(
                          Icons.add_rounded,
                          color: Colors.white,
                          size: 30,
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
    final fg = active ? tk.primary : tk.textSupporting;
    return Semantics(
      selected: active,
      button: true,
      label: label,
      child: InkWell(
        borderRadius: BorderRadius.circular(28),
        onTap: onTap,
        child: Center(
          child: AnimatedContainer(
            duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
            decoration: BoxDecoration(
              color: active ? tk.primary.withValues(alpha: 0.14) : Colors.transparent,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 22, color: fg),
                const SizedBox(height: 2),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.nav(context, active: active).copyWith(
                    color: fg,
                    fontSize: 11.5,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
