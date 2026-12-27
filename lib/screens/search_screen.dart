import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../design/document_row.dart';
import '../design/empty_state.dart';
import '../design/n_widgets.dart';
import '../design/tokens.dart';
import '../l10n.dart';
import '../search_index.dart';
import '../store.dart';
import '../tools/tool_icon.dart';
import '../tools/tool_registry.dart';

/// Convert tools are shown as 'To Word · From photos' etc. Other tools keep their own title.
const _convertTitle = <String, (String, String)>{
  'import_photos': ('toPdf', 'fromPhotos'),
  'docx_to_pdf': ('toPdf', 'fromWord'),
  'image_to_docx': ('toWord', 'fromPhotos'),
  'pdf_to_docx': ('toWord', 'fromPdf'),
  'pdf_to_images': ('toImage', 'fromPdf'),
  'docx_to_images': ('toImage', 'fromWord'),
  'extract_text': ('toText', 'fromPdf'),
};

String _toolTitle(ToolSpec tool) {
  final c = _convertTitle[tool.id];
  if (c == null) return t(tool.titleKey);
  return '${t(c.$1)} · ${t(c.$2)}';
}

class SearchScreen extends StatefulWidget {
  const SearchScreen({
    super.key,
    required this.focusNode,
    required this.bottomClearance,
    required this.onRunTool,
    required this.onOpenDoc,
  });

  final FocusNode focusNode;
  final double bottomClearance;
  final ValueChanged<ToolSpec> onRunTool;
  final void Function(ScanDoc doc, {int initialPage}) onOpenDoc;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _ctrl = TextEditingController();
  Timer? _debounce;
  int _seq = 0;
  String _query = '';
  List<ToolSpec> _toolHits = [];
  List<({ScanDoc doc, String excerpt, int pageIndex})> _docHits = [];

  @override
  void initState() {
    super.initState();
    SearchIndex.progress.addListener(_onIndexProgress);
  }

  // A document just got its text read: show it in the results of the current search.
  void _onIndexProgress() {
    if (mounted && _query.isNotEmpty) _runSearch(_query);
  }

  @override
  void dispose() {
    SearchIndex.progress.removeListener(_onIndexProgress);
    _debounce?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    final token = ++_seq;
    _debounce = Timer(const Duration(milliseconds: 200), () {
      if (!mounted || token != _seq) return;
      _runSearch(value.trim());
    });
  }

  void _runSearch(String q) {
    if (q.isEmpty) {
      setState(() {
        _query = '';
        _toolHits = [];
        _docHits = [];
      });
      return;
    }

    final lower = q.toLowerCase();
    final tools = allTools.where((tool) {
      return t(tool.titleKey).toLowerCase().contains(lower) ||
          _toolTitle(tool).toLowerCase().contains(lower) ||
          t(tool.subtitleKey).toLowerCase().contains(lower) ||
          tool.aliases.any((a) => a.toLowerCase().contains(lower));
    }).toList();

    // Store.all() already excludes Safe; also skip locked docs so nothing private leaks.
    // Every word typed must be in the name or the text, in any order.
    final words = lower.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final docs = <({ScanDoc doc, String excerpt, int pageIndex})>[];
    for (final d in Store.all().where((d) => !d.isFile)) {
      if (d.locked) continue;
      final nameLower = d.name.toLowerCase();
      final textLower = d.text.toLowerCase();
      final nameMatch = words.every(nameLower.contains);
      final textMatch = words.every(textLower.contains);
      if (!nameMatch && !textMatch) continue;

      var excerpt = '';
      var pageIndex = 0;
      if (textMatch) {
        final idx = textLower.indexOf(words.first);
        final start = (idx - 28).clamp(0, d.text.length);
        final end = (idx + words.first.length + 48).clamp(0, d.text.length);
        excerpt = d.text.substring(start, end).replaceAll('\n', ' ').trim();
        if (start > 0) excerpt = '...$excerpt';
        if (end < d.text.length) excerpt = '$excerpt...';

        // Page with all the words, else the first page with the first word.
        final ocr = Store.loadOcr(d);
        if (ocr != null) {
          var found = ocr.indexWhere((p) {
            final pt = p.text.toLowerCase();
            return words.every(pt.contains);
          });
          if (found < 0) found = ocr.indexWhere((p) => p.text.toLowerCase().contains(words.first));
          if (found >= 0) pageIndex = found;
        }
      }
      docs.add((doc: d, excerpt: excerpt, pageIndex: pageIndex));
    }

    setState(() {
      _query = q;
      _toolHits = tools;
      _docHits = docs;
    });
  }

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final margin = pageHorizontalMargin(MediaQuery.sizeOf(context).width);

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          margin,
          AppSpace.s12,
          margin,
          widget.bottomClearance,
        ),
        children: [
          NHeader(label: appBrandWorkingName, title: t('searchHintHome')),
          const SizedBox(height: 16),
          NGlass(
            radius: 26,
            height: 52,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(children: [
              Icon(Icons.search_rounded, size: 20, color: tk.textSupporting),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _ctrl,
                  focusNode: widget.focusNode,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: t('searchHintHome'),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                    isDense: true,
                  ),
                  onChanged: (v) {
                    setState(() {});
                    _onQueryChanged(v);
                  },
                ),
              ),
              if (_ctrl.text.isNotEmpty)
                GestureDetector(
                  onTap: () {
                    _ctrl.clear();
                    _runSearch('');
                  },
                  child: Icon(Icons.close_rounded, size: 20, color: tk.textSupporting),
                ),
            ]),
          ),
          ValueListenableBuilder<({int done, int total})>(
            valueListenable: SearchIndex.progress,
            builder: (_, p, _) => p.total == 0
                ? const SizedBox.shrink()
                : Padding(
                    padding: const EdgeInsets.only(top: AppSpace.s8),
                    child: Text(
                      '${t('indexingDocs')}: ${p.done} / ${p.total}',
                      style: AppType.metadata(context),
                    ),
                  ),
          ),
          const SizedBox(height: AppSpace.s20),
          if (_query.isEmpty)
            EmptyState(
              icon: Icons.search_rounded,
              title: t('searchHintHome'),
              subtitle: t('noMatchesSub'),
            )
          else if (_toolHits.isEmpty && _docHits.isEmpty)
            EmptyState(
              icon: Icons.search_off_rounded,
              title: t('noMatchesTitle'),
              subtitle: t('noMatchesSub'),
            )
          else ...[
            if (_toolHits.isNotEmpty) ...[
              Text(t('toolsTab'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800).copyWith(color: tk.textPrimary)),
              const SizedBox(height: 10),
              NGlass(
                radius: 26,
                child: Column(
                  children: [
                    for (var i = 0; i < _toolHits.length; i++) ...[
                      ListTile(
                        leading: ToolIcon(toolId: _toolHits[i].id, size: 38),
                        title: Text(
                          _toolTitle(_toolHits[i]),
                          style: AppType.toolTitle(context),
                        ),
                        subtitle: Text(
                          t(_toolHits[i].subtitleKey),
                          style: AppType.metadata(context),
                        ),
                        trailing: Icon(
                          Icons.chevron_right_rounded,
                          size: 20,
                          color: tk.textSupporting,
                        ),
                        onTap: () => widget.onRunTool(_toolHits[i]),
                      ),
                      if (i + 1 < _toolHits.length)
                        Padding(
                          padding: const EdgeInsetsDirectional.only(
                            start: 66,
                            end: 14,
                          ),
                          child: Divider(
                            height: 1,
                            color: const Color(0x2E788CBE),
                          ),
                        ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: AppSpace.s20),
            ],
            if (_docHits.isNotEmpty) ...[
              Text(t('myFiles'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800).copyWith(color: tk.textPrimary)),
              const SizedBox(height: 10),
              for (var i = 0; i < _docHits.length; i++) ...[
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DocumentRow(
                      doc: _docHits[i].doc,
                      pagesLabel: t('pagesWord'),
                      onTap: () => widget.onOpenDoc(
                        _docHits[i].doc,
                        initialPage: _docHits[i].pageIndex,
                      ),
                    ),
                    if (_docHits[i].excerpt.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
                        child: Text(
                          '${t('page')} ${_docHits[i].pageIndex + 1}: ${_docHits[i].excerpt}',
                          style: AppType.metadata(context)
                              .copyWith(color: tk.ocr),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                ),
                if (i + 1 < _docHits.length)
                  const SizedBox(height: AppSpace.s12),
              ],
            ],
          ],
        ],
      ),
    );
  }
}
