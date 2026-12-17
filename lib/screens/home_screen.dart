import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../design/brand_mark.dart';
import '../design/document_row.dart';
import '../design/tokens.dart';
import '../l10n.dart';
import '../store.dart';
import '../tools/tool_icon.dart';
import '../tools/tool_registry.dart';

/// Revision 04.1 Home screen:
/// Header (BrandMark + title + Search + Settings),
/// ONE row of 4 actions: 3 customizable Quick Actions + permanent fixed "More",
/// and Recent Documents with compact empty guidance.
class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.recentDocs,
    required this.quickToolIds,
    required this.bottomClearance,
    required this.onOpenSearch,
    required this.onOpenSettings,
    required this.onOpenTools,
    required this.onViewAllFiles,
    required this.onRunTool,
    required this.onShareDoc,
    required this.onOpenDoc,
    required this.docMenuBuilder,
  });

  final List<ScanDoc> recentDocs;
  final List<String> quickToolIds;
  final double bottomClearance;
  final VoidCallback onOpenSearch;
  final VoidCallback onOpenSettings;
  final VoidCallback onOpenTools;
  final VoidCallback onViewAllFiles;
  final ValueChanged<ToolSpec> onRunTool;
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
        final margin = pageHorizontalMargin(w);
        final useTwoCols = w < 340 || textScale >= 1.5;
        final narrowRecent = w < 350;

        // First 3 customizable slots + permanent fixed 4th "More" button.
        final tools = [
          for (final id in quickToolIds.take(3)) findToolById(id) ?? allTools.first,
        ];

        final shortcutItems = [
          for (final tool in tools)
            _HomeQuickAction(
              toolId: tool.id,
              label: t(tool.titleKey),
              onTap: () => onRunTool(tool),
            ),
          _HomeQuickAction(
            toolId: 'all_tools',
            label: t('more'),
            onTap: onOpenTools,
          ),
        ];

        return SafeArea(
          bottom: false,
          child: ListView(
            padding: EdgeInsets.fromLTRB(margin, 10, margin, bottomClearance),
            children: [
              // Header: Brand mark + App title + Search + Settings
              Row(
                children: [
                  const BrandMark(size: 32, framed: true),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Harekrishn AtoZ PDF',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.section(context).copyWith(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: t('search'),
                    onPressed: onOpenSearch,
                    icon: const Icon(Icons.search_rounded),
                  ),
                  IconButton(
                    tooltip: t('settings'),
                    onPressed: onOpenSettings,
                    icon: const Icon(Icons.settings_outlined),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Quick actions: Scan · Photos to PDF · Merge · More
              _ShortcutGrid(
                items: shortcutItems,
                columns: useTwoCols ? 2 : 4,
              ),
              const SizedBox(height: 18),

              // Recent documents on one continuous contrasting surface (#191E29 dark / #FFFFFF light)
              Container(
                decoration: BoxDecoration(
                  color: tk.panel,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: tk.glassBorder),
                ),
                padding: const EdgeInsets.fromLTRB(16, 14, 14, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            t('recentDocuments'),
                            style: AppType.section(context).copyWith(
                              fontSize: 17.5,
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
                        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 4),
                        child: Row(
                          children: [
                            const ToolIcon(toolId: 'scan_doc', size: 32),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(t('recentEmptyTitle'), style: AppType.toolTitle(context)),
                                  const SizedBox(height: 2),
                                  Text(t('recentEmptySub'), style: AppType.metadata(context)),
                                ],
                              ),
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
                          Divider(height: 1, color: tk.divider.withValues(alpha: 0.6)),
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
          padding: EdgeInsets.only(bottom: i + columns < items.length ? 10 : 0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var c = 0; c < columns; c++) ...[
                if (c > 0) const SizedBox(width: 10),
                Expanded(
                  child: i + c < items.length ? items[i + c] : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        ),
      );
    }
    return Column(children: rows);
  }
}

class _HomeQuickAction extends StatefulWidget {
  const _HomeQuickAction({
    required this.toolId,
    required this.label,
    required this.onTap,
  });

  final String toolId;
  final String label;
  final VoidCallback onTap;

  @override
  State<_HomeQuickAction> createState() => _HomeQuickActionState();
}

class _HomeQuickActionState extends State<_HomeQuickAction> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final reduce = shouldReduceMotion(context);
    Widget card = Container(
      constraints: const BoxConstraints(minHeight: 90),
      decoration: BoxDecoration(
        color: tk.raised,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: tk.glassBorder),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          ToolIcon(toolId: widget.toolId, size: 32),
          const SizedBox(height: 7),
          Text(
            widget.label,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: tk.textPrimary,
              fontSize: 12,
              height: 1.2,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );

    if (!reduce) {
      card = AnimatedScale(
        scale: _pressed ? 0.95 : 1.0,
        duration: const Duration(milliseconds: 90),
        child: card,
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
        borderRadius: BorderRadius.circular(17),
        child: card,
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
