import 'package:material_ui/material_ui.dart';

import 'glass_surface.dart';
import 'sf_icons.dart';
import 'tokens.dart';

/// Calm empty-state card with an action-oriented prompt.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    this.icon,
    this.sf,
    required this.title,
    required this.subtitle,
    this.primaryLabel,
    this.onPrimary,
    this.secondaryLabel,
    this.onSecondary,
  });

  final IconData? icon;
  final String? sf;
  final String title;
  final String subtitle;
  final String? primaryLabel;
  final VoidCallback? onPrimary;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return GlassSurface(
      padding: const EdgeInsets.all(AppSpace.s24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: tk.primary.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(16),
            ),
            child: sf != null ? SfIcon(sf!, size: 28, color: tk.primary) : Icon(icon, size: 28, color: tk.primary),
          ),
          const SizedBox(height: AppSpace.s16),
          Text(title, style: AppType.section(context), textAlign: TextAlign.center),
          const SizedBox(height: AppSpace.s8),
          Text(subtitle, style: AppType.metadata(context), textAlign: TextAlign.center),
          if (primaryLabel != null || secondaryLabel != null) ...[
            const SizedBox(height: AppSpace.s20),
            Wrap(
              spacing: AppSpace.s12,
              runSpacing: AppSpace.s8,
              alignment: WrapAlignment.center,
              children: [
                if (primaryLabel != null && onPrimary != null)
                  FilledButton(onPressed: onPrimary, child: Text(primaryLabel!)),
                if (secondaryLabel != null && onSecondary != null)
                  OutlinedButton(onPressed: onSecondary, child: Text(secondaryLabel!)),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
