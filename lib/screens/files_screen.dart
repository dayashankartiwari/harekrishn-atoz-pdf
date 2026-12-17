import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../design/document_row.dart';
import '../design/empty_state.dart';
import '../design/glass_surface.dart';
import '../design/tokens.dart';
import '../l10n.dart';
import '../store.dart';

enum FilesSort { date, name, size }

enum FilesScope { all, favourites, folder }

class FilesScreen extends StatefulWidget {
  const FilesScreen({
    super.key,
    required this.folder,
    required this.docs,
    required this.pickedIds,
    required this.bottomClearance,
    required this.onSelectFolder,
    required this.onNewFolder,
    required this.onOpenDoc,
    required this.onTogglePick,
    required this.onClearPicked,
    required this.onMergePicked,
    required this.onToggleFavourite,
    required this.docMenuBuilder,
    required this.onScan,
    required this.onImportFiles,
    this.onOpenSearch,
    this.onOpenSettings,
  });

  final String folder;
  final List<ScanDoc> docs;
  final Set<String> pickedIds;
  final double bottomClearance;
  final ValueChanged<String> onSelectFolder;
  final VoidCallback onNewFolder;
  final ValueChanged<ScanDoc> onOpenDoc;
  final ValueChanged<ScanDoc> onTogglePick;
  final VoidCallback onClearPicked;
  final ValueChanged<List<ScanDoc>> onMergePicked;
  final ValueChanged<ScanDoc> onToggleFavourite;
  final Widget Function(ScanDoc doc) docMenuBuilder;
  final VoidCallback onScan;
  final VoidCallback onImportFiles;
  final VoidCallback? onOpenSearch;
  final VoidCallback? onOpenSettings;

  @override
  State<FilesScreen> createState() => _FilesScreenState();
}

class _FilesScreenState extends State<FilesScreen> {
  FilesScope _scope = FilesScope.all;
  FilesSort _sort = FilesSort.date;
  bool _grid = false;

  List<ScanDoc> _visibleDocs() {
    Iterable<ScanDoc> list = widget.docs;
    if (_scope == FilesScope.favourites && widget.folder.isEmpty) {
      list = list.where((d) => d.favourite && !d.locked);
    }
    final sorted = list.toList();
    switch (_sort) {
      case FilesSort.date:
        sorted.sort((a, b) => b.created.compareTo(a.created));
      case FilesSort.name:
        sorted.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      case FilesSort.size:
        sorted.sort((a, b) => (b.pdfSizeBytes ?? 0).compareTo(a.pdfSizeBytes ?? 0));
    }
    return sorted;
  }

  Future<void> _openMergeOrderSheet(List<ScanDoc> selected) async {
    final ordered = List<ScanDoc>.of(selected);
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.s16, 0, AppSpace.s16, AppSpace.s16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(t('mergePdfTitle'), style: AppType.section(ctx)),
                const SizedBox(height: AppSpace.s4),
                Text(t('mergePdfSub'), style: AppType.metadata(ctx)),
                const SizedBox(height: AppSpace.s12),
                Flexible(
                  child: ReorderableListView.builder(
                    shrinkWrap: true,
                    itemCount: ordered.length,
                    onReorderItem: (oldIndex, newIndex) {
                      setSheet(() {
                        final item = ordered.removeAt(oldIndex);
                        ordered.insert(newIndex, item);
                      });
                    },
                    itemBuilder: (_, i) => ListTile(
                      key: ValueKey(ordered[i].id),
                      leading: Text('${i + 1}', style: AppType.toolTitle(ctx)),
                      title: Text(ordered[i].name, maxLines: 1, overflow: TextOverflow.ellipsis),
                      trailing: const Icon(Icons.drag_handle_rounded),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpace.s12),
                FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: Text(t('mergePdfTitle')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (confirmed == true) {
      widget.onMergePicked(ordered);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final w = MediaQuery.sizeOf(context).width;
    final margin = pageHorizontalMargin(w);
    final selecting = widget.pickedIds.isNotEmpty;
    final docs = _visibleDocs();
    final folders = Store.folders();

    return SafeArea(
      bottom: false,
      child: Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(margin, AppSpace.s12, margin, AppSpace.s8),
          child: Row(
            children: [
              if (selecting) ...[
                IconButton(
                  tooltip: t('cancel'),
                  icon: const Icon(Icons.close_rounded),
                  onPressed: widget.onClearPicked,
                ),
                Expanded(
                  child: Text('${widget.pickedIds.length} ${t('selectedCount')}', style: AppType.section(context)),
                ),
                FilledButton.icon(
                  onPressed: widget.pickedIds.length > 1
                      ? () => _openMergeOrderSheet(docs.where((d) => widget.pickedIds.contains(d.id)).toList())
                      : null,
                  icon: const Icon(Icons.library_add_outlined, size: 18),
                  label: Text(t('merge')),
                ),
              ] else ...[
                Expanded(
                  child: Text(
                    t('myFiles'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.pageTitle(context),
                  ),
                ),
                if (widget.onOpenSearch != null)
                  IconButton(
                    tooltip: t('search'),
                    icon: const Icon(Icons.search_rounded),
                    onPressed: widget.onOpenSearch,
                  ),
                IconButton(
                  tooltip: t('newFolder'),
                  icon: const Icon(Icons.create_new_folder_outlined),
                  onPressed: widget.onNewFolder,
                ),
                PopupMenuButton<FilesSort>(
                  tooltip: t('sortBy'),
                  icon: const Icon(Icons.sort_rounded),
                  initialValue: _sort,
                  onSelected: (s) => setState(() => _sort = s),
                  itemBuilder: (_) => [
                    PopupMenuItem(value: FilesSort.date, child: Text(t('sortDate'))),
                    PopupMenuItem(value: FilesSort.name, child: Text(t('sortName'))),
                    PopupMenuItem(value: FilesSort.size, child: Text(t('sortSize'))),
                  ],
                ),
                IconButton(
                  tooltip: _grid ? t('listView') : t('gridView'),
                  icon: Icon(_grid ? Icons.view_list_rounded : Icons.grid_view_rounded),
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    setState(() => _grid = !_grid);
                  },
                ),
                if (widget.onOpenSettings != null)
                  IconButton(
                    tooltip: t('settings'),
                    icon: const Icon(Icons.settings_outlined),
                    onPressed: widget.onOpenSettings,
                  ),
              ],
            ],
          ),
        ),
        SizedBox(
          height: 44,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.symmetric(horizontal: margin),
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: ChoiceChip(
                  label: Text(t('allScans')),
                  selected: _scope == FilesScope.all && widget.folder.isEmpty,
                  onSelected: (_) {
                    setState(() => _scope = FilesScope.all);
                    widget.onSelectFolder('');
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: ChoiceChip(
                  avatar: Icon(Icons.star_rounded, size: 16, color: tk.protect),
                  label: Text(t('favourites')),
                  selected: _scope == FilesScope.favourites && widget.folder.isEmpty,
                  onSelected: (_) {
                    setState(() => _scope = FilesScope.favourites);
                    widget.onSelectFolder('');
                  },
                ),
              ),
              for (final f in folders)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: ChoiceChip(
                    avatar: f == Store.safeFolder
                        ? Icon(Icons.lock_outline_rounded, size: 16, color: tk.protect)
                        : const Icon(Icons.folder_outlined, size: 16),
                    label: Text(f == Store.safeFolder ? t('safe') : f),
                    selected: widget.folder == f,
                    onSelected: (_) {
                      setState(() => _scope = FilesScope.folder);
                      widget.onSelectFolder(f);
                    },
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.s8),
        Expanded(
          child: docs.isEmpty
              ? Center(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(margin, 0, margin, widget.bottomClearance),
                    child: EmptyState(
                      icon: _scope == FilesScope.favourites
                          ? Icons.star_outline_rounded
                          : Icons.folder_open_outlined,
                      title: _scope == FilesScope.favourites ? t('noFavourites') : t('firstPdfTitle'),
                      subtitle: t('nothingYet'),
                      primaryLabel: t('scanPageCta'),
                      onPrimary: widget.onScan,
                      secondaryLabel: t('importFileCta'),
                      onSecondary: widget.onImportFiles,
                    ),
                  ),
                )
              : _grid
                  ? GridView.builder(
                      padding: EdgeInsets.fromLTRB(margin, AppSpace.s4, margin, widget.bottomClearance),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: w >= 600 ? 3 : 2,
                        mainAxisSpacing: AppSpace.s12,
                        crossAxisSpacing: AppSpace.s12,
                        childAspectRatio: 0.78,
                      ),
                      itemCount: docs.length,
                      itemBuilder: (_, i) {
                        final d = docs[i];
                        final on = widget.pickedIds.contains(d.id);
                        return GlassSurface(
                          onTap: () => selecting ? widget.onTogglePick(d) : widget.onOpenDoc(d),
                          onLongPress: () => widget.onTogglePick(d),
                          fillColor: on ? tk.primary.withValues(alpha: 0.16) : null,
                          borderColor: on ? tk.primary : null,
                          padding: const EdgeInsets.all(AppSpace.s12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: Container(
                                    width: double.infinity,
                                    color: tk.raised,
                                    child: d.locked
                                        ? Icon(Icons.lock_outline_rounded, size: 32, color: tk.protect)
                                        : (d.thumb.existsSync()
                                            ? Image.file(
                                                d.thumb,
                                                fit: BoxFit.cover,
                                                cacheWidth: 260,
                                                errorBuilder: (_, _, _) => const Icon(Icons.description_outlined),
                                              )
                                            : const Icon(Icons.description_outlined)),
                                  ),
                                ),
                              ),
                              const SizedBox(height: AppSpace.s8),
                              Text(
                                d.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppType.toolTitle(context).copyWith(fontSize: 14),
                              ),
                              const SizedBox(height: 2),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      '${d.pages} ${t('pagesWord')}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppType.metadata(context).copyWith(fontSize: 12),
                                    ),
                                  ),
                                  if (!selecting) widget.docMenuBuilder(d),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    )
                  : ListView.separated(
                      padding: EdgeInsets.fromLTRB(margin, AppSpace.s4, margin, widget.bottomClearance),
                      itemCount: docs.length,
                      separatorBuilder: (_, _) => const SizedBox(height: AppSpace.s8),
                      itemBuilder: (_, i) {
                        final d = docs[i];
                        final on = widget.pickedIds.contains(d.id);
                        return DocumentRow(
                          doc: d,
                          pagesLabel: t('pagesWord'),
                          selected: on,
                          selecting: selecting,
                          onTap: () => selecting ? widget.onTogglePick(d) : widget.onOpenDoc(d),
                          onLongPress: () => widget.onTogglePick(d),
                          onToggleFavourite: () => widget.onToggleFavourite(d),
                          trailing: widget.docMenuBuilder(d),
                        );
                      },
                    ),
        ),
      ],
    ),
    );
  }
}
