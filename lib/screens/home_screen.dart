import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../design/brand_mark.dart';
import '../design/document_row.dart';
import '../design/tokens.dart';
import '../l10n.dart';
import '../store.dart';
import '../tools/tool_icon.dart';
import '../tools/tool_registry.dart';

enum HomeLibraryTab { recent, favourites, folders }

/// Revision 05 Home screen:
/// - Midnight navy header: AZ mark + AtoZ PDF + Search + Settings
/// - 2x4 illustrated rounded-square shortcuts (7 customizable + fixed 8th "More")
/// - One continuous library panel with Recent / Favourites / Folders tabs,
///   cyan selected underline, remembered list/grid toggle, thumbnails, star & menu.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.allDocs,
    required this.quickToolIds,
    required this.bottomClearance,
    required this.isGridView,
    required this.onToggleViewMode,
    required this.onOpenSearch,
    required this.onOpenSettings,
    required this.onOpenTools,
    required this.onOpenFolder,
    required this.onRunTool,
    required this.onToggleFavourite,
    required this.onOpenDoc,
    required this.docMenuBuilder,
  });

  final List<ScanDoc> allDocs;
  final List<String> quickToolIds;
  final double bottomClearance;
  final bool isGridView;
  final VoidCallback onToggleViewMode;
  final VoidCallback onOpenSearch;
  final VoidCallback onOpenSettings;
  final VoidCallback onOpenTools;
  final ValueChanged<String> onOpenFolder;
  final ValueChanged<ToolSpec> onRunTool;
  final ValueChanged<ScanDoc> onToggleFavourite;
  final ValueChanged<ScanDoc> onOpenDoc;
  final Widget Function(ScanDoc doc) docMenuBuilder;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  HomeLibraryTab _libTab = HomeLibraryTab.recent;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final margin = pageHorizontalMargin(w);
        final useTwoCols = w < 340 || textScale >= 1.5;

        final tools = [
          for (final id in widget.quickToolIds.take(7)) findToolById(id) ?? allTools.first,
        ];

        final shortcutItems = [
          for (final tool in tools)
            _HomeQuickAction(
              toolId: tool.id,
              label: t(tool.titleKey),
              onTap: () => widget.onRunTool(tool),
            ),
          _HomeQuickAction(
            toolId: 'all_tools',
            label: t('more'),
            onTap: widget.onOpenTools,
          ),
        ];

        final visibleDocs = switch (_libTab) {
          HomeLibraryTab.recent => widget.allDocs.where((d) => !d.locked).take(6).toList(),
          HomeLibraryTab.favourites =>
            widget.allDocs.where((d) => d.favourite && !d.locked).toList(),
          HomeLibraryTab.folders => const <ScanDoc>[],
        };
        final folders = Store.folders();

        return Column(
          children: [
            // Midnight navy header
            Container(
              color: const Color(0xFF081A38),
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(margin, 8, margin - 6, 10),
                  child: Row(
                    children: [
                      const BrandMark(size: 38, framed: true),
                      const SizedBox(width: 11),
                      const Expanded(
                        child: Text(
                          'AtoZ PDF',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Color(0xFFF5F7FF),
                            fontSize: 20,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.2,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: t('search'),
                        color: const Color(0xFFF5F7FF),
                        onPressed: widget.onOpenSearch,
                        icon: const Icon(Icons.search_rounded),
                      ),
                      IconButton(
                        tooltip: t('settings'),
                        color: const Color(0xFFF5F7FF),
                        onPressed: widget.onOpenSettings,
                        icon: const Icon(Icons.settings_outlined),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              child: ListView(
                padding: EdgeInsets.fromLTRB(margin, 12, margin, widget.bottomClearance),
                children: [
                  // 2x4 illustrated shortcuts
                  _ShortcutGrid(
                    items: shortcutItems,
                    columns: useTwoCols ? 2 : 4,
                  ),
                  const SizedBox(height: 16),

                  // Continuous library panel (Recent · Favourites · Folders + list/grid toggle)
                  Container(
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF152C56) : const Color(0xFFFFFFFF),
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.14)
                            : tk.glassBorder,
                      ),
                      boxShadow: isDark
                          ? null
                          : [
                              BoxShadow(
                                color: const Color(0xFF0A1D3D).withValues(alpha: 0.06),
                                blurRadius: 16,
                                offset: const Offset(0, 6),
                              ),
                            ],
                    ),
                    padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  children: [
                                    _LibraryTabBtn(
                                      label: t('recent'),
                                      active: _libTab == HomeLibraryTab.recent,
                                      onTap: () => setState(() => _libTab = HomeLibraryTab.recent),
                                    ),
                                    const SizedBox(width: 14),
                                    _LibraryTabBtn(
                                      label: t('favourites'),
                                      active: _libTab == HomeLibraryTab.favourites,
                                      onTap: () => setState(() => _libTab = HomeLibraryTab.favourites),
                                    ),
                                    const SizedBox(width: 14),
                                    _LibraryTabBtn(
                                      label: t('folders'),
                                      active: _libTab == HomeLibraryTab.folders,
                                      onTap: () => setState(() => _libTab = HomeLibraryTab.folders),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: widget.isGridView ? t('listView') : t('gridView'),
                              onPressed: widget.onToggleViewMode,
                              icon: Icon(
                                widget.isGridView
                                    ? Icons.view_list_rounded
                                    : Icons.grid_view_rounded,
                                size: 21,
                                color: tk.textSupporting,
                              ),
                            ),
                          ],
                        ),
                        Divider(height: 1, color: tk.divider.withValues(alpha: 0.7)),
                        const SizedBox(height: 6),
                        if (_libTab == HomeLibraryTab.folders) ...[
                          ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                            leading: Icon(Icons.lock_outline_rounded, color: tk.protect),
                            title: Text(t('safe'), style: AppType.toolTitle(context)),
                            trailing: Icon(Icons.chevron_right_rounded, color: tk.textSupporting),
                            onTap: () => widget.onOpenFolder(Store.safeFolder),
                          ),
                          for (final f in folders.where((f) => f != Store.safeFolder))
                            ListTile(
                              contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                              leading: Icon(Icons.folder_outlined, color: tk.primary),
                              title: Text(f, style: AppType.toolTitle(context)),
                              trailing:
                                  Icon(Icons.chevron_right_rounded, color: tk.textSupporting),
                              onTap: () => widget.onOpenFolder(f),
                            ),
                        ] else if (visibleDocs.isEmpty) ...[
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 6),
                            child: Row(
                              children: [
                                const ToolIcon(toolId: 'scan_doc', size: 42),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(t('recentEmptyTitle'), style: AppType.toolTitle(context)),
                                      const SizedBox(height: 3),
                                      Text(t('recentEmptySub'), style: AppType.metadata(context)),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ] else if (widget.isGridView) ...[
                          GridView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            padding: const EdgeInsets.only(top: 6, right: 4),
                            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 2,
                              crossAxisSpacing: 10,
                              mainAxisSpacing: 10,
                              childAspectRatio: 0.78,
                            ),
                            itemCount: visibleDocs.length,
                            itemBuilder: (_, i) {
                              final d = visibleDocs[i];
                              return InkWell(
                                onTap: () => widget.onOpenDoc(d),
                                borderRadius: BorderRadius.circular(14),
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: tk.raised,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(color: tk.glassBorder),
                                  ),
                                  padding: const EdgeInsets.all(8),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                    children: [
                                      Expanded(
                                        child: ClipRRect(
                                          borderRadius: BorderRadius.circular(10),
                                          child: Container(
                                            color: tk.canvas,
                                            child: d.thumb.existsSync()
                                                ? Image.file(d.thumb, fit: BoxFit.cover, cacheWidth: 220)
                                                : Icon(Icons.description_outlined,
                                                    color: tk.textSupporting),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        d.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppType.toolTitle(context).copyWith(fontSize: 13.5),
                                      ),
                                      Text(
                                        formatPagesCount(d.pages),
                                        style: AppType.metadata(context).copyWith(fontSize: 11.5),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ] else ...[
                          for (var i = 0; i < visibleDocs.length; i++) ...[
                            _RecentPanelRow(
                              doc: visibleDocs[i],
                              onTap: () => widget.onOpenDoc(visibleDocs[i]),
                              onToggleStar: () => widget.onToggleFavourite(visibleDocs[i]),
                              menu: widget.docMenuBuilder(visibleDocs[i]),
                            ),
                            if (i + 1 < visibleDocs.length)
                              Divider(height: 1, color: tk.divider.withValues(alpha: 0.55)),
                          ],
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _LibraryTabBtn extends StatelessWidget {
  const _LibraryTabBtn({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return InkWell(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                color: active ? tk.textPrimary : tk.textSupporting,
                fontSize: 14.5,
                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
            const SizedBox(height: 5),
            AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              height: 2.5,
              width: active ? 28 : 0,
              decoration: BoxDecoration(
                color: tk.primary,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ],
        ),
      ),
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
    Widget card = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ToolIcon(toolId: widget.toolId, size: 58),
        const SizedBox(height: 7),
        Text(
          widget.label,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: tk.textPrimary,
            fontSize: 12.5,
            height: 1.2,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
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
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
          child: card,
        ),
      ),
    );
  }
}

class _RecentPanelRow extends StatelessWidget {
  const _RecentPanelRow({
    required this.doc,
    required this.onTap,
    required this.onToggleStar,
    required this.menu,
  });

  final ScanDoc doc;
  final VoidCallback onTap;
  final VoidCallback onToggleStar;
  final Widget menu;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final sizeText = formatBytes(doc.pdfSizeBytes);
    final meta = [
      formatPagesCount(doc.pages),
      if (sizeText.isNotEmpty) sizeText,
    ].join(' · ');

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(9),
              child: Container(
                width: 50,
                height: 64,
                color: tk.raised,
                child: doc.thumb.existsSync()
                    ? Image.file(
                        doc.thumb,
                        fit: BoxFit.contain,
                        cacheWidth: 160,
                        errorBuilder: (_, _, _) =>
                            Icon(Icons.description_outlined, color: tk.textSupporting),
                      )
                    : Icon(Icons.description_outlined, color: tk.textSupporting),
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
                    style: AppType.toolTitle(context).copyWith(fontSize: 15),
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
            IconButton(
              tooltip: doc.favourite ? t('unfavourite') : t('favouriteAction'),
              onPressed: onToggleStar,
              icon: Icon(
                doc.favourite ? Icons.star_rounded : Icons.star_outline_rounded,
                size: 21,
                color: doc.favourite ? tk.protect : tk.textSupporting,
              ),
            ),
            menu,
          ],
        ),
      ),
    );
  }
}
