import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../design/document_row.dart';
import '../design/tokens.dart';
import '../design/v2_header.dart';
import '../l10n.dart';
import '../store.dart';
import '../tools/tool_icon.dart';
import '../tools/tool_registry.dart';

enum HomeLibraryTab { recent, favourites, folders }

/// V2 Milestone 1 `My files` destination (following board 00):
/// - Brand + Search + Settings header
/// - "My files" title
/// - 3-column Import / Merge / Compress shortcuts
/// - Recent selector (Recent / Favourites / Folders / Safe) + separate List/Grid toggle
/// - Real first-page previews, filename, "PDF · size · date", and overflow menu
/// - Empty state offering Import, plus loading & retry states.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.allDocs,
    required this.quickToolIds,
    required this.bottomClearance,
    required this.isGridView,
    required this.onToggleViewMode,
    required this.onOpenSearch,
    required this.onOpenTools,
    required this.onOpenFolder,
    required this.onRunTool,
    required this.onToggleFavourite,
    required this.onOpenDoc,
    required this.docMenuBuilder,
    this.onImport,
    this.isLoading = false,
    this.loadError,
    this.onRetry,
  });

  final List<ScanDoc> allDocs;
  final List<String> quickToolIds;
  final double bottomClearance;
  final bool isGridView;
  final VoidCallback onToggleViewMode;
  final VoidCallback onOpenSearch;
  final VoidCallback onOpenTools;
  final ValueChanged<String> onOpenFolder;
  final ValueChanged<ToolSpec> onRunTool;
  final ValueChanged<ScanDoc> onToggleFavourite;
  final ValueChanged<ScanDoc> onOpenDoc;
  final Widget Function(ScanDoc doc) docMenuBuilder;
  final VoidCallback? onImport;
  final bool isLoading;
  final String? loadError;
  final VoidCallback? onRetry;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  HomeLibraryTab _libTab = HomeLibraryTab.recent;

  String _selectorLabel() => switch (_libTab) {
    HomeLibraryTab.recent => t('recent'),
    HomeLibraryTab.favourites => t('favourites'),
    HomeLibraryTab.folders => t('folders'),
  };

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final shortcuts = [
      for (final id in widget.quickToolIds.take(4))
        findToolById(id) ?? findToolById('import_files')!,
    ];

    final visibleDocs = switch (_libTab) {
      HomeLibraryTab.recent => widget.allDocs.where((d) => !d.locked).toList(),
      HomeLibraryTab.favourites =>
        widget.allDocs.where((d) => d.favourite && !d.locked).toList(),
      HomeLibraryTab.folders => const <ScanDoc>[],
    };
    final folders = Store.folders();
    final hasImportShortcut = shortcuts.any((s) => s.id == 'import_files');

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final margin = pageHorizontalMargin(w);
        final twoByTwo = w < 360 || textScale >= 1.5;

        Widget buildShortcut(ToolSpec tool) => _V2ShortcutTile(
          toolId: tool.id,
          index: shortcuts.indexOf(tool),
          label: switch (tool.id) {
            'import_files' => t('importAction'),
            'merge_pdfs' => t('mergeShort'),
            'compress_pdf' => t('compressShort'),
            _ => t(tool.titleKey),
          },
          onTap: tool.id == 'import_files'
              ? (widget.onImport ?? () => widget.onRunTool(tool))
              : () => widget.onRunTool(tool),
        );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            V2AppHeader(onOpenSearch: widget.onOpenSearch),
            Expanded(
              child: ListView(
                padding: EdgeInsets.fromLTRB(
                  margin,
                  4,
                  margin,
                  widget.bottomClearance,
                ),
                children: [
                  Text(t('myFiles'), style: AppType.pageTitle(context)),
                  const SizedBox(height: AppSpace.s16),

                  // 4-shortcut row (wraps 2x2 on narrow widths or large text)
                  if (twoByTwo && shortcuts.length >= 4)
                    Column(
                      children: [
                        Row(
                          children: [
                            Expanded(child: buildShortcut(shortcuts[0])),
                            const SizedBox(width: AppSpace.s12),
                            Expanded(child: buildShortcut(shortcuts[1])),
                          ],
                        ),
                        const SizedBox(height: AppSpace.s12),
                        Row(
                          children: [
                            Expanded(child: buildShortcut(shortcuts[2])),
                            const SizedBox(width: AppSpace.s12),
                            Expanded(child: buildShortcut(shortcuts[3])),
                          ],
                        ),
                      ],
                    )
                  else
                    Row(
                      children: [
                        for (var i = 0; i < shortcuts.length; i++) ...[
                          if (i > 0) const SizedBox(width: AppSpace.s12),
                          Expanded(child: buildShortcut(shortcuts[i])),
                        ],
                      ],
                    ),

                  const SizedBox(height: AppSpace.s20),

                  // Section bar: Recent selector + remembered List/Grid toggle
                  Row(
                    children: [
                      Expanded(
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: PopupMenuButton<String>(
                            initialValue: _libTab.name,
                            onSelected: (v) {
                              if (v == 'safe') {
                                widget.onOpenFolder(Store.safeFolder);
                                return;
                              }
                              setState(() {
                                _libTab = HomeLibraryTab.values.firstWhere(
                                  (e) => e.name == v,
                                  orElse: () => HomeLibraryTab.recent,
                                );
                              });
                            },
                            itemBuilder: (_) => [
                              PopupMenuItem(
                                value: HomeLibraryTab.recent.name,
                                child: Text(t('recent')),
                              ),
                              PopupMenuItem(
                                value: HomeLibraryTab.favourites.name,
                                child: Text(t('favourites')),
                              ),
                              PopupMenuItem(
                                value: HomeLibraryTab.folders.name,
                                child: Text(t('folders')),
                              ),
                              const PopupMenuDivider(),
                              PopupMenuItem(
                                value: 'safe',
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.lock_outline_rounded,
                                      size: 18,
                                      color: tk.protect,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(t('safe')),
                                  ],
                                ),
                              ),
                            ],
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 48),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Flexible(
                                    child: Text(
                                      _selectorLabel(),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppType.section(context),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Icon(
                                    Icons.keyboard_arrow_down_rounded,
                                    size: 22,
                                    color: tk.textPrimary,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Tooltip(
                        message: widget.isGridView
                            ? t('listView')
                            : t('gridView'),
                        child: Semantics(
                          button: true,
                          label: widget.isGridView
                              ? t('listView')
                              : t('gridView'),
                          child: InkWell(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              widget.onToggleViewMode();
                            },
                            borderRadius: BorderRadius.circular(10),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(
                                minWidth: 48,
                                minHeight: 48,
                              ),
                              child: Center(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: tk.panel,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: tk.glassBorder),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        widget.isGridView
                                            ? Icons.grid_view_outlined
                                            : Icons
                                                  .format_list_bulleted_rounded,
                                        size: 16,
                                        color: tk.textPrimary,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        widget.isGridView
                                            ? t('gridWord')
                                            : t('listWord'),
                                        style: AppType.metadata(context)
                                            .copyWith(
                                              color: tk.textPrimary,
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpace.s8),

                  if (widget.isLoading)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 40),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (widget.loadError != null)
                    Container(
                      padding: const EdgeInsets.all(AppSpace.s20),
                      decoration: BoxDecoration(
                        color: tk.panel,
                        borderRadius: BorderRadius.circular(AppRadius.card),
                        border: Border.all(color: tk.glassBorder),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.error_outline_rounded,
                            size: 32,
                            color: tk.destructive,
                          ),
                          const SizedBox(height: AppSpace.s8),
                          Text(
                            widget.loadError!,
                            textAlign: TextAlign.center,
                            style: AppType.body(context),
                          ),
                          if (widget.onRetry != null) ...[
                            const SizedBox(height: AppSpace.s12),
                            FilledButton(
                              onPressed: widget.onRetry,
                              child: Text(t('retry')),
                            ),
                          ],
                        ],
                      ),
                    )
                  else if (_libTab == HomeLibraryTab.folders) ...[
                    Material(
                      color: tk.panel,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.card),
                        side: BorderSide(color: tk.glassBorder),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: [
                          ListTile(
                            minVerticalPadding: 14,
                            leading: Icon(
                              Icons.lock_outline_rounded,
                              color: tk.protect,
                            ),
                            title: Text(
                              t('safe'),
                              style: AppType.toolTitle(context),
                            ),
                            trailing: Icon(
                              Icons.chevron_right_rounded,
                              color: tk.textSupporting,
                            ),
                            onTap: () => widget.onOpenFolder(Store.safeFolder),
                          ),
                          for (final f in folders.where(
                            (f) => f != Store.safeFolder,
                          )) ...[
                            Divider(height: 1, color: tk.divider),
                            ListTile(
                              minVerticalPadding: 14,
                              leading: Icon(
                                Icons.folder_outlined,
                                color: tk.primary,
                              ),
                              title: Text(f, style: AppType.toolTitle(context)),
                              trailing: Icon(
                                Icons.chevron_right_rounded,
                                color: tk.textSupporting,
                              ),
                              onTap: () => widget.onOpenFolder(f),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ] else if (visibleDocs.isEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: AppSpace.s32,
                        horizontal: AppSpace.s12,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 56,
                            height: 56,
                            decoration: BoxDecoration(
                              color: tk.raised,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Icon(
                              Icons.description_outlined,
                              size: 28,
                              color: tk.primary,
                            ),
                          ),
                          const SizedBox(height: AppSpace.s12),
                          Text(
                            t('recentEmptyTitle'),
                            textAlign: TextAlign.center,
                            style: AppType.toolTitle(context),
                          ),
                          const SizedBox(height: AppSpace.s4),
                          Text(
                            hasImportShortcut
                                ? t('tapCameraOrImport')
                                : t('recentEmptySub'),
                            textAlign: TextAlign.center,
                            style: AppType.metadata(context),
                          ),
                        ],
                      ),
                    ),
                  ] else if (widget.isGridView) ...[
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: w >= 540 ? 3 : 2,
                        crossAxisSpacing: AppSpace.s12,
                        mainAxisSpacing: AppSpace.s12,
                        childAspectRatio: 0.76,
                      ),
                      itemCount: visibleDocs.length,
                      itemBuilder: (_, i) {
                        final d = visibleDocs[i];
                        final sizeText = formatBytes(d.pdfSizeBytes);
                        final dateText = formatDocDate(d.created);
                        final meta = [
                          'PDF',
                          if (sizeText.isNotEmpty) sizeText,
                          dateText,
                        ].join(' · ');
                        return InkWell(
                          onTap: () => widget.onOpenDoc(d),
                          borderRadius: BorderRadius.circular(AppRadius.card),
                          child: Container(
                            decoration: BoxDecoration(
                              color: tk.panel,
                              borderRadius: BorderRadius.circular(
                                AppRadius.card,
                              ),
                              border: Border.all(color: tk.glassBorder),
                            ),
                            padding: const EdgeInsets.all(10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: Container(
                                      color: tk.canvas,
                                      child: d.thumb.existsSync()
                                          ? Image.file(
                                              d.thumb,
                                              fit: BoxFit.cover,
                                              cacheWidth: 240,
                                            )
                                          : Icon(
                                              Icons.description_outlined,
                                              color: tk.textSupporting,
                                            ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            d.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: AppType.toolTitle(context)
                                                .copyWith(fontSize: 14.5),
                                          ),
                                          Text(
                                            meta,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: AppType.metadata(context)
                                                .copyWith(fontSize: 12),
                                          ),
                                        ],
                                      ),
                                    ),
                                    widget.docMenuBuilder(d),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ] else ...[
                    for (var i = 0; i < visibleDocs.length; i++) ...[
                      _V2DocumentRow(
                        doc: visibleDocs[i],
                        onTap: () => widget.onOpenDoc(visibleDocs[i]),
                        menu: widget.docMenuBuilder(visibleDocs[i]),
                      ),
                      if (i + 1 < visibleDocs.length)
                        Divider(height: 1, color: tk.divider),
                    ],
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _V2ShortcutTile extends StatefulWidget {
  const _V2ShortcutTile({
    required this.toolId,
    required this.index,
    required this.label,
    required this.onTap,
  });

  final String toolId;
  final int index;
  final String label;
  final VoidCallback onTap;

  @override
  State<_V2ShortcutTile> createState() => _V2ShortcutTileState();
}

class _V2ShortcutTileState extends State<_V2ShortcutTile> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final reduce = shouldReduceMotion(context);
    Widget card = Container(
      constraints: const BoxConstraints(minHeight: 100),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
      decoration: BoxDecoration(
        color: tk.panel,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: tk.glassBorder),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          ToolIcon(toolId: widget.toolId, size: 46),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              widget.label,
              textAlign: TextAlign.center,
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                color: tk.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );

    if (!reduce) {
      card = AnimatedScale(
        scale: _pressed ? 0.96 : 1.0,
        duration: const Duration(milliseconds: 90),
        child: card,
      );
    }

    final tile = Semantics(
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
        borderRadius: BorderRadius.circular(22),
        child: card,
      ),
    );
    if (reduce) return tile;
    // Tiles rise and fade in one after the other.
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 380 + 90 * widget.index),
      curve: Curves.easeOutCubic,
      builder: (_, v, child) => Opacity(
        opacity: v,
        child: Transform.translate(offset: Offset(0, 16 * (1 - v)), child: child),
      ),
      child: tile,
    );
  }
}

class _V2DocumentRow extends StatelessWidget {
  const _V2DocumentRow({
    required this.doc,
    required this.onTap,
    required this.menu,
  });

  final ScanDoc doc;
  final VoidCallback onTap;
  final Widget menu;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final sizeText = formatBytes(doc.pdfSizeBytes);
    final dateText = formatDocDate(doc.created);
    final meta = [
      'PDF',
      if (sizeText.isNotEmpty) sizeText,
      dateText,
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
                decoration: BoxDecoration(
                  color: tk.panel,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: tk.glassBorder),
                ),
                child: doc.thumb.existsSync()
                    ? Image.file(
                        doc.thumb,
                        fit: BoxFit.cover,
                        cacheWidth: 140,
                        errorBuilder: (_, _, _) => Icon(
                          Icons.description_outlined,
                          color: tk.textSupporting,
                        ),
                      )
                    : Icon(
                        Icons.description_outlined,
                        color: tk.textSupporting,
                      ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    doc.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.toolTitle(context),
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
            const SizedBox(width: 4),
            menu,
          ],
        ),
      ),
    );
  }
}
