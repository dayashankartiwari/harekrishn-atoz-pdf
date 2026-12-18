import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../design/document_row.dart';
import '../design/empty_state.dart';
import '../design/glass_surface.dart';
import '../design/tokens.dart';
import '../l10n.dart';
import '../store.dart';
import '../tools/tool_icon.dart';
import '../tools/tool_registry.dart';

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
  void dispose() {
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
          t(tool.subtitleKey).toLowerCase().contains(lower) ||
          tool.aliases.any((a) => a.toLowerCase().contains(lower));
    }).toList();

    // Store.all() already excludes Safe; also skip locked docs so nothing private leaks.
    final docs = <({ScanDoc doc, String excerpt, int pageIndex})>[];
    for (final d in Store.all()) {
      if (d.locked) continue;
      final nameMatch = d.name.toLowerCase().contains(lower);
      final textLower = d.text.toLowerCase();
      final idx = textLower.indexOf(lower);
      if (!nameMatch && idx < 0) continue;

      var excerpt = '';
      var pageIndex = 0;
      if (idx >= 0) {
        final start = (idx - 28).clamp(0, d.text.length);
        final end = (idx + lower.length + 48).clamp(0, d.text.length);
        excerpt = d.text.substring(start, end).replaceAll('\n', ' ').trim();
        if (start > 0) excerpt = '...$excerpt';
        if (end < d.text.length) excerpt = '$excerpt...';

        // Resolve page index if OCR json exists.
        final ocr = Store.loadOcr(d);
        if (ocr != null) {
          for (var i = 0; i < ocr.length; i++) {
            if (ocr[i].text.toLowerCase().contains(lower)) {
              pageIndex = i;
              break;
            }
          }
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
          TextField(
            controller: _ctrl,
            focusNode: widget.focusNode,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search_rounded),
              hintText: t('searchHintHome'),
              suffixIcon: _ctrl.text.isNotEmpty
                  ? IconButton(
                      tooltip: t('clear'),
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () {
                        _ctrl.clear();
                        _runSearch('');
                      },
                    )
                  : null,
            ),
            onChanged: (v) {
              setState(() {});
              _onQueryChanged(v);
            },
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
              Text(t('toolsTab'), style: AppType.section(context)),
              const SizedBox(height: AppSpace.s8),
              GlassSurface(
                child: Column(
                  children: [
                    for (var i = 0; i < _toolHits.length; i++) ...[
                      ListTile(
                        leading: ToolIcon(toolId: _toolHits[i].id, size: 30),
                        title: Text(
                          t(_toolHits[i].titleKey),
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
                            start: 62,
                            end: 14,
                          ),
                          child: Divider(
                            height: 1,
                            color: tk.divider.withValues(alpha: 0.55),
                          ),
                        ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: AppSpace.s20),
            ],
            if (_docHits.isNotEmpty) ...[
              Text(t('myFiles'), style: AppType.section(context)),
              const SizedBox(height: AppSpace.s8),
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
