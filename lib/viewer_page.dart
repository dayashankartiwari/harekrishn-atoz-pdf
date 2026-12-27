import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import 'design/menu_row.dart';
import 'design/n_widgets.dart';
import 'design/sf_icons.dart';
import 'design/tokens.dart';
import 'edit_page.dart';
import 'export_dialog.dart';
import 'l10n.dart';
import 'screens/ocr_screen.dart';
import 'screens/reorder_pdf_screen.dart';
import 'store.dart';
import 'translate_page.dart';

class ViewerPage extends StatefulWidget {
  const ViewerPage({
    super.key,
    required this.doc,
    this.initialPage = 0,
    this.confirmationMessage,
  });

  final ScanDoc doc;
  final int initialPage;
  final String? confirmationMessage;

  @override
  State<ViewerPage> createState() => _ViewerPageState();
}

class _ViewerPageState extends State<ViewerPage> {
  late ScanDoc _doc = widget.doc;
  late final PageController _pageCtrl;
  late int _pageIndex;

  @override
  void initState() {
    super.initState();
    _pageIndex = widget.initialPage.clamp(0, (_doc.pages - 1).clamp(0, 9999));
    _pageCtrl = PageController(initialPage: _pageIndex);
    final msg = widget.confirmationMessage;
    if (msg != null && msg.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _msg(msg);
      });
    }
  }

  Future<void> _shareDirect() async {
    final box = context.findRenderObject() as RenderBox?;
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(_doc.pdf.path, mimeType: 'application/pdf')],
        sharePositionOrigin: box == null
            ? null
            : box.localToGlobal(Offset.zero) & box.size,
      ),
    );
  }

  Future<void> _saveToDevice() async {
    final bytes = await _doc.pdf.readAsBytes();
    final out = await FilePicker.saveFile(
      dialogTitle: t('saveToPhone'),
      fileName: '${_doc.name}.pdf',
      bytes: bytes,
    );
    if (out != null && mounted) {
      _msg(t('savedToDevice'));
    }
  }

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  Future<void> _split() async {
    final d = _doc;
    final chosen = <int>{};
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (_, set) => AlertDialog(
          title: Text(t('pagesForNew')),
          content: SizedBox(
            width: 300,
            child: ListView(
              shrinkWrap: true,
              children: [
                for (var i = 0; i < d.pages; i++)
                  CheckboxListTile(
                    title: Text('${t('page')} ${i + 1}'),
                    value: chosen.contains(i),
                    onChanged: (v) =>
                        set(() => v! ? chosen.add(i) : chosen.remove(i)),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(t('cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: MenuRow('split', t('extractPagesTitle')),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    if (chosen.isEmpty || chosen.length == d.pages) {
      _msg(t('chooseSomePages'));
      return;
    }
    final order = chosen.toList()..sort();
    final all = Store.loadPages(d);
    final allOcr = Store.loadOcr(d);
    final part = allOcr == null ? null : [for (final i in order) allOcr[i]];
    await Store.save(
      name: '${d.name} (part)',
      folder: d.folder,
      pages: [for (final i in order) all[i]],
      ocr: part,
      text: part?.map((p) => p.text).join('\n\n') ?? '',
    );
    if (mounted) _msg('Created "${d.name} (part)"');
  }

  Future<void> _openEdit() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => EditPage(doc: _doc, folder: _doc.folder),
      ),
    );
    if (!mounted) return;
    final refreshed = Store.list(_doc.folder)
        .where((e) => e.id == _doc.id)
        .firstOrNull;
    if (refreshed != null) setState(() => _doc = refreshed);
  }

  Future<void> _openOcr() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => OcrScreen(doc: _doc)),
    );
    if (!mounted) return;
    final refreshed = Store.list(_doc.folder)
        .where((e) => e.id == _doc.id)
        .firstOrNull;
    if (refreshed != null) setState(() => _doc = refreshed);
  }

  void _msg(String t) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  void _prefetchAdjacent(int index) {
    if (!mounted) return;
    for (final adj in [index - 1, index + 1]) {
      if (adj >= 0 && adj < _doc.pages) {
        final f = _doc.page(adj);
        if (f.existsSync()) {
          precacheImage(FileImage(f), context);
        }
      }
    }
  }

  Future<void> _openEditWithTool(String tool) async {
    final saved = await Navigator.push<ScanDoc>(
      context,
      MaterialPageRoute(
        builder: (_) => EditPage(doc: _doc, startTool: tool),
      ),
    );
    if (saved != null && mounted) {
      setState(() => _doc = saved);
    }
  }

  Future<void> _openOrganise() async {
    if (_doc.pages <= 1) {
      _msg(t('chooseSomePages'));
      return;
    }
    final bytes = await _doc.pdf.readAsBytes();
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ReorderPdfScreen(
          sourceBytes: bytes,
          sourceName: _doc.name,
          folder: _doc.folder,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = _doc;
    final tk = AppTokens.of(context);
    final hasText = d.text.trim().isNotEmpty;

    final bottomBar = SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        child: NGlass(
        radius: 24,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        child: Row(
          children: [
            _ViewerAction(
              sf: 'edit',
              hue: NHue.orange,
              label: t('edit'),
              onTap: _openEdit,
            ),
            _ViewerAction(
              sf: 'sign',
              hue: NHue.violet,
              label: t('sign'),
              onTap: () => _openEditWithTool('sign'),
            ),
            _ViewerAction(
              sf: 'reorder',
              hue: NHue.green,
              label: t('catOrganise'),
              onTap: _openOrganise,
            ),
            _ViewerAction(
              sf: 'share',
              hue: NHue.blue,
              label: t('exportTitle'),
              onTap: () => exportDialog(
                context,
                _doc,
              ).catchError((Object e) => _msg('Could not export: $e')),
            ),
          ],
        ),
        ),
      ),
    );

    final docView = Column(
      children: [
        Expanded(
          child: PageView.builder(
            controller: _pageCtrl,
            itemCount: d.pages,
            onPageChanged: (i) {
              setState(() => _pageIndex = i);
              _prefetchAdjacent(i);
            },
            itemBuilder: (_, i) => InteractiveViewer(
              key: ValueKey(d.page(i).path),
              maxScale: 6,
              child: Center(
                child: Image.file(
                  d.page(i),
                  fit: BoxFit.contain,
                  gaplessPlayback: false,
                  frameBuilder: (ctx, child, frame, wasSync) {
                    if (wasSync || frame != null) return child;
                    return const Center(
                      child: CircularProgressIndicator(strokeWidth: 2),
                    );
                  },
                  errorBuilder: (_, _, _) => Icon(
                    Icons.broken_image_outlined,
                    color: tk.textSupporting,
                  ),
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpace.s8),
          child: Text(
            '${t('page')} ${_pageIndex + 1} ${t('ofWord')} ${d.pages}',
            style: AppType.metadata(context),
          ),
        ),
      ],
    );

    final appBar = AppBar(
      title: Text(d.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      bottom: hasText
          ? TabBar(
              tabs: [
                Tab(text: t('documentTab')),
                Tab(text: t('textTool')),
              ],
            )
          : null,
      actions: [
        IconButton(
          tooltip: t('shareBtn'),
          icon: const SfIcon('share', size: 22),
          onPressed: () => _shareDirect().catchError(
            (Object e) => _msg('Could not share: $e'),
          ),
        ),
        PopupMenuButton<String>(
          onSelected: (action) {
            switch (action) {
              case 'saveDevice':
                _saveToDevice().catchError(
                  (Object e) => _msg('Could not save: $e'),
                );
              case 'exportCopy':
                exportDialog(
                  context,
                  d,
                ).catchError((Object e) => _msg('Could not export: $e'));
              case 'extract':
                _split();
              case 'ocr':
                _openOcr();
              case 'protect':
                exportDialog(context, d, format: ExportFormat.pdf);
            }
          },
          itemBuilder: (_) => [
            PopupMenuItem(value: 'saveDevice', child: MenuRow('imp', t('saveToPhone'))),
            PopupMenuItem(value: 'exportCopy', child: MenuRow('d2pdf', t('exportCopy'))),
            PopupMenuItem(value: 'ocr', child: MenuRow('etext', t('extractTextTitle'))),
            if (d.pages > 1)
              PopupMenuItem(
                value: 'extract',
                child: MenuRow('split', t('extractPagesTitle')),
              ),
            PopupMenuItem(value: 'protect', child: MenuRow('lock', t('pdfPassword'))),
          ],
        ),
      ],
    );

    if (!hasText) {
      return Scaffold(
        appBar: appBar,
        body: docView,
        bottomNavigationBar: bottomBar,
      );
    }

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: appBar,
        bottomNavigationBar: bottomBar,
        body: TabBarView(
          children: [
            docView,
            Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(AppSpace.s16),
                    child: SelectableText(d.text, style: AppType.body(context)),
                  ),
                ),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpace.s12),
                    child: Wrap(
                      spacing: AppSpace.s12,
                      runSpacing: AppSpace.s8,
                      alignment: WrapAlignment.center,
                      children: [
                        OutlinedButton.icon(
                          icon: const Icon(Icons.copy_rounded, size: 18),
                          label: Text(t('copy')),
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: d.text));
                            _msg(t('copied'));
                          },
                        ),
                        OutlinedButton.icon(
                          icon: const SfIcon('globe', size: 18),
                          label: Text(t('translate')),
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => TranslatePage(text: d.text),
                            ),
                          ),
                        ),
                        OutlinedButton.icon(
                          icon: const SfIcon('share', size: 18),
                          label: Text(t('shareText')),
                          onPressed: () => SharePlus.instance.share(
                            ShareParams(text: d.text),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ViewerAction extends StatelessWidget {
  const _ViewerAction({
    required this.sf,
    required this.hue,
    required this.label,
    required this.onTap,
  });

  final String sf;
  final NHue hue;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              NIconTile(sf: sf, hue: hue, size: 40),
              const SizedBox(height: 4),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppType.metadata(
                  context,
                ).copyWith(color: tk.textPrimary, fontWeight: FontWeight.w500),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
