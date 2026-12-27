import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../design/menu_row.dart';
import '../design/sf_icons.dart';
import '../design/tokens.dart';
import '../l10n.dart';
import '../pdf_ops/pdf_engine.dart';
import '../pdf_ops/pdf_save_helper.dart';
import '../viewer_page.dart';

class ReorderPdfScreen extends StatefulWidget {
  const ReorderPdfScreen({
    super.key,
    required this.sourceBytes,
    required this.sourceName,
    this.folder = '',
  });

  final Uint8List sourceBytes;
  final String sourceName;
  final String folder;

  @override
  State<ReorderPdfScreen> createState() => _ReorderPdfScreenState();
}

class _ReorderPdfScreenState extends State<ReorderPdfScreen> {
  PdfInspectInfo? _info;
  List<Uint8List> _thumbs = const [];
  List<int> _order = [];
  final List<List<int>> _undo = [];
  final List<List<int>> _redo = [];
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final info = inspectPdf(widget.sourceBytes);
      final thumbs = await renderPdfThumbnails(
        widget.sourceBytes,
        maxSide: 300,
      );
      if (!mounted) return;
      setState(() {
        _info = info;
        _thumbs = thumbs;
        _order = List.generate(info.pageCount, (i) => i);
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '$e';
          _loading = false;
        });
      }
    }
  }

  void _applyOrder(List<int> next) {
    _undo.add([..._order]);
    _redo.clear();
    setState(() => _order = next);
  }

  void _move(int from, int to) {
    if (from == to ||
        from < 0 ||
        to < 0 ||
        from >= _order.length ||
        to >= _order.length) {
      return;
    }
    final next = [..._order];
    final item = next.removeAt(from);
    next.insert(to, item);
    HapticFeedback.selectionClick();
    _applyOrder(next);
  }

  Future<void> _moveToDialog(int from) async {
    final target = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text('Move page ${from + 1} to'),
        children: [
          for (var i = 0; i < _order.length; i++)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, i),
              child: Text('Position ${i + 1}'),
            ),
        ],
      ),
    );
    if (target != null) _move(from, target);
  }

  Future<void> _saveCopy() async {
    final info = _info;
    if (info == null || _saving) return;
    if (!await confirmSignedPdfModification(context, info)) return;
    if (!mounted) return;
    setState(() => _saving = true);
    try {
      final outBytes = await reorderPdfAsync(widget.sourceBytes, _order);
      final saved = await savePdfCopyToStore(
        name: '${widget.sourceName} (reordered)',
        folder: widget.folder,
        pdfBytes: outBytes,
      );
      if (!mounted) return;
      await Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) =>
              ViewerPage(doc: saved, confirmationMessage: t('pdfSavedSuccess')),
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(t('reorderPdfTitle')),
        actions: [
          IconButton(
            tooltip: t('undo'),
            icon: const Icon(Icons.undo_rounded),
            onPressed: _undo.isEmpty
                ? null
                : () {
                    _redo.add([..._order]);
                    setState(() => _order = _undo.removeLast());
                  },
          ),
          IconButton(
            tooltip: t('redo'),
            icon: const Icon(Icons.redo_rounded),
            onPressed: _redo.isEmpty
                ? null
                : () {
                    _undo.add([..._order]);
                    setState(() => _order = _redo.removeLast());
                  },
          ),
          TextButton(
            onPressed: _loading
                ? null
                : () => _applyOrder(List.generate(_order.length, (i) => i)),
            child: Text(t('reset')),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(_error!),
              ),
            )
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpace.s16,
                    AppSpace.s8,
                    AppSpace.s16,
                    0,
                  ),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      'Hold and drag pages to reorder, or tap ···',
                      style: AppType.metadata(context),
                    ),
                  ),
                ),
                Expanded(
                  child: GridView.builder(
                    padding: const EdgeInsets.all(AppSpace.s16),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                          childAspectRatio: 0.74,
                        ),
                    itemCount: _order.length,
                    itemBuilder: (_, idx) {
                      final origIdx = _order[idx];
                      final thumb = origIdx < _thumbs.length
                          ? _thumbs[origIdx]
                          : null;
                      return DragTarget<int>(
                        onAcceptWithDetails: (d) => _move(d.data, idx),
                        builder: (_, candidates, _) {
                          final card = Container(
                            decoration: BoxDecoration(
                              color: tk.panel,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: candidates.isNotEmpty
                                    ? tk.primary
                                    : tk.glassBorder,
                                width: candidates.isNotEmpty ? 2 : 1,
                              ),
                            ),
                            padding: const EdgeInsets.all(8),
                            child: Column(
                              children: [
                                Expanded(
                                  child: GestureDetector(
                                    onTap: thumb == null
                                        ? null
                                        : () => showDialog<void>(
                                            context: context,
                                            builder: (_) => Dialog(
                                              child: Image.memory(
                                                thumb,
                                                fit: BoxFit.contain,
                                              ),
                                            ),
                                          ),
                                    child: thumb != null
                                        ? Image.memory(
                                            thumb,
                                            fit: BoxFit.contain,
                                          )
                                        : SfIcon(
                                            'pdfpage',
                                            color: tk.textSupporting,
                                          ),
                                  ),
                                ),
                                Row(
                                  children: [
                                    Text(
                                      '${idx + 1}',
                                      style: AppType.toolTitle(context),
                                    ),
                                    const Spacer(),
                                    PopupMenuButton<String>(
                                      icon: const Icon(
                                        Icons.more_horiz_rounded,
                                        size: 20,
                                      ),
                                      onSelected: (v) {
                                        if (v == 'earlier') _move(idx, idx - 1);
                                        if (v == 'later') _move(idx, idx + 1);
                                        if (v == 'to') _moveToDialog(idx);
                                      },
                                      itemBuilder: (_) => [
                                        if (idx > 0)
                                          const PopupMenuItem(
                                            value: 'earlier',
                                            child: MenuRow('reorder', 'Move earlier'),
                                          ),
                                        if (idx + 1 < _order.length)
                                          const PopupMenuItem(
                                            value: 'later',
                                            child: MenuRow('reorder', 'Move later'),
                                          ),
                                        const PopupMenuItem(
                                          value: 'to',
                                          child: MenuRow('move', 'Move to page…'),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          );
                          return LongPressDraggable<int>(
                            data: idx,
                            feedback: Material(
                              color: Colors.transparent,
                              child: SizedBox(
                                width: 140,
                                height: 180,
                                child: card,
                              ),
                            ),
                            childWhenDragging: Opacity(
                              opacity: 0.35,
                              child: card,
                            ),
                            child: card,
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.s16),
          child: FilledButton(
            style: FilledButton.styleFrom(
              disabledBackgroundColor: tk.raised,
              disabledForegroundColor: tk.textSupporting,
            ),
            onPressed: _saving || _loading || _error != null || _undo.isEmpty
                ? null
                : _saveCopy,
            child: _saving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text('Save a copy'),
          ),
        ),
      ),
    );
  }
}
