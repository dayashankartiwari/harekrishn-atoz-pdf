import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:share_plus/share_plus.dart';

import 'export_dialog.dart';
import 'translate_page.dart';
import 'store.dart';

class ViewerPage extends StatefulWidget {
  const ViewerPage({super.key, required this.doc});

  final ScanDoc doc;

  @override
  State<ViewerPage> createState() => _ViewerPageState();
}

class _ViewerPageState extends State<ViewerPage> {
  Future<void> _split() async {
    final d = widget.doc;
    final chosen = <int>{};
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (_, set) => AlertDialog(
          title: const Text('Pages for the new document'),
          content: SizedBox(
            width: 300,
            child: ListView(shrinkWrap: true, children: [
              for (var i = 0; i < d.pages; i++)
                CheckboxListTile(
                  title: Text('Page ${i + 1}'),
                  value: chosen.contains(i),
                  onChanged: (v) => set(() => v! ? chosen.add(i) : chosen.remove(i)),
                ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Split')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    if (chosen.isEmpty || chosen.length == d.pages) {
      _msg('Choose some pages, but not all');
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
    _msg('Created "${d.name} (part)"');
  }

  void _msg(String t) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  @override
  Widget build(BuildContext context) {
    final d = widget.doc;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(d.name),
          bottom: const TabBar(tabs: [Tab(text: 'PDF'), Tab(text: 'Text')]),
          actions: [
            IconButton(
              tooltip: 'Share or export',
              icon: const Icon(Icons.share),
              onPressed: () => exportDialog(context, d).catchError((Object e) => _msg('Could not share: $e')),
            ),
            IconButton(
              tooltip: 'Split pages into a new document',
              icon: const Icon(Icons.call_split),
              onPressed: d.pages > 1 ? _split : null,
            ),
          ],
        ),
        body: TabBarView(children: [
          PdfViewer.file(d.pdf.path),
          d.text.trim().isEmpty
              ? const Center(child: Text('No text. Save with OCR switched on.'))
              : Column(children: [
                  Expanded(child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: SelectableText(d.text),
                  )),
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      OutlinedButton.icon(
                        icon: const Icon(Icons.copy),
                        label: const Text('Copy'),
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: d.text));
                          _msg('Copied');
                        },
                      ),
                      const SizedBox(width: 12),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.translate),
                        label: const Text('Translate'),
                        onPressed: () => Navigator.push(context,
                            MaterialPageRoute(builder: (_) => TranslatePage(text: d.text))),
                      ),
                      const SizedBox(width: 12),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.share),
                        label: const Text('Share text'),
                        onPressed: () =>
                            SharePlus.instance.share(ShareParams(text: d.text)),
                      ),
                    ]),
                  ),
                ]),
        ]),
      ),
    );
  }
}
