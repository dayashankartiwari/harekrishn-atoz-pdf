import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// Standard tool row: 14px H / 12px V padding, 44px icon tile, 12px gap,
/// flexible title & wrapping subtitle, 8px gap, 20px trailing chevron.
class ToolRow extends StatelessWidget {
  const ToolRow({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.roleColor,
    required this.onTap,
    this.onLongPress,
    this.pinned = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color roleColor;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final bool pinned;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 76),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppRadius.iconTile),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      roleColor.withValues(alpha: 0.28),
                      roleColor.withValues(alpha: 0.07),
                    ],
                  ),
                  border: Border.all(color: roleColor.withValues(alpha: 0.32)),
                ),
                child: Icon(icon, size: 24, color: roleColor),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(title, style: AppType.toolTitle(context)),
                        ),
                        if (pinned) ...[
                          const SizedBox(width: 6),
                          Icon(Icons.star_rounded, size: 16, color: tk.protect),
                        ],
                      ],
                    ),
                    if (subtitle.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(subtitle, style: AppType.metadata(context)),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.chevron_right_rounded, size: 20, color: tk.textSupporting),
            ],
          ),
        ),
      ),
    );
  }
}
