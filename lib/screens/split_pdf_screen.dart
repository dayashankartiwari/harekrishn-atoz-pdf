import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../design/n_widgets.dart';
import '../design/sf_icons.dart';
import '../design/tokens.dart';
import '../l10n.dart';
import '../pdf_ops/pdf_engine.dart';
import '../pdf_ops/pdf_save_helper.dart';
import '../store.dart';
import '../viewer_page.dart';

enum SplitMode { afterBoundary, individualPages, customRanges }

class SplitPdfScreen extends StatefulWidget {
  const SplitPdfScreen({
    super.key,
    required this.sourceBytes,
    required this.sourceName,
    this.folder = '',
  });

  final Uint8List sourceBytes;
  final String sourceName;
  final String folder;

  @override
  State<SplitPdfScreen> createState() => _SplitPdfScreenState();
}

class _SplitPdfScreenState extends State<SplitPdfScreen> {
  PdfInspectInfo? _info;
  List<Uint8List> _thumbs = const [];
  String? _error;
  bool _loading = true;
  bool _saving = false;

  SplitMode _mode = SplitMode.afterBoundary;
  final Set<int> _splitAfter =
      {}; // 0-based page index after which a split occurs
  late final TextEditingController _rangesCtrl = TextEditingController(
    text: '1-2',
  );
  late final TextEditingController _baseNameCtrl = TextEditingController(
    text: '${widget.sourceName} (part)',
  );

  List<ScanDoc>? _results;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _rangesCtrl.dispose();
    _baseNameCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final info = inspectPdf(widget.sourceBytes);
      final thumbs = await renderPdfThumbnails(
        widget.sourceBytes,
        maxSide: 260,
      );
      if (!mounted) return;
      setState(() {
        _info = info;
        _thumbs = thumbs;
        _loading = false;
        if (info.pageCount > 1) {
          _splitAfter.add((info.pageCount ~/ 2) - 1);
          _rangesCtrl.text =
              '1-${info.pageCount ~/ 2}, ${(info.pageCount ~/ 2) + 1}-${info.pageCount}';
        }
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

  /// Parses current split configuration into 0-based page groups, or returns an error string.
  (List<List<int>>?, String?) _computeGroups() {
    final total = _info?.pageCount ?? 0;
    if (total <= 1) {
      return (null, 'A single-page PDF cannot be split.');
    }
    switch (_mode) {
      case SplitMode.individualPages:
        return (
          [
            for (var i = 0; i < total; i++) [i],
          ],
          null,
        );
      case SplitMode.afterBoundary:
        if (_splitAfter.isEmpty) {
          return (null, 'Select at least one split boundary between pages.');
        }
        final sorted = _splitAfter.toList()..sort();
        final groups = <List<int>>[];
        var start = 0;
        for (final cut in sorted) {
          if (cut < 0 || cut >= total - 1) continue;
          groups.add([for (var p = start; p <= cut; p++) p]);
          start = cut + 1;
        }
        if (start < total) {
          groups.add([for (var p = start; p < total; p++) p]);
        }
        return groups.length < 2
            ? (null, 'Select at least one split boundary.')
            : (groups, null);
      case SplitMode.customRanges:
        final raw = _rangesCtrl.text.trim();
        if (raw.isEmpty) return (null, 'Enter ranges such as 1-3, 4-6, 7.');
        final groups = <List<int>>[];
        final used = <int>{};
        for (final token in raw.split(',')) {
          final part = token.trim();
          if (part.isEmpty) return (null, 'Empty range segment found.');
          final dash = part.split('-');
          if (dash.length == 1) {
            final p = int.tryParse(dash[0].trim());
            if (p == null || p < 1 || p > total) {
              return (null, 'Page "$part" is out of bounds (1-$total).');
            }
            if (!used.add(p - 1)) return (null, 'Overlapping page $p.');
            groups.add([p - 1]);
          } else if (dash.length == 2) {
            final a = int.tryParse(dash[0].trim());
            final b = int.tryParse(dash[1].trim());
            if (a == null || b == null || a < 1 || b > total || a > b) {
              return (null, 'Invalid range "$part" (valid: 1-$total).');
            }
            final g = <int>[];
            for (var p = a; p <= b; p++) {
              if (!used.add(p - 1)) {
                return (null, 'Overlapping page $p in "$part".');
              }
              g.add(p - 1);
            }
            groups.add(g);
          } else {
            return (null, 'Invalid range syntax "$part".');
          }
        }
        if (groups.isEmpty) return (null, 'No valid page ranges entered.');
        if (used.length < total) {
          final omitted = [
            for (var i = 1; i <= total; i++)
              if (!used.contains(i - 1)) i,
          ];
          return (groups, 'Omitted pages: ${omitted.join(', ')}');
        }
        return (groups, null);
    }
  }

  Future<void> _executeSplit() async {
    final info = _info;
    if (info == null || _saving) return;
    if (info.isEncrypted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unlock this PDF before splitting.')),
      );
      return;
    }
    final (groups, warning) = _computeGroups();
    if (groups == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(warning ?? 'Invalid split.')));
      return;
    }
    if (!await confirmSignedPdfModification(context, info)) return;
    if (!mounted) return;

    setState(() => _saving = true);
    try {
      final splitBytesList = await splitPdfAsync(widget.sourceBytes, groups);
      final base = _baseNameCtrl.text.trim().isEmpty
          ? '${widget.sourceName} (part)'
          : _baseNameCtrl.text.trim();
      final saved = await savePdfBatchToStore(
        folder: widget.folder,
        parts: [
          for (var i = 0; i < splitBytesList.length; i++)
            (name: '$base ${i + 1}', pdfBytes: splitBytesList[i], text: ''),
        ],
      );
      if (mounted) {
        setState(() {
          _results = saved;
          _saving = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  Future<void> _shareAll() async {
    final docs = _results;
    if (docs == null || docs.isEmpty) return;
    final box = context.findRenderObject() as RenderBox?;
    await SharePlus.instance.share(
      ShareParams(
        files: [
          for (final d in docs) XFile(d.pdf.path, mimeType: 'application/pdf'),
        ],
        sharePositionOrigin: box == null
            ? null
            : box.localToGlobal(Offset.zero) & box.size,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final info = _info;

    if (_results != null) {
      final docs = _results!;
      return Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          title: Text(t('splitPdfTitle')),
        ),
        body: ListView(
          padding: const EdgeInsets.all(AppSpace.s16),
          children: [
            Text(
              '${docs.length} files created',
              style: AppType.section(context),
            ),
            const SizedBox(height: AppSpace.s12),
            for (final d in docs)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpace.s8),
                child: NGlass(
                  radius: 20,
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  child: ListTile(
                  leading: const NIconTile(sf: 'pdfpage', hue: NHue.violet, size: 38),
                  title: Text(d.name, style: AppType.toolTitle(context)),
                  subtitle: Text(
                    '${d.pages} pages',
                    style: AppType.metadata(context),
                  ),
                  trailing: TextButton(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => ViewerPage(doc: d)),
                    ),
                    child: Text(t('openPdf')),
                  ),
                ),
                ),
              ),
          ],
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.s16),
            child: FilledButton.icon(
              onPressed: _shareAll,
              icon: const SfIcon('share', size: 20),
              label: const Text('Share all'),
            ),
          ),
        ),
      );
    }

    final (groups, note) = info == null ? (null, null) : _computeGroups();

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(t('splitPdfTitle')),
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
          : info!.pageCount <= 1
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'This document has only 1 page and cannot be split.',
                  textAlign: TextAlign.center,
                  style: AppType.body(context),
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(AppSpace.s16),
              children: [
                Text(
                  'Pages (${info.pageCount})',
                  style: AppType.section(context),
                ),
                const SizedBox(height: AppSpace.s8),
                SizedBox(
                  height: 150,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _thumbs.length,
                    separatorBuilder: (_, i) {
                      if (_mode != SplitMode.afterBoundary) {
                        return const SizedBox(width: 10);
                      }
                      final isCut = _splitAfter.contains(i);
                      return InkWell(
                        onTap: () => setState(() {
                          isCut ? _splitAfter.remove(i) : _splitAfter.add(i);
                        }),
                        child: Container(
                          width: 28,
                          alignment: Alignment.center,
                          child: SfIcon(
                            'split',
                            size: 18,
                            color: isCut
                                ? tk.primary
                                : tk.textSupporting.withValues(alpha: 0.45),
                          ),
                        ),
                      );
                    },
                    itemBuilder: (_, i) => Column(
                      children: [
                        Expanded(
                          child: Container(
                            width: 92,
                            decoration: BoxDecoration(
                              color: tk.panel,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: tk.glassBorder),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Image.memory(
                              _thumbs[i],
                              fit: BoxFit.contain,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text('${i + 1}', style: AppType.metadata(context)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppSpace.s16),
                TextField(
                  controller: _baseNameCtrl,
                  decoration: InputDecoration(labelText: t('name')),
                ),
                const SizedBox(height: AppSpace.s12),
                SegmentedButton<SplitMode>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                      value: SplitMode.afterBoundary,
                      label: Text('Boundaries'),
                    ),
                    ButtonSegment(
                      value: SplitMode.individualPages,
                      label: Text('Per page'),
                    ),
                    ButtonSegment(
                      value: SplitMode.customRanges,
                      label: Text('Ranges'),
                    ),
                  ],
                  selected: {_mode},
                  onSelectionChanged: (s) => setState(() => _mode = s.first),
                ),
                if (_mode == SplitMode.customRanges) ...[
                  const SizedBox(height: AppSpace.s12),
                  TextField(
                    controller: _rangesCtrl,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'Custom ranges (e.g. 1-3, 4-6, 7)',
                    ),
                  ),
                ],
                const SizedBox(height: AppSpace.s12),
                if (note != null)
                  Text(
                    note,
                    style: TextStyle(
                      color: groups == null ? tk.destructive : tk.protect,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                if (groups != null) ...[
                  const SizedBox(height: AppSpace.s4),
                  Text(
                    'Outputs (${groups.length}): ${groups.map((g) => g.length == 1 ? '${g.first + 1}' : '${g.first + 1}-${g.last + 1}').join(' · ')}',
                    style: AppType.metadata(context),
                  ),
                ],
              ],
            ),
      bottomNavigationBar: info != null && info.pageCount > 1
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(AppSpace.s16),
                child: FilledButton(
                  onPressed: _saving || groups == null ? null : _executeSplit,
                  child: _saving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(t('splitPdfTitle')),
                ),
              ),
            )
          : null,
    );
  }
}
