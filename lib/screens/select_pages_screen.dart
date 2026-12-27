import 'dart:io';
import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../design/tokens.dart';
import '../l10n.dart';
import '../pdf_builder.dart';
import '../store.dart';

/// Shows every page of one document. The user ticks some pages and then shares, copies,
/// moves, splits out or deletes only those pages. The document is only changed by
/// Move, Split and Delete, and never left with no pages.
class SelectPagesScreen extends StatefulWidget {
  const SelectPagesScreen({super.key, required this.doc});

  final ScanDoc doc;

  @override
  State<SelectPagesScreen> createState() => _SelectPagesScreenState();
}

class _SelectPagesScreenState extends State<SelectPagesScreen> {
  late ScanDoc _doc = widget.doc;
  final Set<int> _sel = {};
  bool _busy = false;

  List<int> get _chosen => _sel.toList()..sort();

  void _msg(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m), persist: false));
  }

  /// Takes the chosen pages (and their recognised text, when the document has it).
  (List<PageSave>, List<OcrPage>?, String) _take(ScanDoc d, List<int> idx) {
    final pages = Store.loadPages(d);
    final ocr = Store.loadOcr(d);
    final subset = [for (final i in idx) pages[i]];
    final ocrSubset = ocr != null && ocr.length == pages.length ? [for (final i in idx) ocr[i]] : null;
    return (subset, ocrSubset, ocrSubset == null ? '' : ocrSubset.map((o) => o.text).join('\n\n'));
  }

  /// Rewrites the document without the chosen pages, then shows the new page list.
  Future<void> _removeFromDoc(List<int> idx) async {
    final d = _doc;
    final pages = Store.loadPages(d);
    final ocr = Store.loadOcr(d);
    final keep = [for (var i = 0; i < pages.length; i++) if (!idx.contains(i)) i];
    final keepOcr = ocr != null && ocr.length == pages.length ? [for (final i in keep) ocr[i]] : null;
    await Store.save(
      existing: d,
      name: d.name,
      folder: d.folder,
      pages: [for (final i in keep) pages[i]],
      ocr: keepOcr,
      text: keepOcr == null ? d.text : keepOcr.map((o) => o.text).join('\n\n'),
    );
    PaintingBinding.instance.imageCache.clear();
    _doc = Store.all().firstWhere((x) => x.id == d.id);
    _sel.clear();
  }

  bool _needPages({bool keepOne = false}) {
    if (_sel.isEmpty) {
      _msg(t('pgNeedOne'));
      return false;
    }
    if (keepOne && _sel.length >= _doc.pages) {
      _msg(t('pgKeepOne'));
      return false;
    }
    return true;
  }

  Future<void> _run(Future<void> Function() job, String done) async {
    setState(() => _busy = true);
    try {
      await job();
      _msg(done);
    } catch (e) {
      _msg('$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _share() async {
    if (!_needPages()) return;
    await _run(() async {
      final (pages, ocr, _) = _take(_doc, _chosen);
      final bytes = await buildPdf([for (final p in pages) await Store.renderPage(p, masked: true)], ocr: ocr);
      final dir = await getTemporaryDirectory();
      final safe = _doc.name.replaceAll(RegExp(r'[^A-Za-z0-9 _.-]'), '_');
      final f = File('${dir.path}/$safe (pages).pdf');
      await f.writeAsBytes(bytes, flush: true);
      await SharePlus.instance.share(ShareParams(files: [XFile(f.path)]));
    }, '');
  }

  Future<void> _newDoc({required bool remove}) async {
    if (!_needPages(keepOne: remove)) return;
    await _run(() async {
      final idx = _chosen;
      final (pages, ocr, text) = _take(_doc, idx);
      await Store.save(
        name: t('pgNewName').replaceAll('{name}', _doc.name),
        folder: _doc.folder,
        pages: pages,
        ocr: ocr,
        text: text,
      );
      if (remove) await _removeFromDoc(idx);
    }, t('pgMadeNew'));
  }

  Future<void> _move() async {
    if (!_needPages(keepOne: true)) return;
    final others = Store.all().where((o) => o.id != _doc.id && !o.isFile && !o.locked).toList();
    if (others.isEmpty) {
      _msg(t('mergeNone'));
      return;
    }
    final target = await showDialog<ScanDoc>(
      context: context,
      builder: (_) => SimpleDialog(
        title: Text(t('pgMoveTitle')),
        children: [
          for (final o in others)
            SimpleDialogOption(onPressed: () => Navigator.pop(context, o), child: Text(o.name)),
        ],
      ),
    );
    if (target == null || !mounted) return;
    await _run(() async {
      final idx = _chosen;
      final (pages, ocr, text) = _take(_doc, idx);
      final targetPages = Store.loadPages(target);
      final targetOcr = Store.loadOcr(target);
      final both = ocr != null && targetOcr != null && targetOcr.length == targetPages.length;
      await Store.save(
        existing: target,
        name: target.name,
        folder: target.folder,
        pages: [...targetPages, ...pages],
        ocr: both ? [...targetOcr, ...ocr] : null,
        text: both ? '${target.text}\n\n$text' : target.text,
      );
      await _removeFromDoc(idx);
    }, t('pgMoved'));
  }

  Future<void> _delete() async {
    if (!_needPages(keepOne: true)) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(t('pgDeleteAsk').replaceAll('{n}', '${_sel.length}')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(t('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(t('delete'))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _run(() => _removeFromDoc(_chosen), t('pgDeleted'));
  }

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final n = _doc.pages;
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(_sel.isEmpty ? t('pgMenu') : t('pgCount').replaceAll('{n}', '${_sel.length}')),
        actions: [
          TextButton(
            key: const ValueKey('pg_all'),
            onPressed: _busy ? null : () => setState(() => _sel.length == n ? _sel.clear() : _sel.addAll([for (var i = 0; i < n; i++) i])),
            child: Text(_sel.length == n ? t('pgNone') : t('pgAll')),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Align(alignment: AlignmentDirectional.centerStart, child: Text(t('pgHint'), style: AppType.metadata(context))),
          ),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 130,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 0.72,
              ),
              itemCount: n,
              itemBuilder: (_, i) {
                final on = _sel.contains(i);
                return GestureDetector(
                  key: ValueKey('pg_$i'),
                  onTap: _busy ? null : () => setState(() => on ? _sel.remove(i) : _sel.add(i)),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          color: tk.raised,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: on ? tk.primary : Colors.transparent, width: 3),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Image.file(_doc.page(i), fit: BoxFit.cover, cacheWidth: 260),
                      ),
                      Positioned(
                        left: 6,
                        bottom: 6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(6)),
                          child: Text('${i + 1}', style: const TextStyle(color: Colors.white, fontSize: 12)),
                        ),
                      ),
                      Positioned(
                        right: 6,
                        top: 6,
                        child: Icon(
                          on ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                          color: on ? tk.primary : Colors.white,
                          size: 24,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          if (_busy) const LinearProgressIndicator(),
          _GlassBar(
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _Act(Icons.ios_share_rounded, t('shareBtn'), _busy ? null : _share, 'pg_share'),
                  _Act(Icons.drive_file_move_outlined, t('pgMove'), _busy ? null : _move, 'pg_move'),
                  _Act(Icons.copy_rounded, t('pgCopy'), _busy ? null : () => _newDoc(remove: false), 'pg_copy'),
                  _Act(Icons.call_split_rounded, t('pgSplit'), _busy ? null : () => _newDoc(remove: true), 'pg_split'),
                  _Act(Icons.delete_outline_rounded, t('delete'), _busy ? null : _delete, 'pg_delete'),
                ],
              ),
            ),
          ),
          ),
        ],
      ),
    );
  }
}

/// Frosted-glass strip for the action bar. The blur is off when Reduced effects is on.
class _GlassBar extends StatelessWidget {
  const _GlassBar({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final box = DecoratedBox(
      decoration: BoxDecoration(
        color: tk.raised.withValues(alpha: reducedEffects.value ? 0.95 : 0.6),
        border: Border(top: BorderSide(color: tk.textSupporting.withValues(alpha: 0.25))),
      ),
      child: child,
    );
    return ClipRect(
      child: reducedEffects.value ? box : BackdropFilter(filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18), child: box),
    );
  }
}

class _Act extends StatelessWidget {
  const _Act(this.icon, this.label, this.onTap, this.keyName);

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final String keyName;

  @override
  Widget build(BuildContext context) => InkWell(
    key: ValueKey(keyName),
    onTap: onTap,
    borderRadius: BorderRadius.circular(10),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 24),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(fontSize: 12)),
        ],
      ),
    ),
  );
}
