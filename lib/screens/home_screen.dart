import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../design/document_row.dart';
import '../design/tokens.dart';
import '../l10n.dart';
import '../store.dart';
import '../tools/tool_icon.dart';
import '../tools/tool_registry.dart';

/// Builds the deduplicated second-row shortcut IDs (Image to PDF, Open file, Scan ID, All tools).
List<String> resolveSecondaryHomeShortcuts(List<String> primaryIds) {
  final usedWorkflows = <String>{
    for (final id in primaryIds) _workflowKey(id),
  };
  const preferred = ['images_to_pdf', 'open_file', 'id_card'];
  const fallbacks = ['scan_qr', 'write_hand', 'solve_math', 'take_photo', 'scan_doc', 'protect_pdf'];

  final out = <String>[];
  for (final id in [...preferred, ...fallbacks]) {
    if (out.length >= 3) break;
    final wf = _workflowKey(id);
    if (!usedWorkflows.contains(wf)) {
      usedWorkflows.add(wf);
      out.add(id);
    }
  }
  out.add('all_tools');
  return out;
}

String _workflowKey(String id) => switch (id) {
      'import_photos' || 'images_to_pdf' => 'photos_import',
      _ => id,
    };

class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.recentDocs,
    required this.quickToolIds,
    required this.bottomClearance,
    required this.onOpenSettings,
    required this.onOpenTools,
    required this.onViewAllFiles,
    required this.onRunTool,
    required this.onEditQuickTools,
    required this.onShareDoc,
    required this.onOpenDoc,
    required this.docMenuBuilder,
  });

  final List<ScanDoc> recentDocs;
  final List<String> quickToolIds;
  final double bottomClearance;
  final VoidCallback onOpenSettings;
  final VoidCallback onOpenTools;
  final VoidCallback onViewAllFiles;
  final ValueChanged<ToolSpec> onRunTool;
  final VoidCallback onEditQuickTools;
  final ValueChanged<ScanDoc> onShareDoc;
  final ValueChanged<ScanDoc> onOpenDoc;
  final Widget Function(ScanDoc doc) docMenuBuilder;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final margin = w < 360 ? 14.0 : 16.0;
        final useTwoCols = w < 340 || textScale >= 1.5;
        final narrowRecent = w < 350;

        final row1Tools = [
          for (final id in quickToolIds) findToolById(id) ?? allTools.first,
        ];
        final row2Ids = resolveSecondaryHomeShortcuts(quickToolIds);

        Widget buildShortcutCell(String toolId, {required String label, required VoidCallback onTap}) =>
            _HomeCircleShortcut(
              toolId: toolId,
              label: label,
              onTap: onTap,
            );

        final row1Widgets = [
          for (final tool in row1Tools)
            buildShortcutCell(
              tool.id,
              label: t(tool.titleKey),
              onTap: () => onRunTool(tool),
            ),
        ];

        final row2Widgets = [
          for (final id in row2Ids)
            if (id == 'all_tools')
              buildShortcutCell(
                'all_tools',
                label: t('allToolsShort'),
                onTap: onOpenTools,
              )
            else
              () {
                final spec = findToolById(id) ?? allTools.first;
                return buildShortcutCell(
                  spec.id,
                  label: t(spec.titleKey),
                  onTap: () => onRunTool(spec),
                );
              }(),
        ];

        return SafeArea(
          bottom: false,
          child: ListView(
            padding: EdgeInsets.fromLTRB(margin, 10, margin, bottomClearance),
            children: [
              // Header: Compact app mark + localized Home title + Settings gear
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(9),
                    child: Image.asset('assets/icon.png', width: 32, height: 32),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      t('home'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.pageTitle(context).copyWith(
                        fontSize: 26,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: t('edit'),
                    onPressed: onEditQuickTools,
                    icon: Icon(Icons.tune_rounded, size: 22, color: tk.textSupporting),
                  ),
                  IconButton(
                    tooltip: t('settings'),
                    onPressed: onOpenSettings,
                    icon: const Icon(Icons.settings_outlined),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // 2x4 Illustrated Shortcuts (reflows to 2 columns on narrow / large text)
              _ShortcutGrid(
                items: [...row1Widgets, ...row2Widgets],
                columns: useTwoCols ? 2 : 4,
              ),
              const SizedBox(height: 16),

              // Grouped Recent Panel (22px top corners, #1E2433 dark / #FFFFFF light)
              Container(
                decoration: BoxDecoration(
                  color: tk.panel,
                  borderRadius: BorderRadius.circular(22),
                ),
                padding: const EdgeInsets.fromLTRB(16, 14, 12, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            t('recent'),
                            style: AppType.section(context).copyWith(
                              fontSize: 19,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (recentDocs.isNotEmpty)
                          TextButton(
                            onPressed: onViewAllFiles,
                            child: Text(t('viewAll')),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    if (recentDocs.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 8),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 58,
                              height: 58,
                              decoration: BoxDecoration(
                                color: tk.raised,
                                shape: BoxShape.circle,
                              ),
                              child: const Center(child: ToolIcon(toolId: 'scan_doc', size: 32)),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              t('recentEmptyTitle'),
                              textAlign: TextAlign.center,
                              style: AppType.toolTitle(context),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              t('recentEmptySub'),
                              textAlign: TextAlign.center,
                              style: AppType.metadata(context),
                            ),
                          ],
                        ),
                      )
                    else
                      for (var i = 0; i < recentDocs.length; i++) ...[
                        _RecentPanelRow(
                          doc: recentDocs[i],
                          narrow: narrowRecent,
                          onTap: () => onOpenDoc(recentDocs[i]),
                          onShare: () => onShareDoc(recentDocs[i]),
                          menu: docMenuBuilder(recentDocs[i]),
                        ),
                        if (i + 1 < recentDocs.length)
                          Divider(height: 1, color: tk.divider.withValues(alpha: 0.65)),
                      ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ShortcutGrid extends StatelessWidget {
  const _ShortcutGrid({required this.items, required this.columns});

  final List<Widget> items;
  final int columns;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < items.length; i += columns) {
      rows.add(
        Padding(
          padding: EdgeInsets.only(bottom: i + columns < items.length ? 12 : 0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var c = 0; c < columns; c++)
                Expanded(
                  child: i + c < items.length ? items[i + c] : const SizedBox.shrink(),
                ),
            ],
          ),
        ),
      );
    }
    return Column(children: rows);
  }
}

class _HomeCircleShortcut extends StatefulWidget {
  const _HomeCircleShortcut({
    required this.toolId,
    required this.label,
    required this.onTap,
  });

  final String toolId;
  final String label;
  final VoidCallback onTap;

  @override
  State<_HomeCircleShortcut> createState() => _HomeCircleShortcutState();
}

class _HomeCircleShortcutState extends State<_HomeCircleShortcut> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final reduce = shouldReduceMotion(context);
    Widget content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            color: tk.raised,
            shape: BoxShape.circle,
          ),
          child: Center(
            child: ToolIcon(toolId: widget.toolId, size: 32),
          ),
        ),
        const SizedBox(height: 7),
        Text(
          widget.label,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: tk.textPrimary,
            fontSize: 12.5,
            height: 1.25,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );

    if (!reduce) {
      content = AnimatedScale(
        scale: _pressed ? 0.95 : 1.0,
        duration: const Duration(milliseconds: 90),
        child: content,
      );
    }

    return Semantics(
      button: true,
      label: widget.label,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          widget.onTap();
        },
        onHighlightChanged: (v) {
          if (_pressed != v && mounted) setState(() => _pressed = v);
        },
        borderRadius: BorderRadius.circular(14),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 84),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            child: content,
          ),
        ),
      ),
    );
  }
}

class _RecentPanelRow extends StatelessWidget {
  const _RecentPanelRow({
    required this.doc,
    required this.narrow,
    required this.onTap,
    required this.onShare,
    required this.menu,
  });

  final ScanDoc doc;
  final bool narrow;
  final VoidCallback onTap;
  final VoidCallback onShare;
  final Widget menu;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final sizeText = formatBytes(doc.pdfSizeBytes);
    final meta = [
      formatPagesCount(doc.pages),
      formatDocDate(doc.created),
      if (sizeText.isNotEmpty) sizeText,
    ].join(' · ');

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Container(
                width: 44,
                height: 56,
                color: tk.raised,
                child: doc.locked
                    ? Icon(Icons.lock_outline_rounded, size: 20, color: tk.protect)
                    : (doc.thumb.existsSync()
                        ? Image.file(
                            doc.thumb,
                            fit: BoxFit.contain,
                            cacheWidth: 120,
                            errorBuilder: (_, _, _) =>
                                Icon(Icons.description_outlined, color: tk.textSupporting),
                          )
                        : Icon(Icons.description_outlined, color: tk.textSupporting)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    doc.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.toolTitle(context).copyWith(fontSize: 15.5),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    meta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.metadata(context),
                  ),
                ],
              ),
            ),
            if (!narrow && !doc.locked)
              IconButton(
                tooltip: t('shareBtn'),
                onPressed: onShare,
                icon: Icon(Icons.ios_share_rounded, size: 20, color: tk.textSupporting),
              ),
            menu,
          ],
        ),
      ),
    );
  }
}
