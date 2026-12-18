import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// Full-width bottom navigation bar: Home · Files · Camera · Tools · Settings.
class FloatingDock extends StatelessWidget {
  const FloatingDock({
    super.key,
    required this.currentIndex,
    required this.onSelect,
    required this.onCreate,
    required this.homeLabel,
    required this.filesLabel,
    required this.toolsLabel,
    required this.cameraLabel,
    required this.settingsLabel,
  });

  /// Tab index among [0: Home, 1: Files, 2: Tools, 3: Settings].
  final int currentIndex;
  final ValueChanged<int> onSelect;
  final VoidCallback onCreate;
  final String homeLabel;
  final String filesLabel;
  final String toolsLabel;
  final String cameraLabel;
  final String settingsLabel;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final bottomPad = MediaQuery.paddingOf(context).bottom;
    final reduceMotion = shouldReduceMotion(context);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final barHeight = textScale > 1.3 ? 72.0 : 66.0;

    return Container(
      decoration: BoxDecoration(
        color: tk.panel,
        border: Border(top: BorderSide(color: tk.divider)),
      ),
      padding: EdgeInsets.only(bottom: bottomPad),
      child: SizedBox(
        height: barHeight,
        child: Row(
          children: [
            Expanded(
              child: _NavTab(
                label: homeLabel,
                icon: Icons.home_outlined,
                active: currentIndex == 0,
                reduceMotion: reduceMotion,
                onTap: () {
                  HapticFeedback.selectionClick();
                  onSelect(0);
                },
              ),
            ),
            Expanded(
              child: _NavTab(
                label: filesLabel,
                icon: Icons.folder_outlined,
                active: currentIndex == 1,
                reduceMotion: reduceMotion,
                onTap: () {
                  HapticFeedback.selectionClick();
                  onSelect(1);
                },
              ),
            ),
            Semantics(
              button: true,
              label: cameraLabel,
              child: Tooltip(
                message: cameraLabel,
                child: Material(
                  color: Colors.transparent,
                  shape: const CircleBorder(),
                  elevation: 2,
                  shadowColor: const Color(0xFF4338E0).withValues(alpha: 0.25),
                  child: Ink(
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFF4338E0), Color(0xFF2621B8)],
                      ),
                    ),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () {
                        HapticFeedback.mediumImpact();
                        onCreate();
                      },
                      child: const SizedBox(
                        width: FloatingDockMetrics.scanButtonSize,
                        height: FloatingDockMetrics.scanButtonSize,
                        child: Icon(
                          Icons.camera_alt_outlined,
                          color: Colors.white,
                          size: 25,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: _NavTab(
                label: toolsLabel,
                icon: Icons.grid_view_outlined,
                active: currentIndex == 2,
                reduceMotion: reduceMotion,
                onTap: () {
                  HapticFeedback.selectionClick();
                  onSelect(2);
                },
              ),
            ),
            Expanded(
              child: _NavTab(
                label: settingsLabel,
                icon: Icons.settings_outlined,
                active: currentIndex == 3,
                reduceMotion: reduceMotion,
                onTap: () {
                  HapticFeedback.selectionClick();
                  onSelect(3);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavTab extends StatelessWidget {
  const _NavTab({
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
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          child: Center(
            child: AnimatedOpacity(
              duration: reduceMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 140),
              opacity: 1.0,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 23, color: fg),
                  const SizedBox(height: 3),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.nav(context, active: active).copyWith(
                      color: fg,
                      fontSize: 12,
                      fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
