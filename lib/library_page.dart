import 'dart:typed_data';

import 'package:cunning_document_scanner/cunning_document_scanner.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'camera_page.dart';
import 'crop_flow.dart';
import 'edit_page.dart';
import 'imaging.dart';
import 'l10n.dart';
import 'onboarding.dart';
import 'lock.dart';
import 'main.dart' show lastStartStoppedAt;
import 'pdf_builder.dart';
import 'pickers.dart';
import 'qr_page.dart';
import 'rebuild_page.dart';
import 'export_dialog.dart';
import 'ink_page.dart';
import 'math_page.dart';
import 'store.dart';
import 'ui.dart';
import 'viewer_page.dart';

const appTitle = 'Harekrishn AtoZ PDF';

class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key});

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  String _folder = '';
  String _query = '';
  final Set<String> _picked = {}; // doc ids selected for merge
  List<ScanDoc> _docs = [];
  int _tab = 0; // 0 Home, 1 My Files, 2 Actions, 3 Settings
  int _actionTab = 0; // inside Actions: Scan, Edit, Convert

  @override
  void initState() {
    super.initState();
    _refresh();
    final stopped = lastStartStoppedAt;
    if (stopped != null) {
      lastStartStoppedAt = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _msg('Last time the app stopped while: $stopped');
      });
    }
  }

  void _refresh() => setState(() {
        final q = _query.toLowerCase();
        _docs = q.isEmpty
            ? Store.list(_folder)
            : Store.all()
                .where((d) =>
                    d.name.toLowerCase().contains(q) || (!d.locked && d.text.toLowerCase().contains(q)))
                .toList();
      });

  void _msg(String t) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  Future<void> _openEditor({ScanDoc? doc, List<Uint8List> pages = const [], String tool = '', bool clean = false}) async {
    await Navigator.push(context,
        MaterialPageRoute(builder: (_) => EditPage(doc: doc, initial: pages, folder: _folder, startTool: tool, cleanLook: clean)));
    _refresh();
  }

  Future<List<Uint8List>> _normalizeAll(List<String> paths) async => [
        for (final p in paths) await normalizeImage(await XFile(p).readAsBytes())
      ];

  Future<void> _scan() async {
    try {
      final r = await CunningDocumentScanner.scanDocuments(
          scannerSource: ScannerSource.cameraAndGallery);
      if (r == null || r.images.isEmpty) return;
      await _openEditor(pages: await _normalizeAll(r.images), clean: freshLook.value);
    } catch (e) {
      _msg('Scan failed: $e');
    }
  }

  Future<Uint8List?> _scanOne() async {
    final r = await CunningDocumentScanner.scanDocuments(
        noOfPages: 1, scannerSource: ScannerSource.cameraAndGallery);
    if (r == null || r.images.isEmpty) return null;
    return normalizeImage(await XFile(r.images.first).readAsBytes());
  }

  Future<void> _scanIdCard() async {
    try {
      _msg('Scan the front of the card');
      final front = await _scanOne();
      if (front == null) return;
      if (!mounted) return;
      final both = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          title: Text(t('backSide')),
          content: Text(t('scanBackQ')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: Text(t('frontOnly'))),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(t('scanBack'))),
          ],
        ),
      );
      final back = both == true ? await _scanOne() : null;
      await _openEditor(pages: [await composeIdCard(front, back)]);
    } catch (e) {
      _msg('ID card scan failed: $e');
    }
  }

  /// Camera that takes as many photos as wanted, full quality, then crops each one.
  Future<void> _takePhoto() async {
    final paths = await Navigator.push<List<String>>(
        context, MaterialPageRoute(builder: (_) => const CameraPage()));
    if (paths == null || paths.isEmpty || !mounted) return;
    try {
      final cropped = await cropFlow(context, await _normalizeAll(paths));
      await _openEditor(pages: cropped, clean: freshLook.value);
    } catch (e) {
      _msg('Could not use the photos: $e');
    }
  }

  Future<void> _fromGallery() async {
    final f = await ImagePicker().pickMultiImage();
    if (f.isEmpty || !mounted) return;
    try {
      final cropped = await cropFlow(context, await _normalizeAll(f.map((x) => x.path).toList()));
      await _openEditor(pages: cropped, clean: freshLook.value);
    } catch (e) {
      _msg('Could not use the photos: $e');
    }
  }

  Future<void> _fromFiles() async {
    try {
      final pages = await pickFilesAsPages(context, cropImages: (pics) => cropFlow(context, pics));
      if (pages.isEmpty) return;
      await _openEditor(pages: pages, clean: freshLook.value);
    } catch (e) {
      _msg('Import failed: $e');
    }
  }

  Future<String?> _ask(String title, {String initial = ''}) async {
    final c = TextEditingController(text: initial);
    final v = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(title),
        content: TextField(controller: c, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(t('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(context, c.text.trim()), child: Text(t('ok'))),
        ],
      ),
    );
    c.dispose();
    return (v == null || v.isEmpty) ? null : v;
  }

  Future<void> _newFolder() async {
    final n = await _ask(t('newFolder'));
    if (n == null) return;
    if (n.contains('/') || Store.folders().contains(n)) {
      _msg('Invalid or existing folder name');
      return;
    }
    await Store.createFolder(n);
    _refresh();
  }

  Future<void> _merge() async {
    final chosen = _docs.where((d) => _picked.contains(d.id)).toList();
    for (final d in chosen.where((d) => d.locked)) {
      if (!await _allowed(d, 'Merge ${d.name}')) return;
    }
    final pages = <PageSave>[];
    final ocr = <OcrPage>[];
    var allOcr = true;
    final text = StringBuffer();
    for (final d in chosen) {
      pages.addAll(Store.loadPages(d));
      final o = Store.loadOcr(d);
      o == null ? allOcr = false : ocr.addAll(o);
      text.writeln(d.text);
    }
    await Store.save(
        name: 'Merged ${chosen.length} documents',
        folder: _folder,
        pages: pages,
        ocr: allOcr ? ocr : null,
        text: text.toString());
    _picked.clear();
    _refresh();
  }

  /// True when the document is not locked, or the user has just proved who they are.
  Future<bool> _allowed(ScanDoc d, String reason) async {
    if (!d.locked) return true;
    final problem = await deviceAuth(reason);
    if (problem != null) _msg(problem);
    return problem == null;
  }

  Future<void> _menu(String action, ScanDoc d) async {
    if (action != 'lock' && !await _allowed(d, 'Open ${d.name}')) return;
    if (!mounted) return;
    switch (action) {
      case 'lock':
        final problem = await deviceAuth(d.locked ? 'Remove the lock' : 'Lock ${d.name}');
        if (problem != null) {
          _msg(problem);
        } else {
          await Store.setLocked(d, !d.locked);
        }
      case 'edit':
        await _openEditor(doc: d);
      case 'word':
        await Navigator.push(context, MaterialPageRoute(builder: (_) => RebuildPage(doc: d)));
      case 'share':
        try {
          await exportDialog(context, d);
        } catch (e) {
          _msg('Could not share: $e');
        }
      case 'rename':
        final n = await _ask(t('rename'), initial: d.name);
        if (n != null) await Store.rename(d, n);
      case 'move':
        final target = await showDialog<String>(
          context: context,
          builder: (_) => SimpleDialog(title: Text(t('moveTo')), children: [
            SimpleDialogOption(onPressed: () => Navigator.pop(context, ''), child: Text(t('mainList'))),
            for (final f in Store.folders())
              SimpleDialogOption(onPressed: () => Navigator.pop(context, f), child: Text(f)),
          ]),
        );
        if (target != null && target != d.folder) await Store.move(d, target);
      case 'delete':
        final ok = await showDialog<bool>(
          context: context,
          builder: (_) => AlertDialog(
            title: Text('${t('delete')} "${d.name}"?'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context, false), child: Text(t('cancel'))),
              FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(t('delete'))),
            ],
          ),
        );
        if (ok == true) await Store.delete(d);
    }
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final selecting = _picked.isNotEmpty;
    return Scaffold(
      appBar: AppBar(
        title: Text(selecting ? '${_picked.length} ✓' : [t('home'), t('myFiles'), t('actions'), t('settings')][_tab]),
        leading: selecting
            ? IconButton(icon: const Icon(Icons.close), onPressed: () => setState(_picked.clear))
            : null,
        actions: [
          if (selecting)
            IconButton(
              tooltip: t('merge'),
              icon: const Icon(Icons.merge_type),
              onPressed: _picked.length > 1 ? _merge : null,
            )
          else ...[
            IconButton(tooltip: t('newFolder'), icon: const Icon(Icons.create_new_folder), onPressed: _newFolder),
            const AppLockSwitch(),
          ],
        ],
      ),
      body: _tab == 0 ? _home() : _tab == 2 ? _actions() : _tab == 3 ? _settings() : Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: TextField(
            decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search), hintText: t('search')),
            onChanged: (v) {
              _query = v;
              _refresh();
            },
          ),
        ),
        SizedBox(
          height: 48,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            children: [
              for (final f in ['', ...Store.folders()])
                Padding(
                  padding: const EdgeInsets.all(4),
                  child: ChoiceChip(
                    avatar: f == Store.safeFolder ? const Icon(Icons.lock, size: 16) : null,
                    label: Text(f.isEmpty ? t('allScans') : (f == Store.safeFolder ? t('safe') : f)),
                    selected: _folder == f,
                    onSelected: (_) async {
                      if (f == Store.safeFolder) {
                        final problem = await deviceAuth(t('safeOpen'));
                        if (problem != null) {
                          _msg(problem);
                          return;
                        }
                      }
                      _folder = f;
                      _refresh();
                    },
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: _docs.isEmpty
              ? Center(child: Text(t('nothingYet')))
              : ListView.builder(
                  itemCount: _docs.length,
                  itemBuilder: (_, i) {
                    final d = _docs[i];
                    final on = _picked.contains(d.id);
                    return GlassCard(
                      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      child: ListTile(
                      selected: on,
                      leading: d.locked
                          ? const SizedBox(width: 48, height: 56, child: Icon(Icons.lock))
                          : Image.file(d.thumb, width: 48, height: 56, fit: BoxFit.cover, cacheWidth: 120),
                      title: Text(d.name),
                      subtitle: Text('${d.pages} ${t('pagesWord')}  ${d.created.toString().substring(0, 16)}'),
                      onLongPress: () => setState(() => on ? _picked.remove(d.id) : _picked.add(d.id)),
                      onTap: () async {
                        if (selecting) {
                          setState(() => on ? _picked.remove(d.id) : _picked.add(d.id));
                        } else {
                          if (!await _allowed(d, 'Open ${d.name}')) return;
                          if (!context.mounted) return;
                          await Navigator.push(context,
                              MaterialPageRoute(builder: (_) => ViewerPage(doc: d)));
                          _refresh();
                        }
                      },
                      trailing: selecting
                          ? null
                          : PopupMenuButton<String>(
                              onSelected: (a) => _menu(a, d),
                              itemBuilder: (_) => [
                                PopupMenuItem(value: 'edit', child: Text(t('editPages'))),
                                PopupMenuItem(value: 'word', child: Text(t('wordEditor'))),
                                PopupMenuItem(value: 'share', child: Text(t('shareBtn'))),
                                PopupMenuItem(value: 'lock', child: Text(d.locked ? t('removeLock') : t('lockInApp'))),
                                PopupMenuItem(value: 'rename', child: Text(t('rename'))),
                                PopupMenuItem(value: 'move', child: Text(t('moveToFolder'))),
                                PopupMenuItem(value: 'delete', child: Text(t('delete'))),
                              ],
                            ),
                      ),
                    );
                  },
                ),
        ),
      ]),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      floatingActionButton: FloatingActionButton(
        shape: const CircleBorder(),
        onPressed: _addSheet,
        child: const Icon(Icons.add, size: 30),
      ),
      bottomNavigationBar: BottomAppBar(
        shape: const CircularNotchedRectangle(),
        notchMargin: 6,
        padding: EdgeInsets.zero,
        child: Row(children: [
          for (final (i, icon, label) in [
            (0, Icons.home_rounded, t('home')),
            (1, Icons.folder_rounded, t('myFiles')),
            (-1, null, ''),
            (2, Icons.grid_view_rounded, t('actions')),
            (3, Icons.person_rounded, t('settings')),
          ])
            Expanded(
              child: i < 0
                  ? const SizedBox(height: 56)
                  : InkWell(
                      onTap: () => setState(() {
                        if (i != 1) _folder = ''; // leaving Files closes the Safe
                        _tab = i;
                        _refresh();
                      }),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Icon(icon, color: _tab == i ? Theme.of(context).colorScheme.primary : Colors.grey),
                          Text(label,
                              style: TextStyle(
                                  fontSize: 11,
                                  color: _tab == i ? Theme.of(context).colorScheme.primary : Colors.grey)),
                        ]),
                      ),
                    ),
            ),
        ]),
      ),
    );
  }

  Future<void> _openDoc(ScanDoc d) async {
    if (!await _allowed(d, 'Open ${d.name}')) return;
    if (!mounted) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => ViewerPage(doc: d)));
    _refresh();
  }

  void _open(Widget w) => Navigator.push(context, MaterialPageRoute(builder: (_) => w));

  /// Everything that can start a new document.
  List<(IconData, String, String, VoidCallback)> get _starters => [
        (Icons.document_scanner, t('scanner'), '', _scan),
        (Icons.photo_camera, t('camera'), '', _takePhoto),
        (Icons.badge, t('idCard'), '', _scanIdCard),
        (Icons.photo_library, t('photos'), '', _fromGallery),
        (Icons.folder_open, t('files'), '', _fromFiles),
        (Icons.qr_code_scanner, t('qr'), '', () => _open(const QrPage())),
        (Icons.gesture, t('handwriting'), '', () => _open(const InkPage())),
        (Icons.calculate, t('math'), '', () => _open(const MathPage())),
      ];

  void _addSheet() => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (ctx) => SafeArea(
          child: Wrap(children: [
            for (final (icon, title, sub, go) in _starters)
              ListTile(
                leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
                title: Text(title),
                subtitle: Text(sub),
                onTap: () {
                  Navigator.pop(ctx);
                  go();
                },
              ),
          ]),
        ),
      );

  Widget _tile(IconData icon, String title, String sub, Color color, VoidCallback go) => GlassCard(
        onTap: go,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: color.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(14)),
              child: Icon(icon, color: color),
            ),
            const Spacer(),
            Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
            if (sub.isNotEmpty)
              Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: Colors.grey)),
          ]),
        ),
      );

  Widget _section(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
        child: Text(t, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, letterSpacing: 0.3)),
      );

  /// Home: search, the latest documents, then a tile for every way to start.
  Widget _home() {
    final recent = Store.list('').take(10).toList();
    return ListView(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: TextField(
          readOnly: true,
          onTap: () => setState(() => _tab = 1),
          decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: t('search')),
        ),
      ),
      if (recent.isNotEmpty) ...[
        _section(t('recent')),
        SizedBox(
          height: 150,
          child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
            for (final d in recent)
              GestureDetector(
                onTap: () => _openDoc(d),
                child: Container(
                  width: 100,
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  child: Column(children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: d.locked
                            ? Container(color: Colors.black26, child: const Center(child: Icon(Icons.lock, size: 32)))
                            : Image.file(d.thumb, fit: BoxFit.cover, width: 100, cacheWidth: 200),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(d.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
                  ]),
                ),
              ),
          ]),
        ),
      ],
      _section(t('start')),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 1.45,
          children: [
            for (final (i, (icon, name, sub, go)) in _starters.indexed) _tile(icon, name, sub, accent(i), go)
          ],
        ),
      ),
      const SizedBox(height: 90),
    ]);
  }

  /// Actions: Scan, Edit and Convert, the same way for every document.
  Widget _actions() {
    Future<void> withDoc(Future<void> Function(ScanDoc) go) async {
      if (_docs.isEmpty) {
        _msg(t('noDocs'));
        return;
      }
      final d = await showDialog<ScanDoc>(
        context: context,
        builder: (ctx) => SimpleDialog(title: Text(t('chooseDoc')), children: [
          for (final d in _docs)
            SimpleDialogOption(onPressed: () => Navigator.pop(ctx, d), child: Text(d.name, maxLines: 1)),
        ]),
      );
      if (d != null) await go(d);
    }

    final scan = [for (final (icon, name, _, go) in _starters) (icon, name, go)];
    final edit = <(IconData, String, VoidCallback)>[
      for (final (icon, name, tool) in [
        (Icons.edit_document, t('editPages'), ''),
        (Icons.draw, t('sign'), 'sign'),
        (Icons.text_fields, t('addText'), 'text'),
        (Icons.edit_note, t('editText'), 'edittext'),
        (Icons.hide_source, t('mask'), 'mask'),
        (Icons.branding_watermark, t('watermark'), 'watermark'),
        (Icons.rotate_right, t('rotatePages'), 'rotate'),
        (Icons.crop, t('crop'), 'crop'),
        (Icons.filter, t('filters'), ''),
      ])
        (icon, name, () => withDoc((d) => _openEditor(doc: d, tool: tool))),
      (Icons.article, t('wordEditor'), () => withDoc((d) => Navigator.push(context, MaterialPageRoute(builder: (_) => RebuildPage(doc: d))))),
      (Icons.merge_type, t('merge'), () {
        setState(() => _tab = 1);
        _msg(t('mergeHint'));
      }),
      (Icons.call_split, t('split'), () => withDoc((d) async {
            await Navigator.push(context, MaterialPageRoute(builder: (_) => ViewerPage(doc: d)));
            _refresh();
          })),
    ];
    final convert = [
      for (final (icon, name, fmt) in [
        (Icons.picture_as_pdf, t('toPdf'), ExportFormat.pdf),
        (Icons.compress, t('pdfSize'), ExportFormat.pdfSmall),
        (Icons.image, t('toJpg'), ExportFormat.jpg),
        (Icons.image_outlined, t('toPng'), ExportFormat.png),
        (Icons.text_snippet, t('toTxt'), ExportFormat.txt),
        (Icons.lock, t('pdfPassword'), ExportFormat.pdf),
      ])
        (icon, name, () => withDoc((d) => exportDialog(context, d, format: fmt))),
    ];
    final list = [scan, edit, convert][_actionTab];
    return Column(children: [
      Padding(
        padding: const EdgeInsets.all(12),
        child: SegmentedButton<int>(
          showSelectedIcon: false,
          segments: [
            ButtonSegment(value: 0, label: Text(t('scan'))),
            ButtonSegment(value: 1, label: Text(t('edit'))),
            ButtonSegment(value: 2, label: Text(t('convert'))),
          ],
          selected: {_actionTab},
          onSelectionChanged: (v) => setState(() => _actionTab = v.first),
        ),
      ),
      Expanded(
        child: ListView(padding: const EdgeInsets.fromLTRB(12, 0, 12, 90), children: [
          for (final (i, (icon, name, go)) in list.indexed)
            GlassCard(
              margin: const EdgeInsets.only(bottom: 8),
              onTap: go,
              child: ListTile(
                leading: Icon(icon, color: accent(i)),
                title: Text(name),
                trailing: const Icon(Icons.chevron_right, color: Colors.grey),
              ),
            ),
        ]),
      ),
    ]);
  }

  Widget _settings() => ListView(padding: const EdgeInsets.all(12), children: [
        GlassCard(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
                leading: Icon(Icons.lock, color: accent(0)),
                title: Text(t('appLock')),
                trailing: const AppLockSwitch())),
        GlassCard(
            margin: const EdgeInsets.only(bottom: 8),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Icon(Icons.palette, color: accent(1)),
                  const SizedBox(width: 12),
                  Text(t('theme')),
                ]),
                const SizedBox(height: 10),
                ValueListenableBuilder<ThemeMode>(
                  valueListenable: appTheme,
                  builder: (_, mode, _) => SegmentedButton<ThemeMode>(
                    showSelectedIcon: false,
                    segments: [
                      ButtonSegment(value: ThemeMode.dark, label: Text(t('dark'))),
                      ButtonSegment(value: ThemeMode.light, label: Text(t('light'))),
                      ButtonSegment(value: ThemeMode.system, label: Text(t('system'))),
                    ],
                    selected: {mode},
                    onSelectionChanged: (v) => setTheme(v.first),
                  ),
                ),
              ]),
            )),
        GlassCard(
            margin: const EdgeInsets.only(bottom: 8),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Icon(Icons.auto_awesome, color: accent(6)),
                  const SizedBox(width: 12),
                  Expanded(child: Text(t('lookTitle'))),
                ]),
                const SizedBox(height: 10),
                ValueListenableBuilder<bool>(
                  valueListenable: freshLook,
                  builder: (_, fresh, _) => SegmentedButton<bool>(
                    showSelectedIcon: false,
                    segments: [
                      ButtonSegment(value: true, label: Text(t('fresh'), style: const TextStyle(fontSize: 12))),
                      ButtonSegment(value: false, label: Text(t('asIs'), style: const TextStyle(fontSize: 12))),
                    ],
                    selected: {fresh},
                    onSelectionChanged: (v) => setFreshLook(v.first),
                  ),
                ),
              ]),
            )),
        GlassCard(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
                leading: Icon(Icons.translate, color: accent(2)),
                title: Text(t('language')),
                subtitle: Text(langs[appLang.value]!),
                onTap: () => showDialog<void>(
                    context: context,
                    builder: (ctx) => Dialog(
                        child: SizedBox(height: 480, child: LanguageList(onPicked: () => Navigator.pop(ctx))))))),
        GlassCard(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
                leading: Icon(Icons.create_new_folder, color: accent(3)),
                title: Text(t('newFolder')),
                onTap: _newFolder)),
        GlassCard(
            child: ListTile(
                leading: Icon(Icons.info_outline, color: accent(5)),
                title: const Text(appTitle),
                subtitle: const Text('Version 1.0.12'))),
      ]);
}
