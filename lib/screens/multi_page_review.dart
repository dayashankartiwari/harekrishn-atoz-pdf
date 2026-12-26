import 'dart:io';

import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../camera_page.dart';
import '../design/document_row.dart' show formatBytes;
import '../design/progress_sheet.dart';
import '../convert/convert_tools.dart' show convertScanPages, convertScanPagesToOffice;
import '../design/n_sheet.dart';
import '../design/sf_icons.dart';
import '../design/n_widgets.dart';
import '../design/tokens.dart';
import '../pickers.dart' show pdfToPages;
import '../edit_page.dart';
import '../imaging.dart';
import '../l10n.dart';
import '../store.dart';
import '../viewer_page.dart';
import 'import_session.dart';
import 'save_pdf_sheet.dart';
import '../design/glass_surface.dart' show showGlassSheet;

enum LastPageAction { addPage, cancel, discard }

/// Shared dialog when the user attempts to delete the final remaining page.
Future<LastPageAction?> showLastPageDialog(BuildContext context) {
  return showDialog<LastPageAction>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(t('lastPageTitle')),
      content: Text(t('lastPageBody')),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, LastPageAction.cancel),
          child: Text(t('cancel')),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, LastPageAction.discard),
          style: TextButton.styleFrom(
            foregroundColor: AppTokens.of(ctx).destructive,
          ),
          child: Text(t('discardDraft')),
        ),
        FilledButton.icon(
          onPressed: () => Navigator.pop(ctx, LastPageAction.addPage),
          icon: const SfIcon('gallery', size: 18),
          label: Text(t('addPage')),
        ),
      ],
    ),
  );
}

/// Revision 04.1 Multi-page Contact-Sheet Review screen.
/// Shows a 2-column thumbnail grid with page numbers, direct delete buttons,
/// separate drag handles, a single Add page tile, a subtle hint, and one
/// sticky Save PDF button with page count.
class MultiPageReviewScreen extends StatefulWidget {
  const MultiPageReviewScreen({
    super.key,
    required this.initialPages,
    this.doc,
    this.folder = '',
    this.initialName,
    this.onPickMore,
  });

  final List<PreparedEditorPage> initialPages;
  final ScanDoc? doc;
  final String folder;
  final String? initialName;
  final Future<List<Uint8List>> Function(BuildContext context)? onPickMore;

  static Future<List<PreparedEditorPage>> loadFromDoc(ScanDoc doc) async {
    final saved = Store.loadPages(doc);
    final out = <PreparedEditorPage>[];
    for (final s in saved) {
      final prev = await makePreview(s.base);
      final shown = await applyFilter(prev, s.filter);
      final im = await decodeImageFromList(shown);
      final aspect = im.height / im.width;
      im.dispose();
      out.add(
        PreparedEditorPage(
          base: s.base,
          preview: prev,
          shown: shown,
          aspect: aspect,
          filter: s.filter,
          overlays: s.overlays,
        ),
      );
    }
    return out;
  }

  @override
  State<MultiPageReviewScreen> createState() => _MultiPageReviewScreenState();
}

class _MultiPageReviewScreenState extends State<MultiPageReviewScreen> {
  int _cur = 0;
  late final PageController _pc = PageController();

  late final List<PreparedEditorPage> _pages = [
    for (final p in widget.initialPages) p.copy(),
  ];
  bool _dirty = false;
  bool _saving = false;
  bool _deleting = false;
  (PreparedEditorPage, int)? _lastDeleted;

  String get _defaultTitle =>
      widget.initialName ??
      widget.doc?.name ??
      'Scan ${DateTime.now().toString().substring(0, 16)}';

  Future<void> _deletePageAt(int index) async {
    if (_deleting || _saving || index < 0 || index >= _pages.length) return;
    _deleting = true;
    try {
      if (_pages.length <= 1) {
        final action = await showLastPageDialog(context);
        if (!mounted) return;
        switch (action) {
          case LastPageAction.addPage:
            await _addPages();
          case LastPageAction.discard:
            Navigator.pop(context, null);
          case LastPageAction.cancel || null:
            break;
        }
        return;
      }

      HapticFeedback.lightImpact();
      final removed = _pages[index].copy();
      setState(() {
        _pages.removeAt(index);
        _dirty = true;
        _lastDeleted = (removed, index);
      });

      final messenger = ScaffoldMessenger.of(context);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: Text(t('pageDeleted')),
          action: SnackBarAction(label: t('undo'), onPressed: _undoDelete),
        ),
      );
    } finally {
      _deleting = false;
    }
  }

  void _undoDelete() {
    final entry = _lastDeleted;
    if (entry == null || !mounted) return;
    final (page, idx) = entry;
    _lastDeleted = null;
    setState(() {
      final insertAt = idx.clamp(0, _pages.length);
      _pages.insert(insertAt, page);
    });
  }

  void _reorder(int from, int to) {
    if (from == to ||
        from < 0 ||
        to < 0 ||
        from >= _pages.length ||
        to >= _pages.length) {
      return;
    }
    HapticFeedback.selectionClick();
    setState(() {
      final item = _pages.removeAt(from);
      _pages.insert(to, item);
      _dirty = true;
    });
  }

  Future<void> _addPages() async {
    if (_saving) return;
    List<Uint8List> raw = [];
    if (widget.onPickMore != null) {
      raw = await widget.onPickMore!(context);
    } else {
      final choice = await showGlassSheet<String>(
        context: context,
        showDragHandle: true,
        builder: (ctx) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              NSheetTitle(t('addPagesTitle')),
              NSheetRow(
                sf: 'camera',
                hue: NHue.blue,
                title: t('camera'),
                subtitle: t('addCamSub'),
                onTap: () => Navigator.pop(ctx, 'camera'),
              ),
              NSheetRow(
                sf: 'gallery',
                hue: NHue.pink,
                title: Platform.isIOS ? t('photos') : t('galleryWord'),
                subtitle: Platform.isIOS ? t('addPhotosSub') : t('addGallerySub'),
                onTap: () => Navigator.pop(ctx, 'photos'),
              ),
              NSheetRow(
                sf: 'files',
                hue: NHue.green,
                title: t('filesWord'),
                subtitle: t('addFilesSub'),
                onTap: () => Navigator.pop(ctx, 'files'),
              ),
            ],
          ),
        ),
      );
      if (!mounted || choice == null) return;
      if (choice == 'photos') {
        final files = await ImagePicker().pickMultiImage();
        for (final f in files) {
          raw.add(await normalizeImage(await File(f.path).readAsBytes()));
        }
      } else if (choice == 'files') {
        final picked = await FilePicker.pickFiles(
          type: FileType.custom,
          allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png'],
        );
        for (final f in picked) {
          final path = f.path;
          if (path == null || !mounted) continue;
          if (path.toLowerCase().endsWith('.pdf')) {
            raw.addAll(await pdfToPages(context, path));
          } else {
            raw.add(await normalizeImage(await File(path).readAsBytes()));
          }
        }
      } else if (choice == 'camera') {
        final paths = await Navigator.push<List<String>>(
          context,
          MaterialPageRoute(builder: (_) => const CameraPage()),
        );
        if (paths != null) {
          for (final p in paths) {
            raw.add(await normalizeImage(await File(p).readAsBytes()));
          }
        }
      }
    }

    if (!mounted || raw.isEmpty) return;
    setState(() => _saving = true);
    try {
      for (final bytes in raw) {
        final preview = await makePreview(bytes);
        final im = await decodeImageFromList(preview);
        final aspect = im.height / im.width;
        im.dispose();
        _pages.add(
          PreparedEditorPage(
            base: bytes,
            preview: preview,
            shown: preview,
            aspect: aspect,
            filter: PageFilter.original,
          ),
        );
      }
      _dirty = true;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _openEditorAt(int index, {String tool = '', bool filters = true}) async {
    if (_saving || index < 0 || index >= _pages.length) return;
    final updated = await Navigator.push<List<PreparedEditorPage>>(
      context,
      MaterialPageRoute(
        builder: (_) => EditPage(
          doc: widget.doc,
          preloaded: _pages,
          initialIndex: index,
          returnPagesOnPop: true,
          filtersLanding: filters,
          startTool: tool,
          folder: widget.folder,
        ),
      ),
    );
    if (!mounted || updated == null) return;
    if (updated.isEmpty) {
      Navigator.pop(context, null);
      return;
    }
    setState(() {
      _pages
        ..clear()
        ..addAll(updated);
      _dirty = true;
    });
  }

  Future<void> _savePdfFlow() async {
    if (_saving || _pages.isEmpty) return;
    final opts = await showSavePdfSheet(
      context,
      initialName: _defaultTitle,
      pageCount: _pages.length,
      folderLabel: widget.folder.isEmpty ? null : widget.folder,
    );
    if (opts == null || !mounted) return;

    setState(() => _saving = true);
    final status = ValueNotifier<String>(t('creatingPdf'));
    var cancelled = false;
    showGlassSheet<void>(
      context: context,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (_) => ValueListenableBuilder<String>(
        valueListenable: status,
        builder: (_, v, _) => ProgressSheet(
          title: t('creatingPdf'),
          status: v,
          cancelLabel: t('cancel'),
          onCancel: () {
            cancelled = true;
            if (mounted) Navigator.of(context, rootNavigator: true).pop();
          },
        ),
      ),
    );
    var progressOpen = true;
    void closeProgress() {
      if (progressOpen && !cancelled && mounted) {
        Navigator.of(context, rootNavigator: true).pop();
      }
      progressOpen = false;
    }

    try {
      final savedPages = <PageSave>[];
      for (var i = 0; i < _pages.length; i++) {
        if (cancelled) return;
        status.value = t('preparingPage')
            .replaceAll('{current}', '${i + 1}')
            .replaceAll('{total}', '${_pages.length}');
        final p = _pages[i];
        var base = await p.loadFullSourceBytes();
        base = await normalizeImage(base);
        if (p.turns % 4 != 0) {
          base = await rotateTurns(base, p.turns % 4);
        }
        if (p.cropQuad != null && !p.cropQuad!.isFull) {
          base = await cropToQuad(base, p.cropQuad!);
        }
        var img = await applyFilterAndAdjust(
          base,
          p.filter,
          brightness: p.brightness,
          contrast: p.contrast,
        );
        if (p.overlays.isNotEmpty) {
          img = await bakeOverlays(img, p.overlays);
        }
        final finalImg = switch (opts.quality) {
          PdfQualityMode.original => img,
          PdfQualityMode.recommended => await compressForPdf(
            img,
            maxSide: 1800,
            quality: 84,
          ),
          PdfQualityMode.small => await compressForPdf(
            img,
            maxSide: 1300,
            quality: 72,
          ),
          PdfQualityMode.custom => await compressForPdf(
            img,
            maxSide: (opts.customMaxBytes ?? 500000) < 300000 ? 1200 : 1600,
            quality: (opts.customMaxBytes ?? 500000) < 300000 ? 68 : 80,
          ),
        };
        savedPages.add(
          PageSave(
            finalImg,
            base: base,
            filter: p.filter,
            overlays: p.overlays,
          ),
        );
      }

      if (cancelled) return;
      status.value = t('creatingPdf');
      final savedDoc = await Store.save(
        existing: widget.doc,
        name: opts.name,
        folder: widget.doc?.folder ?? widget.folder,
        pages: savedPages,
        pageSize: opts.pageSize,
        marginMode: opts.marginMode,
        password: opts.password.isEmpty ? null : opts.password,
      );

      closeProgress();
      if (cancelled || !mounted) return;
      final actualSize = formatBytes(savedDoc.pdfSizeBytes);
      final targetExceeded =
          opts.quality == PdfQualityMode.custom &&
          opts.customMaxBytes != null &&
          (savedDoc.pdfSizeBytes ?? 0) > opts.customMaxBytes!;
      final confirmMsg = targetExceeded
          ? '${t('pdfSavedSuccess')} ($actualSize — target ${formatBytes(opts.customMaxBytes!)} requires more compression)'
          : (actualSize.isNotEmpty
                ? '${t('pdfSavedSuccess')} ($actualSize)'
                : t('pdfSavedSuccess'));
      if (widget.doc != null) {
        Navigator.pop(context, savedDoc);
      } else {
        await Navigator.pushAndRemoveUntil<void>(
          context,
          MaterialPageRoute(
            builder: (_) =>
                ViewerPage(doc: savedDoc, confirmationMessage: confirmMsg),
          ),
          (route) => route.isFirst,
        );
      }
    } catch (e) {
      closeProgress();
      if (!cancelled && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${t('couldNotFinish')}: $e'),
            action: SnackBarAction(label: t('retry'), onPressed: _savePdfFlow),
          ),
        );
      }
    } finally {
      status.dispose();
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<bool> _confirmDiscard() async {
    if (!_dirty) return true;
    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('discardDraft')),
        content: Text(t('discardDraftConfirm')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(t('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: AppTokens.of(ctx).destructive,
            ),
            child: Text(t('discardDraft')),
          ),
        ],
      ),
    );
    return discard == true;
  }

  /// One page as an image with its crop, turn and filter applied. Used to read the words.
  Future<Uint8List> _renderForReading(PreparedEditorPage p) async {
    var base = await p.loadFullSourceBytes();
    base = await normalizeImage(base);
    if (p.turns % 4 != 0) base = await rotateTurns(base, p.turns % 4);
    if (p.cropQuad != null && !p.cropQuad!.isFull) base = await cropToQuad(base, p.cropQuad!);
    final img = await applyFilterAndAdjust(base, p.filter, brightness: p.brightness, contrast: p.contrast);
    return compressForPdf(img, maxSide: 2000, quality: 88);
  }

  Future<void> _rotateCurrent() async {
    if (_saving || _pages.isEmpty) return;
    final p = _pages[_cur];
    setState(() => _saving = true);
    try {
      final turned = [for (final o in p.overlays) await rotateOverlay(o, p.aspect)];
      final next = PreparedEditorPage(
        id: p.id,
        title: p.title,
        sourcePath: p.sourcePath,
        base: p.base,
        preview: await rotate90(p.preview),
        shown: await rotate90(p.shown),
        aspect: p.aspect == 0 ? 1 : 1 / p.aspect,
        filter: p.filter,
        cropQuad: p.cropQuad,
        brightness: p.brightness,
        contrast: p.contrast,
        turns: (p.turns + 1) % 4,
        revision: p.revision + 1,
        overlays: turned,
      );
      if (!mounted) return;
      setState(() {
        _pages[_cur] = next;
        _dirty = true;
      });
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _convertTo() async {
    if (_saving || _pages.isEmpty) return;
    final choice = await showGlassSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            NSheetTitle(t('convertToTitle'), subtitle: t('convertToSub')),
            NSheetRow(
              sf: 'd2pdf',
              hue: NHue.blue,
              title: 'PDF',
              subtitle: t('fmtPdfSub'),
              onTap: () => Navigator.pop(ctx, 'pdf'),
            ),
            NSheetRow(
              sf: 'i2doc',
              hue: NHue.pink,
              title: t('fmtWordTitle'),
              subtitle: t('fmtWordSub'),
              onTap: () => Navigator.pop(ctx, 'word'),
            ),
            NSheetRow(
              sf: 'p2doc',
              hue: NHue.green,
              title: t('fmtTextTitle'),
              subtitle: t('fmtTextSub'),
              onTap: () => Navigator.pop(ctx, 'text'),
            ),
            NSheetRow(
              sf: 'p2xls',
              hue: NHue.green,
              title: 'Excel',
              subtitle: '',
              onTap: () => Navigator.pop(ctx, 'excel'),
            ),
            NSheetRow(
              sf: 'p2ppt',
              hue: NHue.orange,
              title: 'PowerPoint',
              subtitle: '',
              onTap: () => Navigator.pop(ctx, 'ppt'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'pdf') {
      await _savePdfFlow();
      return;
    }
    setState(() => _saving = true);
    List<Uint8List> imgs;
    try {
      imgs = [for (final p in _pages) await _renderForReading(p)];
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${t('convFailed')}: $e')));
      }
      return;
    }
    if (!mounted) return;
    setState(() => _saving = false);
    if (choice == 'excel' || choice == 'ppt') {
      await convertScanPagesToOffice(context, imgs, _defaultTitle, excel: choice == 'excel');
    } else {
      await convertScanPages(context, imgs, _defaultTitle, word: choice == 'word');
    }
  }

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  Widget _pageCard(PreparedEditorPage page, int index) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(28, 16, 28, 8),
        child: AspectRatio(
          aspectRatio: page.aspect <= 0 ? 0.75 : 1 / page.aspect,
          child: GestureDetector(
            onTap: () => _openEditorAt(index),
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                boxShadow: const [BoxShadow(color: Color(0x40141E46), blurRadius: 36, offset: Offset(0, 16))],
              ),
              clipBehavior: Clip.antiAlias,
              child: page.shown.isEmpty
                  ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
                  : Image.memory(
                      page.shown,
                      fit: BoxFit.contain,
                      gaplessPlayback: true,
                      errorBuilder: (_, _, _) => const Center(child: SfIcon('gallery')),
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _thumbStrip() {
    final tk = AppTokens.of(context);
    return SizedBox(
      height: 62,
      child: ReorderableListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        buildDefaultDragHandles: true,
        itemCount: _pages.length,
        onReorder: (from, to) {
          if (to > from) to -= 1;
          _reorder(from, to);
          setState(() => _cur = to);
          _pc.jumpToPage(to);
        },
        itemBuilder: (_, i) {
          final p = _pages[i];
          final on = i == _cur;
          return Padding(
            key: ValueKey(p.id),
            padding: const EdgeInsets.only(right: 8),
            child: GestureDetector(
              onTap: () => _pc.animateToPage(i, duration: const Duration(milliseconds: 220), curve: Curves.easeOut),
              child: Container(
                width: 44,
                height: 56,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: on ? tk.primary : tk.glassBorder, width: on ? 2 : 1),
                ),
                clipBehavior: Clip.antiAlias,
                child: p.shown.isEmpty ? null : Image.memory(p.shown, fit: BoxFit.cover, cacheWidth: 120),
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final cur = _cur.clamp(0, _pages.isEmpty ? 0 : _pages.length - 1);
    final subtitle = t('pageNOfM').replaceAll('{n}', '${_pages.isEmpty ? 0 : cur + 1}').replaceAll('{m}', '${_pages.length}');

    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmDiscard() && context.mounted) {
          Navigator.pop(context, null);
        }
      },
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
                child: Row(
                  children: [
                    NChipButton(
                      icon: Icons.arrow_back_rounded,
                      tooltip: t('close'),
                      onTap: () async {
                        if (await _confirmDiscard() && context.mounted) Navigator.pop(context, null);
                      },
                    ),
                    Expanded(
                      child: Column(
                        children: [
                          Text(t('reviewScanTitle'),
                              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: tk.textPrimary)),
                          Text(subtitle, style: TextStyle(fontSize: 12.5, color: tk.textSupporting)),
                        ],
                      ),
                    ),
                    NChipButton(
                      sf: 'gallery',
                      tooltip: t('addPage'),
                      onTap: _saving ? null : _addPages,
                    ),
                    const SizedBox(width: 8),
                    NChipButton(
                      sf: 'delete',
                      tooltip: t('deletePage'),
                      onTap: _saving || _pages.isEmpty ? null : () => _deletePageAt(cur),
                    ),
                    const SizedBox(width: 8),
                    NGradientButton(
                      label: t('save'),
                      onTap: _saving || _pages.isEmpty ? null : _savePdfFlow,
                    ),
                  ],
                ),
              ),
              if (_saving) const LinearProgressIndicator(minHeight: 2.5),
              Expanded(
                child: _pages.isEmpty
                    ? const SizedBox.shrink()
                    : PageView.builder(
                        controller: _pc,
                        itemCount: _pages.length,
                        onPageChanged: (i) => setState(() => _cur = i),
                        itemBuilder: (_, i) => _pageCard(_pages[i], i),
                      ),
              ),
              if (_pages.length > 1) ...[_thumbStrip(), const SizedBox(height: 10)],
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                child: NGlass(
                  radius: 28,
                  fill: tk.panel,
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: NToolItem(
                              sf: 'crop',
                              hue: NHue.blue,
                              label: t('crop'),
                              onTap: _saving || _pages.isEmpty ? null : () => _openEditorAt(cur, tool: 'crop', filters: false),
                            ),
                          ),
                          Expanded(
                            child: NToolItem(
                              sf: 'filter',
                              hue: NHue.pink,
                              label: t('toolFilter'),
                              onTap: _saving || _pages.isEmpty ? null : () => _openEditorAt(cur),
                            ),
                          ),
                          Expanded(
                            child: NToolItem(
                              sf: 'rotate',
                              hue: NHue.green,
                              label: t('toolRotate'),
                              onTap: _saving || _pages.isEmpty ? null : _rotateCurrent,
                            ),
                          ),
                          Expanded(
                            child: NToolItem(
                              sf: 'erase',
                              hue: NHue.orange,
                              label: t('toolErase'),
                              onTap: _saving || _pages.isEmpty ? null : () => _openEditorAt(cur, tool: 'mask', filters: false),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: NGlass(
                              radius: 26,
                              height: 52,
                              onTap: _saving || _pages.isEmpty ? null : _convertTo,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  SfIcon('swap', size: 20, color: tk.textPrimary),
                                  const SizedBox(width: 8),
                                  Text(t('convertToTitle'),
                                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: tk.textPrimary)),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
