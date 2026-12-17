import 'package:material_ui/material_ui.dart';

import 'glass_surface.dart';
import 'tokens.dart';

/// Modal progress sheet for real multi-step work with optional cancellation.
class ProgressSheet extends StatelessWidget {
  const ProgressSheet({
    super.key,
    required this.title,
    required this.status,
    this.progress,
    this.onCancel,
    this.cancelLabel = 'Cancel',
  });

  final String title;
  final String status;
  final double? progress;
  final VoidCallback? onCancel;
  final String cancelLabel;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return PopScope(
      canPop: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpace.s16,
          AppSpace.s16,
          AppSpace.s16,
          AppSpace.s16 + MediaQuery.paddingOf(context).bottom,
        ),
        child: GlassSurface(
          level: GlassLevel.floating,
          radius: AppRadius.sheet,
          elevatedShadow: true,
          padding: const EdgeInsets.all(AppSpace.s20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: AppType.section(context)),
              const SizedBox(height: AppSpace.s8),
              Text(status, style: AppType.metadata(context)),
              const SizedBox(height: AppSpace.s16),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 6,
                  backgroundColor: tk.raised,
                  valueColor: AlwaysStoppedAnimation(tk.primary),
                ),
              ),
              if (onCancel != null) ...[
                const SizedBox(height: AppSpace.s16),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton(onPressed: onCancel, child: Text(cancelLabel)),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
