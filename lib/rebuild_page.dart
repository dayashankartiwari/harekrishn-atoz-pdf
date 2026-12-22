import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'export_dialog.dart';
import 'design/n_sheet.dart';
import 'design/n_widgets.dart';
import 'l10n.dart';
import 'ocr.dart';
import 'rebuild_core.dart';
import 'store.dart';

/// Word-style editor (optional): reads every page, lets the user change the lines like in a
/// document, and creates a clean PDF where printed text is real text. The saved document in the
/// library is not changed.
class RebuildPage extends StatefulWidget {
  const RebuildPage({super.key, required this.doc});

  final ScanDoc doc;

  @override
  State<RebuildPage> createState() => _RebuildPageState();
}

class _RebuildPageState extends State<RebuildPage> {
  final List<RPage> _pages = [];
  String _status = '';
  bool _busy = true;
  double _textScale = 1.0;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _analyze();
  }

  Future<void> _analyze() async {
    try {
      final script = await loadOcrScript();
      final saves = Store.loadPages(widget.doc);
      for (var i = 0; i < saves.length; i++) {
        if (!mounted) return;
        setState(() => _status = '${t('readingPage')} ${i + 1} / ${saves.length}');
        final jpg = await Store.renderPage(saves[i], masked: true, watermark: true);
        final (w, h, found) = await recognizeWordLines(jpg, script);
        final lines = <RLine>[
          for (final l in found)
            if (l.words.isNotEmpty)
              () {
                final box = l.words.map((x) => x.box).reduce((a, b) => a.union(b));
                return RLine(l.words.map((x) => x.text).join(' '), box.left, box.top, box.right, box.bottom);
              }()
        ];
        final (papers, inks) =
            await compute(_colours, (jpg, [for (final l in lines) [l.l, l.t, l.r, l.b]]));
        for (var k = 0; k < lines.length; k++) {
          lines[k].paper = papers[k];
          lines[k].ink = inks[k];
        }
        _pages.add(RPage(jpg, w, h, lines));
      }
    } catch (e) {
      _error = e;
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _export() async {
    setState(() {
      _busy = true;
      _status = t('exportClean');
    });
    try {
      final sans = (await rootBundle.load('assets/fonts/NotoSans-Regular.ttf')).buffer.asUint8List();
      final deva = (await rootBundle.load('assets/fonts/NotoSansDevanagari-Regular.ttf')).buffer.asUint8List();
      final bytes = await compute(_build, (_pages, sans, deva, _textScale));
      final dir = await getTemporaryDirectory();
      final safe = widget.doc.name.replaceAll(RegExp(r'[^A-Za-z0-9 _.-]'), '_');
      final f = File('${dir.path}/$safe (clean).pdf');
      await f.writeAsBytes(bytes);
      if (mounted) await deliverFile(context, f);
    } catch (e) {
      if (mounted) {
        await showDialog<void>(
          context: context,
          builder: (_) => AlertDialog(
            title: Text(t('couldNotFinish')),
            content: SingleChildScrollView(child: SelectableText('$e')),
            actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(t('ok')))],
          ),
        );
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(t('wordEditor'))),
      body: _busy
          ? Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const CircularProgressIndicator(),
                const SizedBox(height: 16),
                Text(_status),
              ]),
            )
          : _error != null
              ? Center(child: Padding(padding: const EdgeInsets.all(16), child: SelectableText('$_error')))
              : Column(children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                    child: Text(t('wordNote'), style: const TextStyle(fontSize: 12, color: Colors.grey)),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: NGlass(
                      padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
                      child: Row(children: [
                        const NIconTile(sf: 'atext', hue: NHue.orange, size: 38),
                        const SizedBox(width: 12),
                        Text(t('textSize'), style: const TextStyle(fontWeight: FontWeight.w800)),
                        Expanded(
                          child: Slider(
                              min: 0.8, max: 1.2, divisions: 8, value: _textScale, onChanged: (v) => setState(() => _textScale = v)),
                        ),
                      ]),
                    ),
                  ),
                  Expanded(
                    child: ListView(padding: const EdgeInsets.fromLTRB(12, 0, 12, 12), children: [
                      for (final (i, p) in _pages.indexed) ...[
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Text('${t('page')} ${i + 1}', style: const TextStyle(fontWeight: FontWeight.w700)),
                        ),
                        for (final ln in p.lines)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: ln.rebuild
                                ? TextFormField(
                                    initialValue: ln.text,
                                    maxLines: null,
                                    onChanged: (v) => ln.text = v,
                                    decoration: const InputDecoration(isDense: true),
                                  )
                                : Opacity(
                                    opacity: 0.5,
                                    child: Text(ln.text, style: const TextStyle(fontStyle: FontStyle.italic))),
                          ),
                      ],
                    ]),
                  ),
                  SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: SizedBox(
                        width: double.infinity,
                        child: NGradientButton(
                            label: t('exportClean'), height: 52, onTap: _pages.isEmpty ? null : _export),
                      ),
                    ),
                  ),
                ]),
    );
  }
}

(List<List<int>>, List<List<int>>) _colours((Uint8List, List<List<double>>) a) => sampleColours(a.$1, a.$2);

Future<Uint8List> _build((List<RPage>, Uint8List, Uint8List, double) a) => buildCleanPdf(a.$1, a.$2, a.$3, a.$4);
