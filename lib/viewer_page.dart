import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import 'export_dialog.dart';
import 'translate_page.dart';
import 'store.dart';
import 'l10n.dart';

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
          title: Text(t('pagesForNew')),
          content: SizedBox(
            width: 300,
            child: ListView(shrinkWrap: true, children: [
              for (var i = 0; i < d.pages; i++)
                CheckboxListTile(
                  title: Text('${t('page')} ${i + 1}'),
                  value: chosen.contains(i),
                  onChanged: (v) => set(() => v! ? chosen.add(i) : chosen.remove(i)),
                ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: Text(t('cancel'))),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(t('split'))),
          ],
        ),
      ),
    );
    if (ok != true) return;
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
              tooltip: t('shareBtn'),
              icon: const Icon(Icons.share),
              onPressed: () => exportDialog(context, d).catchError((Object e) => _msg('Could not share: $e')),
            ),
            IconButton(
              tooltip: t('split'),
              icon: const Icon(Icons.call_split),
              onPressed: d.pages > 1 ? _split : null,
            ),
          ],
        ),
        body: TabBarView(children: [
          PageView.builder(
            itemCount: d.pages,
            itemBuilder: (_, i) => Column(children: [
              Expanded(
                child: InteractiveViewer(
                  maxScale: 6,
                  child: Center(child: Image.file(d.page(i), fit: BoxFit.contain)),
                ),
              ),
              Padding(padding: const EdgeInsets.all(6), child: Text('${t('page')} ${i + 1} / ${d.pages}')),
            ]),
          ),
          d.text.trim().isEmpty
              ? Center(child: Text(t('noText')))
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
                        label: Text(t('copy')),
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: d.text));
                          _msg(t('copied'));
                        },
                      ),
                      const SizedBox(width: 12),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.translate),
                        label: Text(t('translate')),
                        onPressed: () => Navigator.push(context,
                            MaterialPageRoute(builder: (_) => TranslatePage(text: d.text))),
                      ),
                      const SizedBox(width: 12),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.share),
                        label: Text(t('shareText')),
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
