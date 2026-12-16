import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../design/document_row.dart';
import '../design/empty_state.dart';
import '../design/tokens.dart';
import '../l10n.dart';
import '../store.dart';
import '../tools/tool_registry.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.recentDocs,
    required this.quickToolIds,
    required this.bottomClearance,
    required this.onOpenSettings,
    required this.onRunTool,
    required this.onEditQuickTools,
    required this.onImportPhotos,
    required this.onImportFiles,
    required this.onScan,
    required this.onViewAllFiles,
    required this.onOpenDoc,
    required this.onToggleFavourite,
    required this.docMenuBuilder,
  });

  final List<ScanDoc> recentDocs;
  final List<String> quickToolIds;
  final double bottomClearance;
  final VoidCallback onOpenSettings;
  final ValueChanged<ToolSpec> onRunTool;
  final VoidCallback onEditQuickTools;
  final VoidCallback onImportPhotos;
  final VoidCallback onImportFiles;
  final VoidCallback onScan;
  final VoidCallback onViewAllFiles;
  final ValueChanged<ScanDoc> onOpenDoc;
  final ValueChanged<ScanDoc> onToggleFavourite;
  final Widget Function(ScanDoc doc) docMenuBuilder;

  void _showImportSheet(BuildContext context) {
    final tk = AppTokens.of(context);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(Icons.photo_library_outlined, color: tk.primary),
              title: Text(t('choosePhotosCta')),
              onTap: () {
                Navigator.pop(ctx);
                onImportPhotos();
              },
            ),
            ListTile(
              leading: Icon(Icons.folder_open_outlined, color: tk.primary),
              title: Text(t('openFileTitle')),
              onTap: () {
                Navigator.pop(ctx);
                onImportFiles();
              },
            ),
            const SizedBox(height: AppSpace.s8),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final margin = pageHorizontalMargin(w);
        final useTwoCols = w < 340 || textScale >= 1.5;

        final tools = [
          for (final id in quickToolIds) findToolById(id) ?? allTools.first,
        ];

        return SafeArea(
          bottom: false,
          child: ListView(
            padding: EdgeInsets.fromLTRB(margin, AppSpace.s12, margin, bottomClearance),
            children: [
              // Header: Product mark + title + Settings gear
              Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: tk.primary.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(Icons.document_scanner_rounded, size: 19, color: tk.primary),
                  ),
                  const SizedBox(width: AppSpace.s12),
                  Expanded(
                    child: Semantics(
                      label: 'Harekrishn AtoZ PDF',
                      child: Text(
                        'Harekrishn AtoZ PDF',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.section(context).copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: t('settings'),
                    onPressed: onOpenSettings,
                    icon: const Icon(Icons.settings_outlined),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.s16),

              // Quick tools header + overflow edit
              Row(
                children: [
                  Expanded(child: Text(t('quickTools'), style: AppType.section(context))),
                  IconButton(
                    tooltip: t('edit'),
                    onPressed: onEditQuickTools,
                    icon: Icon(Icons.tune_rounded, size: 20, color: tk.textSupporting),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.s8),

              if (useTwoCols)
                Column(
                  children: [
                    for (var row = 0; row < tools.length; row += 2) ...[
                      Row(
                        children: [
                          Expanded(
                            child: _HomeShortcutItem(
                              tool: tools[row],
                              onTap: () => onRunTool(tools[row]),
                            ),
                          ),
                          const SizedBox(width: AppSpace.s8),
                          Expanded(
                            child: row + 1 < tools.length
                                ? _HomeShortcutItem(
                                    tool: tools[row + 1],
                                    onTap: () => onRunTool(tools[row + 1]),
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ),
                      if (row + 2 < tools.length) const SizedBox(height: AppSpace.s12),
                    ],
                  ],
                )
              else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final tool in tools)
                      Expanded(
                        child: _HomeShortcutItem(
                          tool: tool,
                          onTap: () => onRunTool(tool),
                        ),
                      ),
                  ],
                ),

              const SizedBox(height: AppSpace.s16),

              // Single clean Import action
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => _showImportSheet(context),
                  icon: const Icon(Icons.add_photo_alternate_outlined, size: 20),
                  label: Text(t('importAction')),
                ),
              ),
              const SizedBox(height: AppSpace.s24),

              // Recent files + View all
              Row(
                children: [
                  Expanded(child: Text(t('recentFiles'), style: AppType.section(context))),
                  if (recentDocs.isNotEmpty)
                    TextButton(
                      onPressed: onViewAllFiles,
                      child: Text(t('viewAll')),
                    ),
                ],
              ),
              const SizedBox(height: AppSpace.s4),
              if (recentDocs.isEmpty)
                EmptyState(
                  icon: Icons.picture_as_pdf_outlined,
                  title: t('firstPdfTitle'),
                  subtitle: t('firstPdfSub'),
                  primaryLabel: t('scanPageCta'),
                  onPrimary: onScan,
                  secondaryLabel: t('importFileCta'),
                  onSecondary: () => _showImportSheet(context),
                )
              else
                for (var i = 0; i < recentDocs.length; i++) ...[
                  DocumentRow(
                    doc: recentDocs[i],
                    pagesLabel: t('pagesWord'),
                    flat: true,
                    onTap: () => onOpenDoc(recentDocs[i]),
                    onToggleFavourite: () => onToggleFavourite(recentDocs[i]),
                    trailing: docMenuBuilder(recentDocs[i]),
                  ),
                  if (i + 1 < recentDocs.length)
                    Divider(height: 1, color: tk.divider.withValues(alpha: 0.7)),
                ],
            ],
          ),
        );
      },
    );
  }
}

class _HomeShortcutItem extends StatelessWidget {
  const _HomeShortcutItem({required this.tool, required this.onTap});

  final ToolSpec tool;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final color = tool.resolveColor(tk);
    return InkWell(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      borderRadius: BorderRadius.circular(14),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 72),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(tool.icon, size: 24, color: color),
              ),
              const SizedBox(height: 6),
              Text(
                t(tool.titleKey),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppType.metadata(context).copyWith(
                  color: tk.textPrimary,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
