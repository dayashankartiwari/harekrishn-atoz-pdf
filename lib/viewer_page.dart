import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import 'design/empty_state.dart';
import 'design/tokens.dart';
import 'edit_page.dart';
import 'export_dialog.dart';
import 'l10n.dart';
import 'screens/ocr_screen.dart';
import 'store.dart';
import 'translate_page.dart';

class ViewerPage extends StatefulWidget {
  const ViewerPage({super.key, required this.doc, this.initialPage = 0});

  final ScanDoc doc;
  final int initialPage;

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
                    onChanged: (v) => set(() => v! ? chosen.add(i) : chosen.remove(i)),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: Text(t('cancel'))),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(t('extractPagesTitle'))),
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
      MaterialPageRoute(builder: (_) => EditPage(doc: _doc, folder: _doc.folder)),
    );
    if (!mounted) return;
    final refreshed = Store.list(_doc.folder).where((e) => e.id == _doc.id).firstOrNull;
    if (refreshed != null) setState(() => _doc = refreshed);
  }

  Future<void> _openOcr() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => OcrScreen(doc: _doc)),
    );
    if (!mounted) return;
    final refreshed = Store.list(_doc.folder).where((e) => e.id == _doc.id).firstOrNull;
    if (refreshed != null) setState(() => _doc = refreshed);
  }

  void _msg(String t) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  @override
  Widget build(BuildContext context) {
    final d = _doc;
    final tk = AppTokens.of(context);
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(d.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          bottom: TabBar(
            tabs: [
              Tab(text: t('documentTab')),
              Tab(text: t('textTool')),
            ],
          ),
          actions: [
            IconButton(
              tooltip: t('edit'),
              icon: const Icon(Icons.edit_outlined),
              onPressed: _openEdit,
            ),
            IconButton(
              tooltip: t('shareBtn'),
              icon: const Icon(Icons.ios_share_rounded),
              onPressed: () => exportDialog(context, d).catchError((Object e) => _msg('Could not share: $e')),
            ),
            PopupMenuButton<String>(
              onSelected: (action) {
                switch (action) {
                  case 'extract':
                    _split();
                  case 'ocr':
                    _openOcr();
                  case 'protect':
                    exportDialog(context, d, format: ExportFormat.pdf);
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(value: 'ocr', child: Text(t('extractTextTitle'))),
                if (d.pages > 1)
                  PopupMenuItem(value: 'extract', child: Text(t('extractPagesTitle'))),
                PopupMenuItem(value: 'protect', child: Text(t('pdfPassword'))),
              ],
            ),
          ],
        ),
        body: TabBarView(
          children: [
            Column(
              children: [
                Expanded(
                  child: PageView.builder(
                    controller: _pageCtrl,
                    itemCount: d.pages,
                    onPageChanged: (i) => setState(() => _pageIndex = i),
                    itemBuilder: (_, i) => InteractiveViewer(
                      maxScale: 6,
                      child: Center(
                        child: Image.file(
                          d.page(i),
                          fit: BoxFit.contain,
                          errorBuilder: (_, _, _) => Icon(Icons.broken_image_outlined, color: tk.textSupporting),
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
            ),
            d.text.trim().isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpace.s24),
                      child: EmptyState(
                        icon: Icons.description_outlined,
                        title: t('noTextYetTitle'),
                        subtitle: t('extractTextSub'),
                        primaryLabel: t('extractTextTitle'),
                        onPrimary: _openOcr,
                      ),
                    ),
                  )
                : Column(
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
                                icon: const Icon(Icons.translate_rounded, size: 18),
                                label: Text(t('translate')),
                                onPressed: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(builder: (_) => TranslatePage(text: d.text)),
                                ),
                              ),
                              OutlinedButton.icon(
                                icon: const Icon(Icons.ios_share_rounded, size: 18),
                                label: Text(t('shareText')),
                                onPressed: () => SharePlus.instance.share(ShareParams(text: d.text)),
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
