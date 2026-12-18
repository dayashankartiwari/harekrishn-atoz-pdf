import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';
import '../l10n.dart';
import '../tools/tool_icon.dart';

/// Revision 04.1 Create action sheet opened by the central `+` button in the dock.
/// Contains only creation choices (no nested Tools link).
Future<void> showCreateSheet({
  required BuildContext context,
  required VoidCallback onScan,
  required VoidCallback onPhotosToPdf,
  required VoidCallback onOpenFile,
  required VoidCallback onIdCard,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: AppTokens.of(context).panel,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.sheet)),
    ),
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(AppSpace.s16, 0, AppSpace.s16, AppSpace.s16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: Text(t('createNew'), style: AppType.section(ctx)),
            ),
            const SizedBox(height: 8),
            _CreateActionTile(
              toolId: 'scan_doc',
              title: t('scanDocument'),
              subtitle: t('toolSubScanDoc'),
              onTap: () {
                Navigator.pop(ctx);
                onScan();
              },
            ),
            _CreateActionTile(
              toolId: 'import_photos',
              title: t('photosToPdf'),
              subtitle: t('toolSubImagesToPdf'),
              onTap: () {
                Navigator.pop(ctx);
                onPhotosToPdf();
              },
            ),
            _CreateActionTile(
              toolId: 'open_file',
              title: t('openFileTitle'),
              subtitle: t('openFileSub'),
              onTap: () {
                Navigator.pop(ctx);
                onOpenFile();
              },
            ),
            _CreateActionTile(
              toolId: 'id_card',
              title: t('idCard'),
              subtitle: t('toolSubIdCard'),
              onTap: () {
                Navigator.pop(ctx);
                onIdCard();
              },
            ),
          ],
        ),
      ),
    ),
  );
}

class _CreateActionTile extends StatelessWidget {
  const _CreateActionTile({
    required this.toolId,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final String toolId;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return ListTile(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      leading: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: tk.raised,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Center(child: ToolIcon(toolId: toolId, size: 28)),
      ),
      title: Text(title, style: AppType.toolTitle(context)),
      subtitle: Text(
        subtitle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppType.metadata(context),
      ),
      trailing: Icon(Icons.chevron_right_rounded, color: tk.textSupporting),
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
    );
  }
}
