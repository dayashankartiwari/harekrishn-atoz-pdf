import 'dart:io';
import 'dart:ui' show ImageFilter;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'camera_page.dart';
import 'design/floating_dock.dart';
import 'design/tokens.dart';
import 'edit_page.dart';
import 'export_dialog.dart';
import 'imaging.dart';
import 'ink_page.dart';
import 'l10n.dart';
import 'lock.dart';
import 'main.dart' show lastStartStoppedAt;
import 'math_page.dart';
import 'pdf_builder.dart';
import 'pickers.dart';
import 'qr_page.dart';
import 'rebuild_page.dart';
import 'screens/files_screen.dart';
import 'screens/home_screen.dart';
import 'screens/import_session.dart';
import 'screens/multi_page_review.dart';
import 'screens/ocr_screen.dart';
import 'screens/reorder_pdf_screen.dart';
import 'screens/search_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/split_pdf_screen.dart';
import 'screens/tools_screen.dart';
import 'screens/watermark_screen.dart';
import 'store.dart';
import 'tools/tool_guide.dart';
import 'tools/tool_registry.dart';
import 'translate_page.dart';
import 'viewer_page.dart';
import 'convert/convert_tools.dart';
import 'design/glass_surface.dart' show showGlassSheet;
import 'design/platform_icons.dart';

const appTitle = 'ScanFam';

enum _PicSource { camera, gallery, files }

enum _DocSource { myFiles, device }

class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key, this.initialAction});

  final String? initialAction;

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> with WidgetsBindingObserver {
  String _folder = '';
  final Set<String> _picked = {};
  List<ScanDoc> _docs = [];
  List<String> _quickToolIds = List.of(defaultQuickToolIds);
  int _tab = 0; // 0 Home, 1 Files, 2 Tools, 3 Settings
  bool _homeGridView = false;
  final _searchFocus = FocusNode();
  DateTime? _lastBackAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Store.revision.addListener(_onStoreChanged);
    _refresh();
    SharedPreferences.getInstance().then((prefs) {
      final grid = prefs.getBool('home_grid_view') ?? false;
      final savedTab = prefs.getInt('library_tab_index') ?? 0;
      if (mounted) {
        setState(() {
          _homeGridView = grid;
          _tab = savedTab.clamp(0, 2); // never start on Settings
        });
      }
    });
    loadQuickToolIds().then((ids) {
      if (mounted) setState(() => _quickToolIds = ids);
    });
    final stopped = lastStartStoppedAt;
    if (stopped != null) {
      lastStartStoppedAt = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _msg('Last time the app stopped while: $stopped');
      });
    }
    if (widget.initialAction != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        switch (widget.initialAction) {
          case 'scan':
            _scan();
          case 'import':
            _fromFiles();
          case 'tools':
            _openToolsScreen();
        }
      });
    }
  }

  void _onStoreChanged() {
    if (mounted) _refresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _lastBackAt = null;
    }
  }

  @override
  void dispose() {
    Store.revision.removeListener(_onStoreChanged);
    WidgetsBinding.instance.removeObserver(this);
    _searchFocus.dispose();
    super.dispose();
  }

  void _refresh() => setState(() {
    _docs = Store.list(_folder);
  });

  void _msg(String t) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  void _selectTab(int idx, {bool focusSearch = false}) {
    _lastBackAt = null;
    final nextTab = idx.clamp(0, 3);
    setState(() {
      _tab = nextTab;
      if (nextTab != 1) {
        _folder = '';
        _picked.clear();
      }
      _refresh();
    });
    SharedPreferences.getInstance().then(
      (p) => p.setInt('library_tab_index', nextTab),
    );
    _searchFocus.unfocus();
  }

  Future<void> _openFolderPage(String folder) async {
    if (folder == Store.safeFolder) {
      final problem = await deviceAuth(t('safeOpen'));
      if (problem != null) {
        if (mounted) _msg(problem);
        return;
      }
    }
    setState(() {
      _folder = folder;
      _picked.clear();
      _refresh();
    });
    if (!mounted) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => StatefulBuilder(
          builder: (ctx, setModalState) => Scaffold(
            backgroundColor: AppTokens.of(ctx).canvas,
            body: FilesScreen(
              folder: _folder,
              docs: _docs,
              pickedIds: _picked,
              bottomClearance: AppSpace.s24,
              onSelectFolder: (f) async {
                if (f == Store.safeFolder) {
                  final problem = await deviceAuth(t('safeOpen'));
                  if (problem != null) {
                    if (mounted) _msg(problem);
                    return;
                  }
                }
                setModalState(() {
                  _folder = f;
                  _picked.clear();
                  _docs = Store.list(_folder);
                });
              },
              onNewFolder: () async {
                await _newFolder();
                if (ctx.mounted) setModalState(() {});
              },
              onOpenDoc: (d) => _openDoc(d),
              onTogglePick: (d) => setModalState(() {
                _picked.contains(d.id)
                    ? _picked.remove(d.id)
                    : _picked.add(d.id);
              }),
              onClearPicked: () => setModalState(_picked.clear),
              onMergePicked: _mergeDocs,
              onToggleFavourite: (d) async {
                await _toggleFavourite(d);
                if (ctx.mounted) setModalState(() {});
              },
              docMenuBuilder: _docMenuBuilder,
              onScan: _scan,
              onImportFiles: _fromFiles,
              onOpenSearch: _openSearch,
              onOpenSettings: _openSettings,
            ),
          ),
        ),
      ),
    );
    if (mounted) {
      setState(() {
        _folder = '';
        _picked.clear();
        _refresh();
      });
    }
  }

  Future<void> _openEditor({
    ScanDoc? doc,
    List<Uint8List> pages = const [],
    String tool = '',
    bool clean = false,
  }) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => EditPage(
          doc: doc,
          initial: pages,
          folder: _folder,
          startTool: tool,
          cleanLook: clean,
        ),
      ),
    );
    if (mounted) _refresh();
  }

  Future<void> _openImportSession({
    Future<List<Uint8List>> Function()? loadImages,
    Future<List<String>> Function()? loadPaths,
    Future<PickedImportBatch> Function(BuildContext context)? loadBatchWithContext,
    bool skipCrop = false,
  }) async {
    await Navigator.push(
      context,
      PageRouteBuilder<void>(
        opaque: true,
        transitionDuration: const Duration(milliseconds: 140),
        reverseTransitionDuration: const Duration(milliseconds: 140),
        pageBuilder: (_, _, _) => ImportSessionPage(
          loadImages: loadImages,
          loadPaths: loadPaths,
          loadBatchWithContext: loadBatchWithContext,
          folder: _folder,
          cleanLook: false,
          skipCrop: skipCrop,
        ),
        transitionsBuilder: (_, anim, _, child) =>
            FadeTransition(opacity: anim, child: child),
      ),
    );
    if (mounted) _refresh();
  }

  Future<void> _scan() => _takePhoto();

  /// The plus button: a blurred overlay with Camera, Photos and Import Files.
  void _openAddMenu() {
    _lastBackAt = null;
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: t('cancel'),
      barrierColor: Colors.black.withValues(alpha: 0.35),
      transitionDuration: const Duration(milliseconds: 160),
      transitionBuilder: (_, anim, _, child) =>
          FadeTransition(opacity: anim, child: child),
      pageBuilder: (ctx, _, _) => BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Container(
                  padding: const EdgeInsets.fromLTRB(12, 22, 12, 18),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(32),
                  ),
                  child: Row(
                    children: [
                      _AddOption(
                        icon: Icons.photo_camera_outlined,
                        label: t('camera'),
                        onTap: () {
                          Navigator.pop(ctx);
                          _takePhoto();
                        },
                      ),
                      _AddOption(
                        icon: Icons.image_outlined,
                        label: t('photos'),
                        onTap: () {
                          Navigator.pop(ctx);
                          _fromGallery();
                        },
                      ),
                      _AddOption(
                        icon: Icons.upload_file_outlined,
                        label: t('importFilesBtn'),
                        onTap: () {
                          Navigator.pop(ctx);
                          _fromFiles();
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 22),
                Material(
                  color: Colors.white,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => Navigator.pop(ctx),
                    child: const SizedBox(
                      width: 60,
                      height: 60,
                      child: Icon(Icons.close_rounded, color: Colors.black, size: 30),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<Uint8List?> _scanOne() async {
    final paths = await Navigator.push<List<String>>(
      context,
      MaterialPageRoute(builder: (_) => const CameraPage(maxShots: 1)),
    );
    if (paths == null || paths.isEmpty) return null;
    return normalizeImage(await XFile(paths.first).readAsBytes());
  }

  Future<void> _scanIdCard() async {
    try {
      _msg('Scan the front of the card');
      final front = await _pickOnePicture();
      if (front == null || !mounted) return;
      final both = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          title: Text(t('backSide')),
          content: Text(t('scanBackQ')),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(t('frontOnly')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(t('scanBack')),
            ),
          ],
        ),
      );
      final back = both == true ? await _pickOnePicture() : null;
      if (!mounted) return;
      await _openEditor(pages: [await composeIdCard(front, back)]);
    } catch (e) {
      if (mounted) _msg('ID card scan failed: $e');
    }
  }

  Future<void> _takePhoto() async {
    final paths = await Navigator.push<List<String>>(
      context,
      MaterialPageRoute(builder: (_) => const CameraPage()),
    );
    if (paths == null || paths.isEmpty || !mounted) return;
    await _openImportSession(loadPaths: () async => paths);
  }

  Future<void> _fromGallery() => _openImportSession(
    loadPaths: () async {
      final f = await ImagePicker().pickMultiImage();
      return f.map((x) => x.path).toList();
    },
  );

  Future<void> _fromFiles() => _openImportSession(
    skipCrop: true,
    loadBatchWithContext: pickFilesAsTempPaths,
  );

  Future<String?> _ask(String title, {String initial = ''}) async {
    final c = TextEditingController(text: initial);
    final v = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(title),
        content: TextField(controller: c, autofocus: true),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(t('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, c.text.trim()),
            child: Text(t('ok')),
          ),
        ],
      ),
    );
    c.dispose();
    return (v == null || v.isEmpty) ? null : v;
  }

  Future<void> _newFolder() async {
    final n = await _ask(t('newFolder'));
    if (n == null || !mounted) return;
    if (n.contains('/') || Store.folders().contains(n)) {
      _msg('Invalid or existing folder name');
      return;
    }
    await Store.createFolder(n);
    _refresh();
  }

  Future<void> _mergeDocs(List<ScanDoc> chosen) async {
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
      text: text.toString(),
    );
    _picked.clear();
    _refresh();
  }

  Future<bool> _allowed(ScanDoc d, String reason) async {
    if (!d.locked) return true;
    final problem = await deviceAuth(reason);
    if (problem != null && mounted) _msg(problem);
    return problem == null;
  }

  Future<void> _openDoc(ScanDoc d, {int initialPage = 0}) async {
    if (!await _allowed(d, 'Open ${d.name}')) return;
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ViewerPage(doc: d, initialPage: initialPage),
      ),
    );
    if (mounted) _refresh();
  }

  Future<void> _selectFolder(String folder) async {
    if (folder == Store.safeFolder) {
      final problem = await deviceAuth(t('safeOpen'));
      if (problem != null) {
        if (mounted) _msg(problem);
        return;
      }
    }
    setState(() {
      _folder = folder;
      _picked.clear();
      _refresh();
    });
  }

  Future<void> _toggleFavourite(ScanDoc d) async {
    if (!await _allowed(d, 'Favourite ${d.name}')) return;
    HapticFeedback.selectionClick();
    await Store.setFavourite(d, !d.favourite);
    _refresh();
  }

  Future<void> _menu(String action, ScanDoc d) async {
    if (action != 'lock' && !await _allowed(d, 'Open ${d.name}')) return;
    if (!mounted) return;
    switch (action) {
      case 'lock':
        final problem = await deviceAuth(
          d.locked ? 'Remove the lock' : 'Lock ${d.name}',
        );
        if (problem != null) {
          _msg(problem);
        } else {
          await Store.setLocked(d, !d.locked);
        }
      case 'fav':
        await _toggleFavourite(d);
      case 'edit':
        await _openEditor(doc: d);
      case 'word':
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => RebuildPage(doc: d)),
        );
      case 'share':
        try {
          await exportDialog(context, d);
        } catch (e) {
          if (mounted) _msg('Could not share: $e');
        }
      case 'rename':
        final n = await _ask(t('rename'), initial: d.name);
        if (n != null) await Store.rename(d, n);
      case 'tag':
        final existing = d.tags.join(', ');
        final raw = await _ask(t('tagsLabel'), initial: existing);
        if (raw != null) {
          final parsed = raw
              .split(',')
              .map((e) => e.trim())
              .where((e) => e.isNotEmpty)
              .toList();
          await Store.setTags(d, parsed);
        }
      case 'move':
        final target = await showDialog<String>(
          context: context,
          builder: (_) => SimpleDialog(
            title: Text(t('moveTo')),
            children: [
              SimpleDialogOption(
                onPressed: () => Navigator.pop(context, ''),
                child: Text(t('mainList')),
              ),
              for (final f in Store.folders())
                SimpleDialogOption(
                  onPressed: () => Navigator.pop(context, f),
                  child: Text(f),
                ),
            ],
          ),
        );
        if (target != null && target != d.folder) await Store.move(d, target);
      case 'delete':
        final ok = await showDialog<bool>(
          context: context,
          builder: (_) => AlertDialog(
            title: Text(t('deleteConfirmTitle').replaceAll('{name}', d.name)),
            content: Text(t('deleteConfirmSub')),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(t('cancel')),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppTokens.of(context).destructive,
                  foregroundColor: AppTokens.of(context).onPrimary,
                ),
                onPressed: () => Navigator.pop(context, true),
                child: Text(t('delete')),
              ),
            ],
          ),
        );
        if (ok == true) await Store.delete(d);
    }
    if (mounted) _refresh();
  }

  Widget _docMenuBuilder(ScanDoc d) => PopupMenuButton<String>(
    onSelected: (a) => _menu(a, d),
    itemBuilder: (_) => [
      PopupMenuItem(
        value: 'fav',
        child: Text(d.favourite ? t('unfavourite') : t('favouriteAction')),
      ),
      PopupMenuItem(value: 'edit', child: Text(t('editPages'))),
      PopupMenuItem(value: 'word', child: Text(t('wordEditor'))),
      PopupMenuItem(value: 'share', child: Text(t('shareBtn'))),
      PopupMenuItem(value: 'tag', child: Text(t('tagsLabel'))),
      PopupMenuItem(
        value: 'lock',
        child: Text(d.locked ? t('removeLock') : t('lockInApp')),
      ),
      PopupMenuItem(value: 'rename', child: Text(t('rename'))),
      PopupMenuItem(value: 'move', child: Text(t('moveToFolder'))),
      PopupMenuItem(value: 'delete', child: Text(t('delete'))),
    ],
  );

  /// Lets the user pick one PDF or picture from the device and saves it in My Files,
  /// so every tool can work on it like on a document the app made itself.
  Future<ScanDoc?> _importDeviceDoc() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png'],
    );
    if (files.isEmpty || !mounted) return null;
    final f = files.first;
    final path = f.path;
    if (path == null) {
      _msg('Could not read ${f.name}');
      return null;
    }
    try {
      final pageBytes = path.toLowerCase().endsWith('.pdf')
          ? await pdfToPages(context, path)
          : [await normalizeImage(await File(path).readAsBytes())];
      if (pageBytes.isEmpty) return null;
      return await Store.save(
        name: f.name.replaceFirst(RegExp(r'\.[A-Za-z]+$'), ''),
        folder: '',
        pages: [for (final b in pageBytes) PageSave(b)],
      );
    } catch (e) {
      if (mounted) _msg('Could not open ${f.name}: $e');
      return null;
    }
  }

  /// Merges PDFs picked from the device into one new document.
  Future<void> _mergeFromDevice() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (files.isEmpty || !mounted) return;
    if (files.length < 2) {
      _msg('Pick two or more PDFs to merge');
      return;
    }
    try {
      final pages = <PageSave>[];
      for (final f in files) {
        final path = f.path;
        if (path == null) throw StateError('Could not read ${f.name}');
        if (!mounted) return;
        for (final b in await pdfToPages(context, path)) {
          pages.add(PageSave(b));
        }
      }
      await Store.save(
        name: 'Merged ${files.length} documents',
        folder: '',
        pages: pages,
      );
      if (mounted) {
        _refresh();
        _msg('Merged ${files.length} PDFs into My Files');
      }
    } catch (e) {
      if (mounted) _msg('Could not merge: $e');
    }
  }

  void _openMergeSourceSheet() {
    showGlassSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(
                Icons.folder_outlined,
                color: AppTokens.of(ctx).primary,
              ),
              title: Text(t('myFiles'), style: AppType.toolTitle(ctx)),
              onTap: () async {
                Navigator.pop(ctx);
                await _openFolderPage('');
                if (mounted) _msg(t('mergeHint'));
              },
            ),
            ListTile(
              leading: Icon(
                Icons.smartphone_outlined,
                color: AppTokens.of(ctx).primary,
              ),
              title: Text(t('chooseFromDevice'), style: AppType.toolTitle(ctx)),
              onTap: () {
                Navigator.pop(ctx);
                _mergeFromDevice();
              },
            ),
            const SizedBox(height: AppSpace.s8),
          ],
        ),
      ),
    );
  }

  /// Asks where pictures should come from: camera, gallery or the device files.
  Future<_PicSource?> _askSource() => showGlassSheet<_PicSource>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: Icon(
              Icons.camera_alt_outlined,
              color: AppTokens.of(ctx).primary,
            ),
            title: Text(t('camera'), style: AppType.toolTitle(ctx)),
            onTap: () => Navigator.pop(ctx, _PicSource.camera),
          ),
          ListTile(
            leading: Icon(
              photosIcon,
              color: AppTokens.of(ctx).primary,
            ),
            title: Text(t('fromGallery'), style: AppType.toolTitle(ctx)),
            onTap: () => Navigator.pop(ctx, _PicSource.gallery),
          ),
          ListTile(
            leading: Icon(
              filesIcon,
              color: AppTokens.of(ctx).primary,
            ),
            title: Text(t('openFileTitle'), style: AppType.toolTitle(ctx)),
            subtitle: Text(t('importFileSub'), style: AppType.metadata(ctx)),
            onTap: () => Navigator.pop(ctx, _PicSource.files),
          ),
          const SizedBox(height: AppSpace.s8),
        ],
      ),
    ),
  );

  Future<void> _openPhotosSheet() async {
    final src = await _askSource();
    if (src == null || !mounted) return;
    switch (src) {
      case _PicSource.camera:
        await _takePhoto();
      case _PicSource.gallery:
        await _fromGallery();
      case _PicSource.files:
        await _fromFiles();
    }
  }

  /// One picture from the camera, the gallery or the device files. Null when cancelled.
  Future<Uint8List?> _pickOnePicture() async {
    final src = await _askSource();
    if (src == null || !mounted) return null;
    switch (src) {
      case _PicSource.camera:
        return _scanOne();
      case _PicSource.gallery:
        final f = await ImagePicker().pickImage(source: ImageSource.gallery);
        return f == null ? null : normalizeImage(await f.readAsBytes());
      case _PicSource.files:
        final files = await FilePicker.pickFiles(
          type: FileType.custom,
          allowedExtensions: ['jpg', 'jpeg', 'png'],
        );
        final path = files.isEmpty ? null : files.first.path;
        return path == null ? null : normalizeImage(await File(path).readAsBytes());
    }
  }

  /// Asks whether a document comes from My Files or from the device.
  Future<_DocSource?> _askDocSource() => showGlassSheet<_DocSource>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: Icon(
              Icons.folder_outlined,
              color: AppTokens.of(ctx).primary,
            ),
            title: Text(t('myFiles'), style: AppType.toolTitle(ctx)),
            onTap: () => Navigator.pop(ctx, _DocSource.myFiles),
          ),
          ListTile(
            leading: Icon(
              Icons.smartphone_outlined,
              color: AppTokens.of(ctx).primary,
            ),
            title: Text(t('chooseFromDevice'), style: AppType.toolTitle(ctx)),
            onTap: () => Navigator.pop(ctx, _DocSource.device),
          ),
          const SizedBox(height: AppSpace.s8),
        ],
      ),
    ),
  );

  Future<ScanDoc?> _pickDocument() async {
    final src = await _askDocSource();
    if (src == null || !mounted) return null;
    if (src == _DocSource.device) return _importDeviceDoc();
    return _pickAppDocument();
  }

  Future<ScanDoc?> _pickAppDocument() async {
    final pool = Store.all();
    if (pool.isEmpty) {
      _msg(t('noDocs'));
      return null;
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
            for (final d in pool)
              ListTile(
                leading: Icon(
                  d.locked
                      ? Icons.lock_outline_rounded
                      : Icons.description_outlined,
                ),
                title: Text(
                  d.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text('${d.pages} ${t('pagesWord')}'),
                onTap: () => Navigator.pop(ctx, d),
              ),
          ],
        ),
      ),
    );
    if (chosen == null) return null;
    if (!await _allowed(chosen, 'Open ${chosen.name}')) return null;
    return chosen;
  }

  Future<(Uint8List bytes, String name, String folder)?> _pickPdfSource({
    ScanDoc? initialDoc,
  }) async {
    if (initialDoc != null) {
      if (!await _allowed(initialDoc, 'Open ${initialDoc.name}')) return null;
      return (
        await initialDoc.pdf.readAsBytes(),
        initialDoc.name,
        initialDoc.folder,
      );
    }
    final src = await _askDocSource();
    if (src == null || !mounted) return null;
    if (src == _DocSource.device) {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
      );
      if (files.isEmpty) return null;
      final f = files.first;
      final bytes = f.path != null ? await File(f.path!).readAsBytes() : null;
      if (bytes == null) return null;
      final cleanName = f.name.replaceFirst(
        RegExp(r'\.pdf$', caseSensitive: false),
        '',
      );
      return (bytes, cleanName, '');
    }
    final doc = await _pickAppDocument();
    if (doc == null) return null;
    return (await doc.pdf.readAsBytes(), doc.name, doc.folder);
  }

  Future<void> _runTool(ToolSpec tool) async {
    final tk = AppTokens.of(context);
    final ok = await maybeShowToolGuide(
      context,
      toolId: tool.id,
      fallbackTitle: t(tool.titleKey),
      fallbackSummary: t(tool.subtitleKey),
      icon: tool.displayIcon,
      accentColor: tool.resolveColor(tk),
    );
    if (!ok || !mounted) return;
    switch (tool.id) {
      case 'import_files':
        _openImportSheet();
      case 'scan_doc':
        await _openPhotosSheet();
      case 'take_photo':
        await _takePhoto();
      case 'id_card':
        await _scanIdCard();
      case 'import_photos':
      case 'images_to_pdf':
        _openPhotosSheet();
      case 'open_file':
        await _fromFiles();
      case 'scan_qr':
      case 'qr_scan':
        final qrSrc = await _askSource();
        if (qrSrc == null || !mounted) return;
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => QrPage(source: qrSrc.name)),
        );
      case 'write_hand':
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const InkPage()),
        );
      case 'solve_math':
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const MathPage()),
        );
      case 'extract_text':
        final textDoc = await _pickDocument();
        if (textDoc == null || !mounted) return;
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => OcrScreen(doc: textDoc)),
        );
        if (mounted) _refresh();
      case 'open_safe':
        await _openFolderPage(Store.safeFolder);
      case 'app_lock':
        _selectTab(3);
      case 'merge_pdfs':
        _openMergeSourceSheet();
      case 'split_pdf':
        final src = await _pickPdfSource();
        if (src == null || !mounted) return;
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => SplitPdfScreen(
              sourceBytes: src.$1,
              sourceName: src.$2,
              folder: src.$3,
            ),
          ),
        );
        if (mounted) _refresh();
      case 'reorder_pdf':
        final src = await _pickPdfSource();
        if (src == null || !mounted) return;
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ReorderPdfScreen(
              sourceBytes: src.$1,
              sourceName: src.$2,
              folder: src.$3,
            ),
          ),
        );
        if (mounted) _refresh();
      case 'add_watermark':
        final src = await _pickPdfSource();
        if (src == null || !mounted) return;
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => AddWatermarkScreen(
              sourceBytes: src.$1,
              sourceName: src.$2,
              folder: src.$3,
            ),
          ),
        );
        if (mounted) _refresh();
      case 'remove_watermark':
        final src = await _pickPdfSource();
        if (src == null || !mounted) return;
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => RemoveWatermarkScreen(
              sourceBytes: src.$1,
              sourceName: src.$2,
              folder: src.$3,
            ),
          ),
        );
        if (mounted) _refresh();
      case 'edit_pdf':
        final d = await _pickDocument();
        if (d == null || !mounted) return;
        await _openEditor(doc: d);
      case 'reorder_pages':
      case 'edit_pages':
        final d = await _pickDocument();
        if (d == null || !mounted) return;
        final pages = await MultiPageReviewScreen.loadFromDoc(d);
        if (!mounted || pages.isEmpty) return;
        await Navigator.push<ScanDoc?>(
          context,
          MaterialPageRoute(
            builder: (_) => MultiPageReviewScreen(
              initialPages: pages,
              doc: d,
              folder: d.folder,
            ),
          ),
        );
        if (mounted) _refresh();
      case 'crop':
      case 'rotate':
      case 'enhance':
      case 'doodle':
      case 'add_text':
      case 'edit_text':
      case 'highlight':
      case 'sign_pdf':
      case 'watermark':
      case 'mask_details':
      case 'find_sensitive':
        final d = await _pickDocument();
        if (d == null || !mounted) return;
        final toolArg = switch (tool.id) {
          'sign_pdf' => 'sign',
          'doodle' => 'sign',
          'highlight' => 'highlight',
          'add_text' => 'text',
          'edit_text' => 'edittext',
          'mask_details' => 'mask',
          'find_sensitive' => 'mask',
          'watermark' => 'watermark',
          'rotate' => 'rotate',
          'crop' => 'crop',
          _ => '',
        };
        await _openEditor(doc: d, tool: toolArg);
      case 'extract_pages':
        final d = await _pickDocument();
        if (d == null || !mounted) return;
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => ViewerPage(doc: d)),
        );
        if (mounted) _refresh();
      case 'image_to_docx':
        await convertImageToDocx(context, _pickAppDocument);
      case 'pdf_to_docx':
        await convertPdfToDocx(context, _pickPdfSource);
      case 'docx_to_pdf':
        await convertDocxToPdf(context, folder: _folder);
        if (mounted) _refresh();
      case 'docx_to_images':
        await convertDocxToImages(context);
      case 'pdf_to_images':
        final d = await _pickDocument();
        if (d == null || !mounted) return;
        final chosenFmt = await showGlassSheet<ExportFormat>(
          context: context,
          showDragHandle: true,
          builder: (ctx) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const Icon(Icons.image_outlined),
                  title: Text(t('toJpg')),
                  onTap: () => Navigator.pop(ctx, ExportFormat.jpg),
                ),
                ListTile(
                  leading: const Icon(Icons.broken_image_outlined),
                  title: Text(t('toPng')),
                  onTap: () => Navigator.pop(ctx, ExportFormat.png),
                ),
              ],
            ),
          ),
        );
        if (chosenFmt == null || !mounted) return;
        try {
          await exportDialog(context, d, format: chosenFmt);
        } catch (e) {
          if (mounted) _msg('Could not export: $e');
        }
      case 'compress_pdf':
      case 'export_jpg':
      case 'export_png':
      case 'save_text':
      case 'protect_pdf':
      case 'lock_pdf':
        final d = await _pickDocument();
        if (d == null || !mounted) return;
        final fmt = switch (tool.id) {
          'compress_pdf' => ExportFormat.pdfSmall,
          'export_jpg' => ExportFormat.jpg,
          'export_png' => ExportFormat.png,
          'save_text' => ExportFormat.txt,
          _ => ExportFormat.pdf, // lock_pdf: the export sheet has the password switch
        };
        try {
          await exportDialog(context, d, format: fmt);
        } catch (e) {
          if (mounted) _msg('Could not export: $e');
        }
      case 'unmask_pdf':
        final d = await _pickDocument();
        if (d == null || !mounted) return;
        if (!d.hasMask) {
          _msg('This document has no draft mask boxes.');
          return;
        }
        await exportDialog(context, d, format: ExportFormat.pdf);
      case 'unlock_pdf':
        final unlockSrc = await _askDocSource();
        if (unlockSrc == null || !mounted) return;
        if (unlockSrc == _DocSource.device) {
          await _fromFiles();
        } else if (Store.all().any((d) => d.locked)) {
          await _selectFolder(Store.safeFolder);
          _selectTab(1);
        } else {
          _msg('No locked documents in My Files');
        }
      case 'print_pdf':
        final d = await _pickDocument();
        if (d == null || !mounted) return;
        await SharePlus.instance.share(
          ShareParams(files: [XFile(d.pdf.path, mimeType: 'application/pdf')]),
        );
      case 'translate':
        final d = await _pickDocument();
        if (d == null || !mounted) return;
        if (d.text.trim().isEmpty) {
          await Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => OcrScreen(doc: d)),
          );
          if (mounted) _refresh();
        } else {
          await Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => TranslatePage(text: d.text)),
          );
        }
      case 'rebuild_doc':
        final d = await _pickDocument();
        if (d == null || !mounted) return;
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => RebuildPage(doc: d)),
        );
    }
  }

  Future<void> _togglePin(ToolSpec tool) async {
    final prev = List<String>.of(_quickToolIds);
    final updated = List<String>.of(_quickToolIds);
    final wasPinned = updated.contains(tool.id);
    if (wasPinned) {
      if (updated.length <= 1) return;
      updated.remove(tool.id);
    } else {
      if (updated.length >= 7) updated.removeLast();
      updated.insert(0, tool.id);
    }
    setState(() => _quickToolIds = updated);
    await saveQuickToolIds(updated);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(wasPinned ? t('unpinnedMsg') : t('pinnedMsg')),
        action: SnackBarAction(
          label: t('undo'),
          onPressed: () async {
            setState(() => _quickToolIds = prev);
            await saveQuickToolIds(prev);
          },
        ),
      ),
    );
  }

  Future<void> _editQuickTools() async {
    final working = List<String>.of(_quickToolIds);
    await showGlassSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SafeArea(
          child: DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.7,
            maxChildSize: 0.9,
            builder: (_, sc) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.s16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(t('myFilesShortcuts'), style: AppType.section(ctx)),
                      TextButton(
                        onPressed: () async {
                          final defaults = await resetQuickToolIds();
                          setSheet(() {
                            working
                              ..clear()
                              ..addAll(defaults);
                          });
                        },
                        child: Text(t('resetDefaults')),
                      ),
                    ],
                  ),
                  Text(t('myFilesShortcutsSub'), style: AppType.metadata(ctx)),
                  const SizedBox(height: AppSpace.s8),
                  Expanded(
                    child: ListView.builder(
                      controller: sc,
                      itemCount: allTools.length,
                      itemBuilder: (_, i) {
                        final tool = allTools[i];
                        final checked = working.contains(tool.id);
                        return CheckboxListTile(
                          value: checked,
                          title: Text(t(tool.titleKey)),
                          subtitle: Text(
                            t(tool.subtitleKey),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          secondary: Icon(
                            tool.displayIcon,
                            color: tool.resolveColor(AppTokens.of(ctx)),
                          ),
                          onChanged: (v) {
                            setSheet(() {
                              if (v == true) {
                                if (working.length >= 4) working.removeLast();
                                working.add(tool.id);
                              } else if (working.length > 1) {
                                working.remove(tool.id);
                              }
                            });
                          },
                        );
                      },
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: AppSpace.s12),
                    child: FilledButton(
                      onPressed: () async {
                        while (working.length < 4) {
                          for (final id in defaultQuickToolIds) {
                            if (!working.contains(id)) {
                              working.add(id);
                              break;
                            }
                          }
                        }
                        setState(() => _quickToolIds = working);
                        await saveQuickToolIds(working);
                        if (ctx.mounted) Navigator.pop(ctx);
                      },
                      child: Text(t('save')),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _settingsScreen({required bool embedded, double? bottomClearance}) =>
      SettingsScreen(
        onNewFolder: _newFolder,
        bottomClearance: bottomClearance ?? AppSpace.s32,
        onEditQuickTools: _editQuickTools,
        onOpenWriteHand: () {
          if (!embedded) Navigator.pop(context);
          _runTool(findToolById('write_hand')!);
        },
        onOpenSolveMath: () {
          if (!embedded) Navigator.pop(context);
          _runTool(findToolById('solve_math')!);
        },
      );

  void _openSettings() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => _settingsScreen(embedded: false)),
    );
  }

  void _openSearch() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text(t('searchTab'))),
          body: SearchScreen(
            focusNode: _searchFocus,
            bottomClearance: AppSpace.s24,
            onRunTool: (tool) {
              Navigator.pop(context);
              _runTool(tool);
            },
            onOpenDoc: (d, {initialPage = 0}) {
              Navigator.pop(context);
              _openDoc(d, initialPage: initialPage);
            },
          ),
        ),
      ),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_searchFocus.canRequestFocus) _searchFocus.requestFocus();
    });
  }

  void _openToolsScreen() {
    _lastBackAt = null;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ToolsScreen(
          quickToolIds: _quickToolIds,
          bottomClearance: AppSpace.s24,
          onRunTool: (tool) {
            Navigator.pop(context);
            _runTool(tool);
          },
          onTogglePin: _togglePin,
          onShowGuide: (tool) {
            final tk = AppTokens.of(context);
            maybeShowToolGuide(
              context,
              toolId: tool.id,
              fallbackTitle: t(tool.titleKey),
              fallbackSummary: t(tool.subtitleKey),
              icon: tool.displayIcon,
              accentColor: tool.resolveColor(tk),
              force: true,
            );
          },
        ),
      ),
    );
  }

  void _openImportSheet() {
    _lastBackAt = null;
    showGlassSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(
                Icons.camera_alt_outlined,
                color: AppTokens.of(ctx).primary,
              ),
              title: Text(t('camera'), style: AppType.toolTitle(ctx)),
              onTap: () {
                Navigator.pop(ctx);
                _takePhoto();
              },
            ),
            ListTile(
              leading: Icon(
                photosIcon,
                color: AppTokens.of(ctx).primary,
              ),
              title: Text(t('photos'), style: AppType.toolTitle(ctx)),
              subtitle: Text(
                t('toolSubImportPhotos'),
                style: AppType.metadata(ctx),
              ),
              onTap: () {
                Navigator.pop(ctx);
                _fromGallery();
              },
            ),
            ListTile(
              leading: Icon(
                filesIcon,
                color: AppTokens.of(ctx).primary,
              ),
              title: Text(t('openFileTitle'), style: AppType.toolTitle(ctx)),
              subtitle: Text(t('importFileSub'), style: AppType.metadata(ctx)),
              onTap: () {
                Navigator.pop(ctx);
                _fromFiles();
              },
            ),
            const SizedBox(height: AppSpace.s8),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final isTablet = width >= 760;
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final clearance = isTablet ? AppSpace.s24 : floatingDockClearance(context);
    final allDocs = Store.all();
    final tabIndex = _tab.clamp(0, 3);

    final body = switch (tabIndex) {
      0 => HomeScreen(
        allDocs: allDocs,
        quickToolIds: _quickToolIds,
        bottomClearance: clearance,
        isGridView: _homeGridView,
        onToggleViewMode: () async {
          final next = !_homeGridView;
          setState(() => _homeGridView = next);
          final prefs = await SharedPreferences.getInstance();
          await prefs.setBool('home_grid_view', next);
        },
        onImport: _openImportSheet,
        onOpenSearch: _openSearch,
        onOpenTools: () => _selectTab(2),
        onOpenFolder: _openFolderPage,
        onRunTool: _runTool,
        onToggleFavourite: _toggleFavourite,
        onOpenDoc: (d) => _openDoc(d),
        docMenuBuilder: _docMenuBuilder,
      ),
      1 => FilesScreen(
        folder: _folder,
        docs: _docs,
        pickedIds: _picked,
        bottomClearance: clearance,
        onSelectFolder: (f) async {
          if (f == Store.safeFolder) {
            final problem = await deviceAuth(t('safeOpen'));
            if (problem != null) {
              if (mounted) _msg(problem);
              return;
            }
          }
          setState(() {
            _folder = f;
            _picked.clear();
            _docs = Store.list(_folder);
          });
        },
        onNewFolder: _newFolder,
        onOpenDoc: (d) => _openDoc(d),
        onTogglePick: (d) => setState(() {
          _picked.contains(d.id) ? _picked.remove(d.id) : _picked.add(d.id);
        }),
        onClearPicked: () => setState(_picked.clear),
        onMergePicked: _mergeDocs,
        onToggleFavourite: _toggleFavourite,
        docMenuBuilder: _docMenuBuilder,
        onScan: _scan,
        onImportFiles: _openImportSheet,
        onOpenSearch: _openSearch,
      ),
      3 => _settingsScreen(embedded: true, bottomClearance: clearance),
      _ => ToolsScreen(
        quickToolIds: _quickToolIds,
        bottomClearance: clearance,
        embedded: true,
        onOpenSearch: _openSearch,
        onRunTool: _runTool,
        onTogglePin: _togglePin,
        onShowGuide: (tool) {
          final tk = AppTokens.of(context);
          maybeShowToolGuide(
            context,
            toolId: tool.id,
            fallbackTitle: t(tool.titleKey),
            fallbackSummary: t(tool.subtitleKey),
            icon: tool.displayIcon,
            accentColor: tool.resolveColor(tk),
            force: true,
          );
        },
      ),
    };

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_picked.isNotEmpty) {
          setState(_picked.clear);
          return;
        }
        if (tabIndex != 0) {
          _selectTab(0);
          return;
        }
        if (Theme.of(context).platform != TargetPlatform.android) {
          SystemNavigator.pop();
          return;
        }
        final now = DateTime.now();
        final prev = _lastBackAt;
        if (prev != null &&
            now.difference(prev) <= const Duration(seconds: 2)) {
          _lastBackAt = null;
          ScaffoldMessenger.of(context).hideCurrentSnackBar();
          SystemNavigator.pop();
          return;
        }
        _lastBackAt = now;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(t('pressBackAgainExit')),
              duration: const Duration(seconds: 2),
            ),
          );
      },
      child: Scaffold(
        backgroundColor: AppTokens.of(context).canvas,
        body: isTablet
            ? Row(
                children: [
                  NavigationRail(
                    selectedIndex: tabIndex,
                    onDestinationSelected: _selectTab,
                    labelType: NavigationRailLabelType.all,
                    leading: Padding(
                      padding: const EdgeInsets.only(bottom: AppSpace.s12),
                      child: FloatingActionButton(
                        heroTag: 'rail_create',
                        onPressed: _openAddMenu,
                        child: const Icon(Icons.add_rounded),
                      ),
                    ),
                    destinations: [
                      NavigationRailDestination(
                        icon: const Icon(Icons.home_outlined),
                        selectedIcon: const Icon(Icons.home_rounded),
                        label: Text(t('home')),
                      ),
                      NavigationRailDestination(
                        icon: const Icon(Icons.folder_outlined),
                        selectedIcon: const Icon(Icons.folder_rounded),
                        label: Text(t('myFiles')),
                      ),
                      NavigationRailDestination(
                        icon: const Icon(Icons.grid_view_outlined),
                        selectedIcon: const Icon(Icons.grid_view_rounded),
                        label: Text(t('tools')),
                      ),
                      NavigationRailDestination(
                        icon: const Icon(Icons.settings_outlined),
                        selectedIcon: const Icon(Icons.settings_rounded),
                        label: Text(t('settings')),
                      ),
                    ],
                  ),
                  Expanded(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1120),
                        child: body,
                      ),
                    ),
                  ),
                ],
              )
            : Stack(
                children: [
                  Positioned.fill(child: body),
                  if (!keyboardOpen)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: FloatingDock(
                        currentIndex: tabIndex,
                        onSelect: _selectTab,
                        onCreate: _openAddMenu,
                        homeLabel: t('home'),
                        filesLabel: t('myFiles'),
                        toolsLabel: t('tools'),
                        cameraLabel: t('add'),
                        settingsLabel: t('settings'),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}

class _AddOption extends StatelessWidget {
  const _AddOption({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Expanded(
    child: InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 66,
              height: 66,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: Colors.black, width: 2),
              ),
              child: Icon(icon, color: Colors.black, size: 30),
            ),
            const SizedBox(height: 10),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.black,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
