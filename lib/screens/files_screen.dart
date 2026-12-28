import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../design/document_row.dart';
import '../design/empty_state.dart';
import '../design/glass_surface.dart';
import '../design/n_widgets.dart';
import '../design/sf_icons.dart';
import '../design/tokens.dart';
import '../l10n.dart';
import '../store.dart';

enum FilesSort { date, name, size }

enum FilesScope { all, scans, pdfs, word, text, pictures, signed, favourites, folder }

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
  String _query = '';
  final _searchCtl = TextEditingController();

  @override
  void dispose() {
    _searchCtl.dispose();
    super.dispose();
  }

  List<ScanDoc> _visibleDocs() {
    Iterable<ScanDoc> list = widget.docs;
    if (widget.folder.isEmpty) {
      switch (_scope) {
        case FilesScope.favourites:
          list = list.where((d) => d.favourite && !d.locked);
        case FilesScope.scans:
          list = list.where((d) => !d.isPdfBacked && !d.isFile);
        case FilesScope.pdfs:
          list = list.where((d) => !d.isFile);
        case FilesScope.word:
          list = list.where((d) => d.isFile && const ['docx', 'doc'].contains((d.ext ?? '').toLowerCase()));
        case FilesScope.text:
          list = list.where((d) => d.isFile && (d.ext ?? '').toLowerCase() == 'txt');
        case FilesScope.pictures:
          list = list.where((d) => d.isFile && const ['jpg', 'jpeg', 'png'].contains((d.ext ?? '').toLowerCase()));
        case FilesScope.signed:
          list = list.where((d) => d.tags.any((t) => t.toLowerCase() == 'signed'));
        case FilesScope.all || FilesScope.folder:
      }
    }
    if (_query.isNotEmpty) {
      final q = _query.toLowerCase();
      list = list.where((d) => d.name.toLowerCase().contains(q) || d.text.toLowerCase().contains(q));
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
    final confirmed = await showGlassSheet<bool>(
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

    Widget chip(String label, bool on, VoidCallback onTap, {String? sf}) {
      final dark = Theme.of(context).brightness == Brightness.dark;
      final fillOn = dark ? const Color(0xFFEAF0FF) : const Color(0xFF1B2A4E);
      final fgOn = dark ? const Color(0xFF0A1226) : Colors.white;
      return Padding(
        padding: const EdgeInsetsDirectional.only(end: 8),
        child: GestureDetector(
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: CustomPaint(
            painter: on ? null : NOuterShadow(radius: 20, color: dark ? const Color(0x59000000) : const Color(0x1A3C5AA0)),
            child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
            decoration: BoxDecoration(
              color: on ? fillOn : tk.glassFill,
              borderRadius: BorderRadius.circular(20),
              border: on ? null : Border.all(color: tk.glassBorder),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (sf != null) ...[
                SfIcon(sf, size: 16, color: on ? fgOn : tk.textPrimary),
                const SizedBox(width: 6),
              ],
              Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: on ? fgOn : tk.textPrimary)),
            ]),
          ),
          ),
        ),
      );
    }

    void pick(FilesScope sc) {
      setState(() => _scope = sc);
      widget.onSelectFolder('');
    }

    final atRoot = widget.folder.isEmpty;
    final body = docs.isEmpty
        ? Center(
            child: Padding(
              padding: EdgeInsets.fromLTRB(margin, 0, margin, widget.bottomClearance),
              child: EmptyState(
                sf: _scope == FilesScope.favourites ? 'star' : 'files',
                title: _scope == FilesScope.favourites ? t('noFavourites') : t('firstPdfTitle'),
                subtitle: t('nothingYetAdd'),
                primaryLabel: t('scanPageCta'),
                onPrimary: widget.onScan,
                secondaryLabel: t('addPhotosOrFiles'),
                onSecondary: widget.onImportFiles,
              ),
            ),
          )
        : _grid
            ? GridView.builder(
                padding: EdgeInsets.fromLTRB(margin, AppSpace.s4, margin, widget.bottomClearance + 64),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: w >= 600 ? 3 : 2,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 0.78,
                ),
                itemCount: docs.length,
                itemBuilder: (_, i) {
                  final d = docs[i];
                  final on = widget.pickedIds.contains(d.id);
                  return NGlass(
                    radius: 26,
                    fill: on ? tk.primary.withValues(alpha: 0.18) : null,
                    padding: const EdgeInsets.all(10),
                    onTap: () => selecting ? widget.onTogglePick(d) : widget.onOpenDoc(d),
                    onLongPress: () => widget.onTogglePick(d),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(16),
                            child: Container(
                              width: double.infinity,
                              color: Colors.white,
                              child: d.locked
                                  ? SfIcon('lock', size: 32, color: tk.protect)
                                  : (d.thumb.existsSync()
                                      ? Image.file(d.thumb, fit: BoxFit.cover, cacheWidth: 260,
                                          errorBuilder: (_, _, _) => const SfIcon('doc'))
                                      : const SfIcon('doc')),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(d.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: tk.textPrimary)),
                        Row(children: [
                          Expanded(
                            child: Text('${formatPagesCount(d.pages)} · ${formatDocDate(d.created)}',
                                maxLines: 1, overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 12, color: tk.textSupporting)),
                          ),
                          if (!selecting) widget.docMenuBuilder(d),
                        ]),
                      ],
                    ),
                  );
                },
              )
            : ListView.separated(
                padding: EdgeInsets.fromLTRB(margin, AppSpace.s4, margin, widget.bottomClearance + 64),
                itemCount: docs.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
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
              );

    return SafeArea(
      bottom: false,
      child: Stack(
        children: [
          Column(
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(margin, 14, margin, 0),
                child: selecting
                    ? Row(children: [
                        IconButton(
                          tooltip: t('cancel'),
                          icon: const Icon(Icons.close_rounded),
                          onPressed: widget.onClearPicked,
                        ),
                        Expanded(child: Text('${widget.pickedIds.length} ${t('selectedCount')}', style: AppType.section(context))),
                        FilledButton.icon(
                          onPressed: widget.pickedIds.length > 1
                              ? () => _openMergeOrderSheet(docs.where((d) => widget.pickedIds.contains(d.id)).toList())
                              : null,
                          icon: const SfIcon('merge', size: 18),
                          label: Text(t('merge')),
                        ),
                      ])
                    : NHeader(
                        label: '${widget.docs.length} ${t('nDocuments')}',
                        title: t('myFiles'),
                        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                          IconButton(
                            tooltip: t('newFolder'),
                            icon: SfIcon('folderplus', color: tk.textSupporting),
                            onPressed: widget.onNewFolder,
                          ),
                          PopupMenuButton<FilesSort>(
                            tooltip: t('sortBy'),
                            icon: SfIcon('reorder', color: tk.textSupporting),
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
                            icon: SfIcon(_grid ? 'list' : 'grid', color: tk.textSupporting),
                            onPressed: () {
                              HapticFeedback.selectionClick();
                              setState(() => _grid = !_grid);
                            },
                          ),
                        ]),
                      ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(margin, 16, margin, 0),
                child: NSearchPill(
                  hint: t('searchNamesText'),
                  controller: _searchCtl,
                  onChanged: (v) => setState(() => _query = v.trim()),
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 40,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: EdgeInsets.symmetric(horizontal: margin),
                  children: [
                    chip(t('allScans'), atRoot && _scope == FilesScope.all, () => pick(FilesScope.all)),
                    chip(t('filterScans'), atRoot && _scope == FilesScope.scans, () => pick(FilesScope.scans)),
                    chip(t('filterPdfs'), atRoot && _scope == FilesScope.pdfs, () => pick(FilesScope.pdfs)),
                    chip(t('filterWord'), atRoot && _scope == FilesScope.word, () => pick(FilesScope.word)),
                    chip(t('filterText'), atRoot && _scope == FilesScope.text, () => pick(FilesScope.text)),
                    chip(t('filterPictures'), atRoot && _scope == FilesScope.pictures, () => pick(FilesScope.pictures)),
                    chip(t('filterSigned'), atRoot && _scope == FilesScope.signed, () => pick(FilesScope.signed)),
                    chip(t('favourites'), atRoot && _scope == FilesScope.favourites, () => pick(FilesScope.favourites),
                        sf: 'star'),
                    for (final f in folders)
                      chip(
                        f == Store.safeFolder ? t('safe') : f,
                        widget.folder == f,
                        () {
                          setState(() => _scope = FilesScope.folder);
                          widget.onSelectFolder(f);
                        },
                        sf: f == Store.safeFolder ? 'lock' : 'files',
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Expanded(child: body),
            ],
          ),
        ],
      ),
    );
  }
}
