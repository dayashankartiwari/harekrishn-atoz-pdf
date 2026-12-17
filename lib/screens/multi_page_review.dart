import 'dart:io';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../camera_page.dart';
import '../design/document_row.dart' show formatPagesCount;
import '../design/tokens.dart';
import '../edit_page.dart';
import '../imaging.dart';
import '../l10n.dart';
import '../store.dart';
import '../viewer_page.dart';
import 'import_session.dart';
import 'save_pdf_sheet.dart';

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
          style: TextButton.styleFrom(foregroundColor: AppTokens.of(ctx).destructive),
          child: Text(t('discardDraft')),
        ),
        FilledButton.icon(
          onPressed: () => Navigator.pop(ctx, LastPageAction.addPage),
          icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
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
      out.add(PreparedEditorPage(
        base: s.base,
        preview: prev,
        shown: shown,
        aspect: aspect,
        filter: s.filter,
        overlays: s.overlays,
      ));
    }
    return out;
  }

  @override
  State<MultiPageReviewScreen> createState() => _MultiPageReviewScreenState();
}

class _MultiPageReviewScreenState extends State<MultiPageReviewScreen> {
  static const _canvas = Color(0xFF101319);
  static const _surface = Color(0xFF1A1F29);
  static const _fg = Color(0xFFF4F6FA);
  static const _fgMuted = Color(0xFFA6B1C4);
  static const _accent = Color(0xFF90B4FF);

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
          action: SnackBarAction(
            label: t('undo'),
            onPressed: _undoDelete,
          ),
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
    if (from == to || from < 0 || to < 0 || from >= _pages.length || to >= _pages.length) return;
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
      final choice = await showModalBottomSheet<String>(
        context: context,
        showDragHandle: true,
        backgroundColor: _surface,
        builder: (ctx) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.photo_library_outlined, color: _accent),
                title: Text(t('photos'), style: const TextStyle(color: _fg)),
                onTap: () => Navigator.pop(ctx, 'photos'),
              ),
              ListTile(
                leading: const Icon(Icons.camera_alt_outlined, color: _accent),
                title: Text(t('camera'), style: const TextStyle(color: _fg)),
                onTap: () => Navigator.pop(ctx, 'camera'),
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
        _pages.add(PreparedEditorPage(
          base: bytes,
          preview: preview,
          shown: preview,
          aspect: aspect,
          filter: PageFilter.original,
        ));
      }
      _dirty = true;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _openEditorAt(int index) async {
    if (_saving || index < 0 || index >= _pages.length) return;
    final updated = await Navigator.push<List<PreparedEditorPage>>(
      context,
      MaterialPageRoute(
        builder: (_) => EditPage(
          doc: widget.doc,
          preloaded: _pages,
          initialIndex: index,
          returnPagesOnPop: true,
          filtersLanding: true,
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
    try {
      final savedPages = <PageSave>[];
      for (final p in _pages) {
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
        savedPages.add(PageSave(img, base: base, filter: p.filter, overlays: p.overlays));
      }

      final savedDoc = await Store.save(
        existing: widget.doc,
        name: opts.name,
        folder: widget.doc?.folder ?? widget.folder,
        pages: savedPages,
        pageSize: opts.pageSize,
        marginMode: opts.marginMode,
        password: opts.password.isEmpty ? null : opts.password,
      );

      if (!mounted) return;
      await Navigator.pushReplacement<void, ScanDoc?>(
        context,
        MaterialPageRoute(
          builder: (_) => ViewerPage(
            doc: savedDoc,
            confirmationMessage: t('savedInMyFiles'),
          ),
        ),
        result: savedDoc,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${t('couldNotFinish')}: $e')),
        );
      }
    } finally {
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

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final cols = width >= 680 ? 3 : 2;
    final countText = formatPagesCount(_pages.length);

    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmDiscard() && context.mounted) {
          Navigator.pop(context, null);
        }
      },
      child: Scaffold(
        backgroundColor: _canvas,
        appBar: AppBar(
          backgroundColor: _surface,
          foregroundColor: _fg,
          leading: IconButton(
            tooltip: t('close'),
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: () async {
              if (await _confirmDiscard() && context.mounted) {
                Navigator.pop(context, null);
              }
            },
          ),
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t('reviewPages'),
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: _fg),
              ),
              Text(
                countText,
                style: const TextStyle(fontSize: 12, color: _fgMuted, fontWeight: FontWeight.w500),
              ),
            ],
          ),
        ),
        body: Column(
          children: [
            if (_saving)
              const LinearProgressIndicator(
                minHeight: 2.5,
                backgroundColor: _surface,
                valueColor: AlwaysStoppedAnimation(_accent),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
              child: Text(
                t('reviewHint'),
                style: const TextStyle(fontSize: 12.5, color: _fgMuted),
              ),
            ),
            Expanded(
              child: GridView.builder(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  childAspectRatio: 0.72,
                ),
                itemCount: _pages.length + 1,
                itemBuilder: (context, index) {
                  if (index == _pages.length) {
                    return InkWell(
                      onTap: _saving ? null : _addPages,
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        decoration: BoxDecoration(
                          color: _surface.withValues(alpha: 0.7),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.add_photo_alternate_outlined, size: 30, color: _accent),
                            const SizedBox(height: 8),
                            Text(
                              t('addImages'),
                              style: const TextStyle(
                                color: _accent,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  final page = _pages[index];
                  return DragTarget<int>(
                    key: ValueKey(page.id),
                    onAcceptWithDetails: (details) => _reorder(details.data, index),
                    builder: (context, candidates, _) {
                      final isTarget = candidates.isNotEmpty;
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        decoration: BoxDecoration(
                          color: _surface,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isTarget ? _accent : Colors.white.withValues(alpha: 0.12),
                            width: isTarget ? 2 : 1,
                          ),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(13),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              GestureDetector(
                                onTap: () => _openEditorAt(index),
                                child: Container(
                                  color: const Color(0xFF141821),
                                  padding: const EdgeInsets.all(6),
                                  child: Image.memory(
                                    page.shown,
                                    fit: BoxFit.contain,
                                    gaplessPlayback: true,
                                  ),
                                ),
                              ),
                              Positioned(
                                top: 8,
                                left: 8,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.72),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    '${index + 1}',
                                    style: const TextStyle(
                                      color: _fg,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                              Positioned(
                                top: 6,
                                right: 6,
                                child: Semantics(
                                  button: true,
                                  label: '${t('deletePage')} ${index + 1}',
                                  child: Material(
                                    color: Colors.black.withValues(alpha: 0.72),
                                    shape: const CircleBorder(),
                                    child: InkWell(
                                      customBorder: const CircleBorder(),
                                      onTap: () => _deletePageAt(index),
                                      child: const SizedBox(
                                        width: 34,
                                        height: 34,
                                        child: Icon(
                                          Icons.delete_outline_rounded,
                                          size: 18,
                                          color: Color(0xFFFF7A85),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              Positioned(
                                bottom: 6,
                                right: 6,
                                child: Draggable<int>(
                                  data: index,
                                  feedback: Material(
                                    color: Colors.transparent,
                                    child: SizedBox(
                                      width: 110,
                                      height: 145,
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(12),
                                        child: Image.memory(page.shown, fit: BoxFit.cover),
                                      ),
                                    ),
                                  ),
                                  childWhenDragging: Opacity(
                                    opacity: 0.4,
                                    child: _dragHandleBadge(),
                                  ),
                                  child: _dragHandleBadge(),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Container(
            color: _surface,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            child: FilledButton.icon(
              onPressed: _saving || _pages.isEmpty ? null : _savePdfFlow,
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF2D7FF9),
                foregroundColor: Colors.white,
                minimumSize: const Size(double.infinity, 50),
              ),
              icon: const Icon(Icons.picture_as_pdf_rounded, size: 19),
              label: Text('${t('convertToPdf')} ($countText)'),
            ),
          ),
        ),
      ),
    );
  }

  Widget _dragHandleBadge() => Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.68),
          borderRadius: BorderRadius.circular(10),
        ),
        child: const Icon(
          Icons.drag_indicator_rounded,
          size: 18,
          color: _fgMuted,
        ),
      );
}
