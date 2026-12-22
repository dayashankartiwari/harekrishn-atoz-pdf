import 'package:material_ui/material_ui.dart';

import 'glass_surface.dart';
import 'sf_icons.dart';
import 'tokens.dart';

/// Quick-action tile used in Home's 2x2 grid (min height 76, 44px tinted icon tile).
class ActionTile extends StatelessWidget {
  const ActionTile({
    super.key,
    required this.icon,
    this.iconName,
    required this.title,
    required this.roleColor,
    required this.onTap,
    this.onLongPress,
  });

  final IconData icon;

  /// Canvas icon name; drawn instead of [icon] when set.
  final String? iconName;
  final String title;
  final Color roleColor;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 76),
      child: GlassSurface(
        onTap: onTap,
        onLongPress: onLongPress,
        radius: AppRadius.card,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: roleColor.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(AppRadius.iconTile),
              ),
              child: iconName != null
                    ? SfIcon(iconName!, size: 24, color: roleColor)
                    : Icon(icon, size: 24, color: roleColor),
            ),
            const SizedBox(width: AppSpace.s12),
            Expanded(
              child: Text(
                title,
                style: AppType.toolTitle(context),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
