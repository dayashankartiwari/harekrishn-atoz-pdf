import 'dart:io';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../camera_page.dart';
import '../design/empty_state.dart';
import '../design/glass_surface.dart';
import '../design/progress_sheet.dart';
import '../design/n_widgets.dart';
import '../design/tokens.dart';
import '../design/sf_icons.dart';
import '../imaging.dart';
import '../l10n.dart';
import '../ocr.dart';
import '../pdf_builder.dart';
import '../pickers.dart';
import '../store.dart';
import '../translate_page.dart';

class OcrScreen extends StatefulWidget {
  const OcrScreen({super.key, this.doc, this.initialPages});

  final ScanDoc? doc;
  final List<Uint8List>? initialPages;

  @override
  State<OcrScreen> createState() => _OcrScreenState();
}

class _OcrScreenState extends State<OcrScreen> {
  OcrScript _script = OcrScript.latin;
  List<Uint8List> _pages = [];
  List<OcrPage> _ocrPages = [];
  final _textCtrl = TextEditingController();
  bool _running = false;
  bool _cancelled = false;
  int _currentPage = 0;
  int _totalPages = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    loadOcrScript().then((s) {
      if (!mounted) return;
      setState(() => _script = s);
      if (widget.doc != null) {
        final pages = [
          for (var i = 0; i < widget.doc!.pages; i++) widget.doc!.page(i).readAsBytesSync(),
        ];
        _pages = pages;
        _runOcr();
      } else if (widget.initialPages != null && widget.initialPages!.isNotEmpty) {
        _pages = widget.initialPages!;
        _runOcr();
      }
    });
  }

  @override
  void dispose() {
    _textCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickFromCamera() async {
    final paths = await Navigator.push<List<String>>(
      context,
      MaterialPageRoute(builder: (_) => const CameraPage()),
    );
    if (paths == null || paths.isEmpty || !mounted) return;
    final norm = [for (final p in paths) await normalizeImage(await XFile(p).readAsBytes())];
    if (!mounted) return;
    _pages = norm;
    await _runOcr();
  }

  Future<void> _pickFromPhotos() async {
    final files = await ImagePicker().pickMultiImage();
    if (files.isEmpty || !mounted) return;
    final norm = [for (final f in files) await normalizeImage(await XFile(f.path).readAsBytes())];
    if (!mounted) return;
    _pages = norm;
    await _runOcr();
  }

  Future<void> _pickFromFiles() async {
    try {
      final pages = await pickFilesAsPages(context);
      if (pages.isEmpty || !mounted) return;
      _pages = pages;
      await _runOcr();
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _pickFromLibrary() async {
    final docs = Store.all().where((d) => !d.locked && !d.isFile).toList();
    if (docs.isEmpty) {
      _msg(t('noDocs'));
      return;
    }
    final chosen = await showGlassSheet<ScanDoc>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.all(AppSpace.s16),
              child: Text(t('chooseDoc'), style: AppType.section(ctx)),
            ),
            for (final d in docs)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.s16, vertical: 4),
                child: NGlass(
                  radius: 20,
                  onTap: () => Navigator.pop(ctx, d),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Row(children: [
                    const NIconTile(sf: 'pdfpage', hue: NHue.violet, size: 38),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(d.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppType.toolTitle(ctx)),
                        Text('${d.pages} ${t('pagesWord')}', style: AppType.metadata(ctx)),
                      ]),
                    ),
                  ]),
                ),
              ),
          ],
        ),
      ),
    );
    if (chosen == null || !mounted) return;
    _pages = [for (var i = 0; i < chosen.pages; i++) chosen.page(i).readAsBytesSync()];
    await _runOcr();
  }

  Future<void> _runOcr() async {
    if (_pages.isEmpty) return;
    setState(() {
      _running = true;
      _cancelled = false;
      _error = null;
      _currentPage = 0;
      _totalPages = _pages.length;
      _ocrPages = [];
    });

    final out = <OcrPage>[];
    try {
      for (var i = 0; i < _pages.length; i++) {
        if (_cancelled || !mounted) break;
        setState(() => _currentPage = i + 1);
        final res = await recognizePages([_pages[i]], _script);
        out.addAll(res);
      }
      if (!mounted) return;
      if (_cancelled) {
        setState(() => _running = false);
        return;
      }
      setState(() {
        _ocrPages = out;
        _textCtrl.text = out.map((p) => p.text).join('\n\n').trim();
        _running = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _running = false;
          _error = '$e';
        });
      }
    }
  }

  Future<void> _saveSearchablePdf() async {
    if (_pages.isEmpty) return;
    final editedText = _textCtrl.text;
    final saved = await Store.save(
      existing: widget.doc,
      name: widget.doc?.name ?? 'OCR ${DateTime.now().toString().substring(0, 16)}',
      folder: widget.doc?.folder ?? '',
      pages: [for (final p in _pages) PageSave(p)],
      ocr: _ocrPages.isNotEmpty ? _ocrPages : null,
      text: editedText,
    );
    if (!mounted) return;
    HapticFeedback.lightImpact();
    _msg('${t('pdfSaved')} · ${saved.name}');
  }

  Future<void> _shareTxt() async {
    final text = _textCtrl.text.trim();
    if (text.isEmpty) return;
    final tmp = await getTemporaryDirectory();
    final f = File('${tmp.path}/extracted_text.txt');
    await f.writeAsString(text);
    await SharePlus.instance.share(ShareParams(files: [XFile(f.path)]));
  }

  void _msg(String s) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final w = MediaQuery.sizeOf(context).width;
    final margin = pageHorizontalMargin(w);
    final wide = w >= 760;

    return Scaffold(
      appBar: AppBar(
        title: Text(t('extractTextTitle')),
        actions: [
          PopupMenuButton<OcrScript>(
            tooltip: t('ocrScriptTitle'),
            icon: const SfIcon('globe'),
            initialValue: _script,
            onSelected: (s) async {
              await saveOcrScript(s);
              if (!mounted) return;
              setState(() => _script = s);
              if (_pages.isNotEmpty) await _runOcr();
            },
            itemBuilder: (_) => [
              for (final s in OcrScript.values)
                PopupMenuItem(value: s, child: Text(s.label)),
            ],
          ),
        ],
      ),
      body: _running
          ? Center(
              child: ProgressSheet(
                title: t('extractTextTitle'),
                status: t('ocrProgress')
                    .replaceAll('{current}', '$_currentPage')
                    .replaceAll('{total}', '$_totalPages'),
                progress: _totalPages > 0 ? _currentPage / _totalPages : null,
                cancelLabel: t('cancel'),
                onCancel: () => setState(() => _cancelled = true),
              ),
            )
          : _pages.isEmpty
              ? Center(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.all(margin),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 460),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          EmptyState(
                            icon: Icons.description_outlined,
                            title: t('extractTextTitle'),
                            subtitle: '${t('extractTextSub')}\n${_script.label}',
                          ),
                          const SizedBox(height: AppSpace.s16),
                          Column(
                              children: [
                                NGlass(
                                  radius: 20,
                                  onTap: _pickFromCamera,
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                  child: Row(children: [
                                    NIconTile(sf: 'camera', hue: NHue.blue, size: 38),
                                    const SizedBox(width: 14),
                                    Expanded(child: Text(t('camera'), style: AppType.toolTitle(context))),
                                  ]),
                                ),
                                const SizedBox(height: AppSpace.s8),
                                NGlass(
                                  radius: 20,
                                  onTap: _pickFromPhotos,
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                  child: Row(children: [
                                    NIconTile(sf: 'gallery', hue: NHue.pink, size: 38),
                                    const SizedBox(width: 14),
                                    Expanded(child: Text(t('photos'), style: AppType.toolTitle(context))),
                                  ]),
                                ),
                                const SizedBox(height: AppSpace.s8),
                                NGlass(
                                  radius: 20,
                                  onTap: _pickFromFiles,
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                  child: Row(children: [
                                    NIconTile(sf: 'files', hue: NHue.green, size: 38),
                                    const SizedBox(width: 14),
                                    Expanded(child: Text(t('openFileTitle'), style: AppType.toolTitle(context))),
                                  ]),
                                ),
                                const SizedBox(height: AppSpace.s8),
                                NGlass(
                                  radius: 20,
                                  onTap: _pickFromLibrary,
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                  child: Row(children: [
                                    NIconTile(sf: 'doc', hue: NHue.violet, size: 38),
                                    const SizedBox(width: 14),
                                    Expanded(child: Text(t('chooseDoc'), style: AppType.toolTitle(context))),
                                  ]),
                                ),
                              ],
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              : Column(
                  children: [
                    if (_error != null)
                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: margin, vertical: AppSpace.s8),
                        child: GlassSurface(
                          borderColor: tk.destructive,
                          padding: const EdgeInsets.all(AppSpace.s12),
                          child: Row(
                            children: [
                              SfIcon('info', color: tk.destructive),
                              const SizedBox(width: AppSpace.s8),
                              Expanded(child: Text(_error!, style: AppType.metadata(context))),
                              TextButton(onPressed: _runOcr, child: Text(t('retry'))),
                            ],
                          ),
                        ),
                      ),
                    Expanded(
                      child: wide
                          ? Row(
                              children: [
                                Expanded(child: _OriginalPagesView(pages: _pages)),
                                VerticalDivider(width: 1, color: tk.divider),
                                Expanded(child: _TextResultView(controller: _textCtrl)),
                              ],
                            )
                          : DefaultTabController(
                              length: 2,
                              initialIndex: 1,
                              child: Column(
                                children: [
                                  TabBar(
                                    tabs: [
                                      Tab(text: t('originalTab')),
                                      Tab(text: t('textTool')),
                                    ],
                                  ),
                                  Expanded(
                                    child: TabBarView(
                                      children: [
                                        _OriginalPagesView(pages: _pages),
                                        _TextResultView(controller: _textCtrl),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                    ),
                    SafeArea(
                      top: false,
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(margin, AppSpace.s8, margin, AppSpace.s12),
                        child: Wrap(
                          spacing: AppSpace.s8,
                          runSpacing: AppSpace.s8,
                          alignment: WrapAlignment.center,
                          children: [
                            OutlinedButton.icon(
                              icon: const SfIcon('doc', size: 18),
                              label: Text(t('copy')),
                              onPressed: () {
                                Clipboard.setData(ClipboardData(text: _textCtrl.text));
                                _msg(t('copied'));
                              },
                            ),
                            OutlinedButton.icon(
                              icon: const Icon(Icons.translate_rounded, size: 18),
                              label: Text(t('translate')),
                              onPressed: _textCtrl.text.trim().isEmpty
                                  ? null
                                  : () => Navigator.push(
                                        context,
                                        MaterialPageRoute(builder: (_) => TranslatePage(text: _textCtrl.text)),
                                      ),
                            ),
                            OutlinedButton.icon(
                              icon: const SfIcon('share', size: 18),
                              label: Text(t('toTxt')),
                              onPressed: _textCtrl.text.trim().isEmpty ? null : _shareTxt,
                            ),
                            FilledButton.icon(
                              icon: const SfIcon('d2pdf', size: 18),
                              label: Text(t('save')),
                              onPressed: _saveSearchablePdf,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
    );
  }
}

class _OriginalPagesView extends StatelessWidget {
  const _OriginalPagesView({required this.pages});

  final List<Uint8List> pages;

  @override
  Widget build(BuildContext context) => PageView.builder(
        itemCount: pages.length,
        itemBuilder: (_, i) => InteractiveViewer(
          maxScale: 5,
          child: Center(child: Image.memory(pages[i], fit: BoxFit.contain)),
        ),
      );
}

class _TextResultView extends StatelessWidget {
  const _TextResultView({required this.controller});

  final TextEditingController controller;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(AppSpace.s16),
        child: TextField(
          controller: controller,
          maxLines: null,
          expands: true,
          textAlignVertical: TextAlignVertical.top,
          style: AppType.body(context),
          decoration: InputDecoration(
            hintText: t('noText'),
            alignLabelWithHint: true,
          ),
        ),
      );
}
