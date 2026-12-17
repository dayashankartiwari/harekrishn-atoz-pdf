import 'dart:io';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../camera_page.dart';
import '../crop_flow.dart';
import '../design/empty_state.dart';
import '../design/glass_surface.dart';
import '../design/progress_sheet.dart';
import '../design/tokens.dart';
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
    final cropped = await cropFlow(context, norm);
    if (!mounted || cropped.isEmpty) return;
    _pages = cropped;
    await _runOcr();
  }

  Future<void> _pickFromPhotos() async {
    final files = await ImagePicker().pickMultiImage();
    if (files.isEmpty || !mounted) return;
    final norm = [for (final f in files) await normalizeImage(await XFile(f.path).readAsBytes())];
    if (!mounted) return;
    final cropped = await cropFlow(context, norm);
    if (!mounted || cropped.isEmpty) return;
    _pages = cropped;
    await _runOcr();
  }

  Future<void> _pickFromFiles() async {
    try {
      final pages = await pickFilesAsPages(
        context,
        cropImages: (pics) => cropFlow(context, pics),
      );
      if (pages.isEmpty || !mounted) return;
      _pages = pages;
      await _runOcr();
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _pickFromLibrary() async {
    final docs = Store.all().where((d) => !d.locked).toList();
    if (docs.isEmpty) {
      _msg(t('noDocs'));
      return;
    }
    final chosen = await showModalBottomSheet<ScanDoc>(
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
              ListTile(
                title: Text(d.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text('${d.pages} ${t('pagesWord')}'),
                onTap: () => Navigator.pop(ctx, d),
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
            icon: const Icon(Icons.language_rounded),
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
                          GlassSurface(
                            padding: const EdgeInsets.all(AppSpace.s12),
                            child: Column(
                              children: [
                                ListTile(
                                  leading: Icon(Icons.photo_camera_outlined, color: tk.capture),
                                  title: Text(t('camera')),
                                  onTap: _pickFromCamera,
                                ),
                                ListTile(
                                  leading: Icon(Icons.photo_library_outlined, color: tk.capture),
                                  title: Text(t('photos')),
                                  onTap: _pickFromPhotos,
                                ),
                                ListTile(
                                  leading: Icon(Icons.folder_open_outlined, color: tk.primary),
                                  title: Text(t('openFileTitle')),
                                  onTap: _pickFromFiles,
                                ),
                                ListTile(
                                  leading: Icon(Icons.library_books_outlined, color: tk.ocr),
                                  title: Text(t('chooseDoc')),
                                  onTap: _pickFromLibrary,
                                ),
                              ],
                            ),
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
                              Icon(Icons.error_outline_rounded, color: tk.destructive),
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
                              icon: const Icon(Icons.copy_rounded, size: 18),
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
                              icon: const Icon(Icons.ios_share_rounded, size: 18),
                              label: Text(t('toTxt')),
                              onPressed: _textCtrl.text.trim().isEmpty ? null : _shareTxt,
                            ),
                            FilledButton.icon(
                              icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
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
