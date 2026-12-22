import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n.dart';
import '../design/n_sheet.dart';
import '../design/n_widgets.dart';
import '../tools/tool_icon.dart';
import '../design/glass_surface.dart' show showGlassSheet;

/// Revision 04.1 Create action sheet opened by the central `+` button in the dock.
/// Contains only creation choices (no nested Tools link).
Future<void> showCreateSheet({
  required BuildContext context,
  required VoidCallback onScan,
  required VoidCallback onPhotosToPdf,
  required VoidCallback onOpenFile,
  required VoidCallback onIdCard,
}) {
  return showGlassSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            NSheetTitle(t('createNew')),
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
  Widget build(BuildContext context) => NSheetRow(
        icon: ToolIcon.iconById[toolId] ?? Icons.help_outline_rounded,
        hue: hueOfTool(toolId),
        title: title,
        subtitle: subtitle,
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
      );
}
