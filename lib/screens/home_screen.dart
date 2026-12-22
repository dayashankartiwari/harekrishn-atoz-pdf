import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../design/add_sheet.dart' show galleryName;
import '../design/document_row.dart';
import '../design/tokens.dart';
import '../design/n_widgets.dart';
import '../design/scanfam_action_tile.dart';
import '../design/sf_icons.dart';
import '../l10n.dart';
import '../store.dart';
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
    this.onCamera,
    this.onGallery,
    this.onFiles,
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
  /// Direct actions for the Camera, Gallery (Photos on iPhone) and Files tiles: no menu in between.
  final VoidCallback? onCamera;
  final VoidCallback? onGallery;
  final VoidCallback? onFiles;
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

  void _run(String id) {
    final tool = findToolById(id);
    if (tool != null) widget.onRunTool(tool);
  }

  double get _compactScanHeight {
    final label = MediaQuery.textScalerOf(context).scale(13);
    return 76.0 + (label > 13 ? (label - 13) * 1.6 : 0.0);
  }

  void _handleTileTap(String id) {
    HapticFeedback.selectionClick();
    final direct = switch (id) {
      'scan_doc' => widget.onCamera,
      'import_photos' => widget.onGallery,
      'import_files' => widget.onFiles,
      _ => null,
    };
    direct != null ? direct() : _run(id);
  }

  Widget _tile(
    String id,
    String icon,
    NHue hue,
    String label,
    int index,
    ScanFamActionGridMetrics? optionCMetrics,
  ) {
    final tk = AppTokens.of(context);
    final Widget tile;
    if (kScanFamOptionC && optionCMetrics != null) {
      tile = ScanFamActionTile(
        sfIcon: icon,
        hue: hue,
        label: label,
        metrics: optionCMetrics,
        onTap: () => _handleTileTap(id),
      );
    } else {
      tile = NGlass(
        radius: 20,
        height: _compactScanHeight,
        onTap: () => _handleTileTap(id),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            NIconTile(sf: icon, hue: hue),
            const SizedBox(height: 3),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: tk.textPrimary),
            ),
          ],
        ),
      );
    }
    if (shouldReduceMotion(context)) return tile;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 380 + 70 * index),
      curve: Curves.easeOutCubic,
      builder: (_, v, child) => Opacity(
        opacity: v,
        child: Transform.translate(offset: Offset(0, 14 * (1 - v)), child: child),
      ),
      child: tile,
    );
  }

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final visibleDocs = switch (_libTab) {
      HomeLibraryTab.recent => widget.allDocs.where((d) => !d.locked).toList(),
      HomeLibraryTab.favourites =>
        widget.allDocs.where((d) => d.favourite && !d.locked).toList(),
      HomeLibraryTab.folders => const <ScanDoc>[],
    };
    final folders = Store.folders();
    final w = MediaQuery.sizeOf(context).width;
    final margin = pageHorizontalMargin(w);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final useHome4x2 = kScanFamOptionC && kScanFamHome4x2;
    final homeMetrics = kScanFamOptionC
        ? (useHome4x2
            ? ScanFamActionGridMetrics.home4x2(
                maxWidth: w - margin * 2,
                textScale: textScale,
              )
            : ScanFamActionGridMetrics.home(
                maxWidth: w - margin * 2,
                textScale: textScale,
              ))
        : null;

    final defaultTiles = [
      ('scan_doc', 'camera', NHue.blue, t('camera')),
      ('import_photos', 'gallery', NHue.pink, galleryName()),
      ('import_files', 'files', NHue.green, t('files')),
      ('sign_pdf', 'sign', NHue.orange, t('sign')),
      ('merge_pdfs', 'merge', NHue.violet, t('mergeShort')),
      ('add_text', 'atext', NHue.yellow, t('textTile')),
      ('split_pdf', 'split', NHue.pink, t('splitShort')),
      ('compress_pdf', 'compress', NHue.blue, t('compressShort')),
    ];
    final byId = {for (final item in defaultTiles) item.$1: item};
    final tiles = <(String, String, NHue, String)>[];
    if (useHome4x2) {
      final sourceIds = widget.quickToolIds.isNotEmpty
          ? widget.quickToolIds
          : defaultQuickToolIds;
      final seen = <String>{};
      for (final rawId in sourceIds) {
        if (tiles.length >= maxHomeShortcuts) break;
        if (!seen.add(rawId)) continue;
        final preset = byId[rawId];
        if (preset != null) {
          tiles.add(preset);
        } else {
          final spec = findToolById(rawId);
          if (spec != null) {
            tiles.add((spec.id, spec.iconName, hueOfTool(spec.id), t(spec.titleKey)));
          }
        }
      }
      if (tiles.isEmpty) tiles.addAll(defaultTiles);
    } else {
      tiles.addAll(defaultTiles.take(6));
    }

    Widget docList() {
      if (widget.isLoading) {
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: 40),
          child: Center(child: CircularProgressIndicator()),
        );
      }
      if (widget.loadError != null) {
        return NGlass(
          padding: const EdgeInsets.all(AppSpace.s20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline_rounded, size: 32, color: tk.destructive),
              const SizedBox(height: AppSpace.s8),
              Text(widget.loadError!, textAlign: TextAlign.center, style: AppType.body(context)),
              if (widget.onRetry != null) ...[
                const SizedBox(height: AppSpace.s12),
                FilledButton(onPressed: widget.onRetry, child: Text(t('retry'))),
              ],
            ],
          ),
        );
      }
      if (_libTab == HomeLibraryTab.folders) {
        Widget row(String icon, Color c, String name, VoidCallback onTap) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: NGlass(
            radius: 22,
            height: 64,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            onTap: onTap,
            child: Row(children: [
              SfIcon(icon, color: c),
              const SizedBox(width: 14),
              Expanded(child: Text(name, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: tk.textPrimary))),
              Icon(Icons.chevron_right_rounded, color: tk.textSupporting),
            ]),
          ),
        );
        return Column(children: [
          row('lock', tk.protect, t('safe'), () => widget.onOpenFolder(Store.safeFolder)),
          for (final f in folders.where((f) => f != Store.safeFolder))
            row('files', tk.primary, f, () => widget.onOpenFolder(f)),
        ]);
      }
      if (visibleDocs.isEmpty) {
        return NGlass(
          radius: 26,
          padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const NIconTile(sf: 'doc', hue: NHue.blue, size: 56),
              const SizedBox(height: AppSpace.s12),
              Text(t('recentEmptyTitle'), textAlign: TextAlign.center, style: AppType.toolTitle(context)),
              const SizedBox(height: AppSpace.s4),
              Text(t('nothingYetAdd'), textAlign: TextAlign.center, style: AppType.metadata(context)),
            ],
          ),
        );
      }
      if (widget.isGridView) {
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: w >= 540 ? 3 : 2,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 0.76,
          ),
          itemCount: visibleDocs.length,
          itemBuilder: (_, i) {
            final d = visibleDocs[i];
            return NGlass(
              radius: 26,
              padding: const EdgeInsets.all(10),
              onTap: () => widget.onOpenDoc(d),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        color: Colors.white,
                        child: d.thumb.existsSync()
                            ? Image.file(d.thumb, fit: BoxFit.cover, cacheWidth: 240)
                            : Icon(Icons.description_outlined, color: tk.textSupporting),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(d.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: tk.textPrimary)),
                        Text('${formatPagesCount(d.pages)} · ${formatDocDate(d.created)}',
                            maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, color: tk.textSupporting)),
                      ]),
                    ),
                    widget.docMenuBuilder(d),
                  ]),
                ],
              ),
            );
          },
        );
      }
      return Column(children: [
        for (final d in visibleDocs)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: DocumentRow(
              doc: d,
              pagesLabel: t('pagesWord'),
              onTap: () => widget.onOpenDoc(d),
              trailing: widget.docMenuBuilder(d),
            ),
          ),
      ]);
    }

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: EdgeInsets.fromLTRB(margin, 14, margin, widget.bottomClearance),
        children: [
          NHeader(label: t('helloLabel'), title: appBrandWorkingName),
          const SizedBox(height: 18),
          NSearchPill(hint: t('searchDocuments'), onTap: widget.onOpenSearch),
          const SizedBox(height: 10),
          if (homeMetrics != null)
            Center(
              child: SizedBox(
                width: homeMetrics.tileWidth * homeMetrics.columns +
                    homeMetrics.horizontalSpacing * (homeMetrics.columns - 1),
                child: Wrap(
                  spacing: homeMetrics.horizontalSpacing,
                  runSpacing: homeMetrics.verticalSpacing,
                  children: [
                    for (var i = 0; i < tiles.length; i++)
                      SizedBox(
                        width: homeMetrics.tileWidth,
                        child: _tile(
                          tiles[i].$1,
                          tiles[i].$2,
                          tiles[i].$3,
                          tiles[i].$4,
                          i,
                          homeMetrics,
                        ),
                      ),
                  ],
                ),
              ),
            )
          else
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 3,
              mainAxisSpacing: 8,
              crossAxisSpacing: 10,
              mainAxisExtent: _compactScanHeight,
              children: [
                for (var i = 0; i < tiles.length; i++)
                  _tile(tiles[i].$1, tiles[i].$2, tiles[i].$3, tiles[i].$4, i, null),
              ],
            ),
          const SizedBox(height: 10),
          Row(children: [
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
                    PopupMenuItem(value: HomeLibraryTab.recent.name, child: Text(t('recent'))),
                    PopupMenuItem(value: HomeLibraryTab.favourites.name, child: Text(t('favourites'))),
                    PopupMenuItem(value: HomeLibraryTab.folders.name, child: Text(t('folders'))),
                    const PopupMenuDivider(),
                    PopupMenuItem(
                      value: 'safe',
                      child: Row(children: [
                        Icon(Icons.lock_outline_rounded, size: 18, color: tk.protect),
                        const SizedBox(width: 8),
                        Text(t('safe')),
                      ]),
                    ),
                  ],
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 44),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Flexible(
                        child: Text(_selectorLabel(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: tk.textPrimary)),
                      ),
                      Icon(Icons.keyboard_arrow_down_rounded, size: 22, color: tk.textPrimary),
                    ]),
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: widget.isGridView ? t('listView') : t('gridView'),
              icon: Icon(widget.isGridView ? Icons.view_list_rounded : Icons.grid_view_rounded, color: tk.textSupporting),
              onPressed: () {
                HapticFeedback.selectionClick();
                widget.onToggleViewMode();
              },
            ),
          ]),
          const SizedBox(height: 4),
          docList(),
        ],
      ),
    );
  }
}
