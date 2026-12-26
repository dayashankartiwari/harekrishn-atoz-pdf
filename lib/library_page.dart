import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'camera_page.dart';
import 'design/sf_icons.dart';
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
import 'qr_result.dart';
import 'rebuild_page.dart';
import 'screens/files_screen.dart';
import 'screens/home_screen.dart';
import 'screens/import_session.dart';
import 'screens/making_page_screen.dart';
import 'screens/multi_page_review.dart';
import 'screens/ocr_screen.dart';
import 'screens/pdf_success_screen.dart';
import 'screens/reorder_pdf_screen.dart';
import 'screens/search_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/split_pdf_screen.dart';
import 'screens/tools_screen.dart';
import 'screens/watermark_screen.dart';
import 'screens/office_edit_page.dart';
import 'reminders.dart';
import 'store.dart';
import 'tools/tool_guide.dart';
import 'tools/tool_registry.dart';
import 'translate_page.dart';
import 'viewer_page.dart';
import 'design/add_sheet.dart';
import 'design/n_sheet.dart';
import 'design/n_widgets.dart';
import 'convert/convert_tools.dart';
import 'design/glass_surface.dart' show showGlassSheet;

const appTitle = 'ScanFam';

enum _PicSource { camera, gallery, files }

enum _DocSource { camera, gallery, device, myFiles }
enum _ConvSource { camera, gallery, files, myFiles, text }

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
    // Android tells the app when a file opened or shared with ScanFam has been copied.
    _shareChannel.setMethodCallHandler((call) async {
      if (call.method == 'inboxChanged') _checkInbox();
    });
    _checkInbox();
    Store.revision.addListener(_onStoreChanged);
    Store.showMyFiles.addListener(_showMyFiles);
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

  bool _readingShares = false;
  static const _shareChannel = MethodChannel('com.scanfam.inbox');

  void _checkInbox() {
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || _readingShares || ModalRoute.of(context)?.isCurrent != true) return;
      _readingShares = true;
      try {
        final root = await _shareChannel.invokeMethod<String>('root');
        if (root == null) return;
        final queue = Directory('$root/ImportQueue');
        if (!await queue.exists()) return;
        final batches = await queue.list(followLinks: false).where((e) =>
          e is Directory && RegExp(r'^[A-Fa-f0-9-]{36}$').hasMatch(e.uri.pathSegments.where((s) => s.isNotEmpty).last)
        ).toList();
        for (final batch in batches.whereType<Directory>()) {
          final paths = await batch.list(followLinks: false).where((f) => f is File &&
            RegExp(r'^\d{3}\.(jpg|png|pdf|docx)$').hasMatch(f.uri.pathSegments.last)).map((f) => f.path).toList();
          paths.sort();
          if (paths.isEmpty || paths.length > 20) continue;
          if (!mounted || ModalRoute.of(context)?.isCurrent != true ||
              WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) break;
          await _openImportSession(
            skipCrop: paths.any((p) => p.endsWith('.pdf') || p.endsWith('.docx')),
            loadBatchWithContext: (ctx) async {
              final result = await importSharedPaths(ctx, paths);
              if (result.paths.isNotEmpty) {
                try { await batch.delete(recursive: true); } on FileSystemException { /* keep for retry */ }
              }
              return result;
            },
          );
        }
      } on MissingPluginException {
        debugPrint('Share channel not registered');
      } on Exception {
        if (mounted) _msg('Could not read shared files. Please retry.');
      } finally {
        _readingShares = false;
      }
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  void _onStoreChanged() {
    if (mounted) _refresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkInbox();
    if (state == AppLifecycleState.paused) {
      _lastBackAt = null;
    }
  }

  @override
  void dispose() {
    Store.revision.removeListener(_onStoreChanged);
    Store.showMyFiles.removeListener(_showMyFiles);
    WidgetsBinding.instance.removeObserver(this);
    _shareChannel.setMethodCallHandler(null);
    _searchFocus.dispose();
    super.dispose();
  }

  void _showMyFiles() {
    if (mounted) _selectTab(1);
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
              onImportFiles: _openImportSheet,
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
    int marks(ScanDoc d) => d.pageMeta.fold<int>(
      0,
      (n, m) =>
          n +
          ((m as Map)['overlays'] as List)
              .where((o) => (o as Map)['mask'] != true && o['wm'] != true)
              .length,
    );
    final before = (tool == 'sign' && doc != null) ? marks(doc) : null;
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
    if (before != null && doc != null) {
      // A signature was added: tag the document so the Signed filter in My Files finds it.
      final id = doc.id;
      final now = Store.all().where((d) => d.id == id).firstOrNull;
      if (now != null && marks(now) > before && !now.tags.any((t) => t.toLowerCase() == 'signed')) {
        await Store.setTags(now, [...now.tags, 'signed']);
      }
    }
    if (mounted) _refresh();
  }

  Future<void> _openImportSession({
    Future<List<Uint8List>> Function()? loadImages,
    Future<List<String>> Function()? loadPaths,
    Future<PickedImportBatch> Function(BuildContext context)? loadBatchWithContext,
    bool skipCrop = false,
    bool cleanLook = false,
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
          cleanLook: cleanLook,
          skipCrop: skipCrop,
        ),
        transitionsBuilder: (_, anim, _, child) =>
            FadeTransition(opacity: anim, child: child),
      ),
    );
    if (mounted) _refresh();
  }

  Future<void> _scan() => _takePhoto();

  /// Opens the camera. It stays open under the next screens, so Back from them returns to the camera.
  Future<void> _takePhoto({CameraMode initialMode = CameraMode.document, bool locked = false}) async {
    await Navigator.push<List<String>>(
      context,
      MaterialPageRoute(
        builder: (_) => locked
            ? CameraPage(lockedMode: initialMode, onFinish: _finishCapture)
            : CameraPage(showModes: true, initialMode: initialMode, onFinish: _finishCapture),
      ),
    );
  }

  /// ID card from the Gallery (Photos on iPhone) or Files: the front, then the back from the same place.
  Future<void> _idCardFromPictures(_PicSource src) async {
    Future<String?> pickOne() async {
      if (src == _PicSource.gallery) return (await ImagePicker().pickImage(source: ImageSource.gallery))?.path;
      final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['jpg', 'jpeg', 'png']);
      return files.isEmpty ? null : files.first.path;
    }

    final front = await pickOne();
    if (front == null || !mounted) return;
    final both = await askCardBackSide(context);
    String? back;
    if (both == true) {
      back = await pickOne();
      if (!mounted) return;
    }
    await _buildIdCard([front, ?back], passport: false);
  }

  /// Runs when the camera's tick is pressed, with the camera still open underneath.
  Future<void> _finishCapture(List<String> paths, CameraMode mode) async {
    if (mode == CameraMode.idCard || mode == CameraMode.passport) {
      await _buildIdCard(paths, passport: mode == CameraMode.passport);
      return;
    }
    // A receipt is taken with the clean paper look, so the print is crisp.
    await _openImportSession(loadPaths: () async => paths, cleanLook: mode == CameraMode.receipt);
  }

  /// Puts the front (and the back, unless it is a passport) on one page, with a progress screen while it works.
  Future<void> _buildIdCard(List<String> paths, {required bool passport}) async {
    final progress = MaterialPageRoute<void>(
      builder: (_) => const PopScope(canPop: false, child: MakingPageScreen()),
    );
    final navigator = Navigator.of(context);
    unawaited(navigator.push(progress));
    Uint8List page;
    try {
      final sides = await Future.wait([
        for (final p in paths.take(passport ? 1 : 2)) XFile(p).readAsBytes(),
      ]);
      page = await composeIdCard(sides[0], sides.length > 1 ? sides[1] : null);
    } catch (e) {
      navigator.removeRoute(progress);
      if (mounted) _msg('ID card scan failed: $e');
      return;
    }
    navigator.removeRoute(progress);
    if (!mounted) return;
    await _openEditor(pages: [page]);
  }

  /// Picks photos, then crop and edit. Back from those screens returns to the photo picker, until the pictures
  /// are saved or the picker is closed without a choice.
  Future<void> _fromGallery() async {
    while (mounted) {
      var picked = false;
      final before = {for (final d in Store.all()) d.dir.path};
      await _openImportSession(
        loadPaths: () async {
          final f = await ImagePicker().pickMultiImage();
          picked = f.isNotEmpty;
          return f.map((x) => x.path).toList();
        },
      );
      final saved = Store.all().any((d) => !before.contains(d.dir.path));
      if (!picked || saved) return;
    }
  }

  Future<void> _fromFiles() async {
    final picked = await FilePicker.pickFiles(type: FileType.any);
    if (picked.isEmpty || !mounted) return;
    final office = RegExp(r'\.(docx|xlsx|pptx|txt)$', caseSensitive: false);
    final pages = RegExp(r'\.(jpg|jpeg|png|pdf)$', caseSensitive: false);
    final officeFiles = [for (final f in picked) if (f.path != null && office.hasMatch(f.name)) f];
    final pageFiles = [for (final f in picked) if (f.path != null && pages.hasMatch(f.name)) f];
    if (officeFiles.isEmpty && pageFiles.isEmpty) {
      _msg(t('pickSupported'));
      return;
    }
    ScanDoc? firstOffice;
    for (final f in officeFiles) {
      final name = f.name.replaceFirst(RegExp(r'\.\w+$'), '');
      final saved = await Store.saveFile(File(f.path!), name: name, folder: _folder);
      firstOffice ??= saved;
    }
    if (pageFiles.isNotEmpty) {
      await _openImportSession(
        skipCrop: true,
        loadBatchWithContext: (ctx) => importSharedPaths(
          ctx,
          [for (final f in pageFiles) f.path!],
          names: [for (final f in pageFiles) f.name],
        ),
      );
    } else if (firstOffice != null && mounted) {
      await _openDoc(firstOffice);
    }
    if (mounted) _refresh();
  }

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
    if (d.isFile) {
      Store.freshIds.remove(d.id);
      if (const {'docx', 'xlsx', 'pptx', 'txt'}.contains(d.ext)) {
        await Navigator.push(context, MaterialPageRoute(builder: (_) => OfficeEditPage(doc: d)));
      } else {
        await SharePlus.instance.share(ShareParams(files: [XFile(d.file.path)]));
      }
      return;
    }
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
      case 'smaller':
        try {
          await exportDialog(context, d, format: ExportFormat.pdfSmall);
        } catch (e) {
          if (mounted) _msg('Could not make it smaller: $e');
        }
      case 'translate':
        if (d.text.trim().isEmpty) {
          await Navigator.push(context, MaterialPageRoute(builder: (_) => OcrScreen(doc: d)));
          if (mounted) _refresh();
        } else {
          await Navigator.push(context, MaterialPageRoute(builder: (_) => TranslatePage(text: d.text)));
        }
      case 'split':
        final src = await _pickPdfSource(initialDoc: d);
        if (src == null || !mounted) return;
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => SplitPdfScreen(sourceBytes: src.$1, sourceName: src.$2, folder: src.$3)),
        );
        if (mounted) _refresh();
      case 'remind':
        final existing = await Reminders.get(d.id);
        if (!mounted) return;
        if (existing != null) {
          final remove = await showDialog<bool>(
            context: context,
            builder: (_) => AlertDialog(
              title: Text(t('setReminder')),
              content: Text(existing.toString().substring(0, 16)),
              actions: [
                TextButton(onPressed: () => Navigator.pop(context, false), child: Text(t('reminderChange'))),
                FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(t('reminderRemove'))),
              ],
            ),
          );
          if (remove == null) return;
          if (remove) {
            await Reminders.remove(d.id);
            return;
          }
        }
        if (!mounted) return;
        final day = await showDatePicker(
          context: context,
          initialDate: DateTime.now().add(const Duration(days: 1)),
          firstDate: DateTime.now(),
          lastDate: DateTime.now().add(const Duration(days: 3650)),
        );
        if (day == null || !mounted) return;
        final time = await showTimePicker(context: context, initialTime: const TimeOfDay(hour: 9, minute: 0));
        if (time == null || !mounted) return;
        final at = DateTime(day.year, day.month, day.day, time.hour, time.minute);
        if (!at.isAfter(DateTime.now())) {
          _msg(t('reminderPast'));
          return;
        }
        final ok = await Reminders.set(
          docId: d.id,
          title: d.name,
          body: t('reminderBody').replaceAll('{name}', d.name),
          at: at,
        );
        _msg(ok ? t('reminderSet') : t('reminderDenied'));
      case 'copy':
        await Store.duplicate(d);
        _msg(t('copyMade'));
      case 'merge':
        final others = Store.all().where((o) => o.id != d.id && !o.isFile).toList();
        if (others.isEmpty) {
          _msg(t('mergeNone'));
          return;
        }
        final other = await showDialog<ScanDoc>(
          context: context,
          builder: (_) => SimpleDialog(
            title: Text(t('mergeWithAnother')),
            children: [
              for (final o in others)
                SimpleDialogOption(onPressed: () => Navigator.pop(context, o), child: Text(o.name)),
            ],
          ),
        );
        if (other != null) await _mergeDocs([d, other]);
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
        if (d.isFile) {
          await SharePlus.instance.share(ShareParams(files: [XFile(d.file.path)]));
          return;
        }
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

  Widget _docMenuBuilder(ScanDoc d) => Builder(
    builder: (btn) => IconButton(
      key: Key('doc_menu_${d.id}'),
      tooltip: t('more'),
      icon: const Icon(Icons.more_vert_rounded),
      onPressed: () => _openDocMenu(btn, d),
    ),
  );

  /// Small popup next to the three dots. Every action of one document on one list.
  Future<void> _openDocMenu(BuildContext btn, ScanDoc d) async {
    final box = btn.findRenderObject() as RenderBox;
    final overlay = Overlay.of(btn).context.findRenderObject() as RenderBox;
    final topLeft = box.localToGlobal(Offset.zero, ancestor: overlay);
    final pos = RelativeRect.fromRect(topLeft & box.size, Offset.zero & overlay.size);
    final lockLabel = d.locked
        ? t('removeLock')
        : (Platform.isIOS ? t('lockPinFaceId') : t('lockPinFaceLock'));
    final rows = <(String, IconData, String, bool)>[
      ('share', Icons.ios_share_rounded, t('shareBtn'), false),
      ('convert', Icons.swap_horiz_rounded, t('convertToTitle'), false),
      ('smaller', Icons.compress_rounded, t('docSmaller'), false),
      ('edit', Icons.edit_note_rounded, t('docPages'), false),
      ('word', Icons.description_outlined, t('wordEditor'), false),
      ('translate', Icons.translate_rounded, t('smartTranslate'), false),
      ('rename', Icons.drive_file_rename_outline_rounded, t('rename'), false),
      ('move', Icons.folder_open_rounded, t('moveToFolder'), false),
      ('split', Icons.call_split_rounded, t('docSplit'), false),
      ('merge', Icons.merge_rounded, t('mergeWithAnother'), false),
      ('copy', Icons.copy_rounded, t('makeCopy'), false),
      ('tag', Icons.sell_outlined, t('tagsLabel'), false),
      ('remind', Icons.notifications_none_rounded, t('setReminder'), false),
      ('lock', d.locked ? Icons.lock_open_rounded : Icons.lock_outline_rounded, lockLabel, false),
      ('delete', Icons.delete_outline_rounded, t('delete'), true),
    ];
    if (d.isFile) {
      const keep = {'share', 'convert', 'rename', 'move', 'copy', 'tag', 'remind', 'lock', 'delete'};
      rows.removeWhere((r) => !keep.contains(r.$1) || (r.$1 == 'convert' && d.ext != 'docx' && d.ext != 'txt'));
    }
    final red = AppTokens.of(btn).destructive;
    final pick = await showMenu<String>(
      context: btn,
      position: pos,
      constraints: const BoxConstraints(minWidth: 200, maxWidth: 240),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      items: [
        for (final r in rows)
          PopupMenuItem<String>(
            key: Key('doc_item_${r.$1}'),
            value: r.$1,
            height: 36,
            child: Row(
              children: [
                Icon(r.$2, size: 19, color: r.$4 ? red : null),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(r.$3, style: TextStyle(fontSize: 13.5, color: r.$4 ? red : null)),
                ),
              ],
            ),
          ),
      ],
    );
    if (pick == null || !mounted) return;
    if (pick == 'convert' && d.isFile) {
      _openConvertFileSheet(d);
    } else if (pick == 'convert') {
      _openConvertDocSheet(d);
    } else {
      await _menu(pick, d);
    }
  }

  void _openConvertFileSheet(ScanDoc d) {
    final word = d.ext == 'docx';
    final choices = <(String, String, Future<void> Function(BuildContext))>[
      if (word) ('pdf', t('docsToPdfTitle'), (c) => convertDocxToPdf(c, folder: d.folder, docxPath: d.file.path)),
      if (word) ('txt', t('docxToTextTitle'), (c) => convertDocxToText(c, docxPath: d.file.path)),
      if (!word) ('pdf', t('textToPdfTitle'), (c) async => convertTextToPdf(c, folder: d.folder, givenText: await d.file.readAsString())),
      if (!word) ('docx', t('textToWordTitle'), (c) async => convertTextToDocx(c, givenText: await d.file.readAsString())),
    ];
    showGlassSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
          children: [
            for (final c in choices)
              ListTile(
                key: Key('conv_file_${c.$1}'),
                title: Text(c.$2),
                onTap: () async {
                  Navigator.pop(ctx);
                  await c.$3(context);
                  if (mounted) setState(() {});
                },
              ),
          ],
        ),
      ),
    );
  }

  void _openConvertDocSheet(ScanDoc d) {
    showGlassSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
          children: [
            NSheetTitle(t('convertToTitle')),
            for (final r in [
              ('to_pdf', 'd2pdf', NHue.blue, 'PDF'),
              ('to_image', 'p2img', NHue.pink, t('fmtJpg')),
              ('to_word', 'i2doc', NHue.violet, t('fmtWordTitle')),
              ('to_excel', 'p2xls', NHue.green, 'Excel'),
              ('to_text', 'p2doc', NHue.yellow, t('fmtTextTitle')),
              ('to_ppt', 'p2ppt', NHue.orange, 'PowerPoint'),
            ])
              NSheetRow(
                sf: r.$2,
                hue: r.$3,
                title: r.$4,
                onTap: () {
                  Navigator.pop(ctx);
                  _convertDoc(r.$1, d);
                },
              ),
          ],
        ),
      ),
    );
  }

  /// Lets the user pick one PDF or picture from the device and saves it in My Files,
  /// so every tool can work on it like on a document the app made itself.
  Future<ScanDoc?> _importDeviceDoc() async {
    final files = await FilePicker.pickFiles(type: FileType.any);
    if (files.isEmpty || !mounted) return null;
    return _importPickedDoc(files.first);
  }

  /// Saves a picked PDF, Word or picture file as a document in My Files.
  Future<ScanDoc?> _importPickedDoc(PlatformFile f) async {
    var path = f.path;
    if (path == null) {
      _msg('Could not read ${f.name}');
      return null;
    }
    if (!RegExp(r'\.(pdf|docx|txt|jpg|jpeg|png)$', caseSensitive: false).hasMatch(path)) {
      _msg('Pick a PDF, Word, text or picture file');
      return null;
    }
    if (path.toLowerCase().endsWith('.docx')) {
      path = await docxToTempPdf(context, path);
      if (path == null || !mounted) return null;
    } else if (path.toLowerCase().endsWith('.txt')) {
      path = await textFileToTempPdf(context, path);
      if (path == null || !mounted) return null;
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
    final picked = await FilePicker.pickFiles(type: FileType.any);
    final files = [
      for (final f in picked)
        if (RegExp(r'\.(pdf|docx)$', caseSensitive: false).hasMatch(f.name)) f,
    ];
    if (files.isEmpty || !mounted) return;
    if (files.length < 2) {
      _msg('Pick two or more PDF or Word files to merge');
      return;
    }
    try {
      final pages = <PageSave>[];
      for (final f in files) {
        var path = f.path;
        if (path == null) throw StateError('Could not read ${f.name}');
        if (!mounted) return;
        if (path.toLowerCase().endsWith('.docx')) {
          path = await docxToTempPdf(context, path);
          if (path == null || !mounted) return;
        }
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
        _msg('Merged ${files.length} files into My Files');
      }
    } catch (e) {
      if (mounted) _msg('Could not merge: $e');
    }
  }

  Future<void> _openMergeSourceSheet() async {
    final src = await _askDocSource(withCamera: false);
    if (src == null || !mounted) return;
    switch (src) {
      case _DocSource.camera:
      case _DocSource.gallery:
        final fresh = await _docFromSource(src);
        if (fresh == null || !mounted) return;
        await _openFolderPage('');
        if (mounted) _msg(t('mergeHint'));
      case _DocSource.device:
        await _mergeFromDevice();
      case _DocSource.myFiles:
        await _openFolderPage('');
        if (mounted) _msg(t('mergeHint'));
    }
  }

  /// Asks where pictures should come from: camera, gallery or the device files.
  /// QR and barcode reader: the camera screen in QR mode, or a picture from the gallery or files.
  Future<void> _openQr(_PicSource src) async {
    if (src == _PicSource.camera) {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const CameraPage(lockedMode: CameraMode.qr)),
      );
      return;
    }
    String? path;
    if (src == _PicSource.gallery) {
      path = (await ImagePicker().pickImage(source: ImageSource.gallery))?.path;
    } else {
      final r = await FilePicker.pickFiles(type: FileType.image);
      path = r.firstOrNull?.path;
    }
    if (path == null || !mounted) return;
    await readCodeFromChosenPicture(context, path);
  }

  Future<_PicSource?> _askSource() => showGlassSheet<_PicSource>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          NSheetTitle(t('addPagesTitle')),
          NSheetRow(
            sf: 'camera',
            hue: NHue.blue,
            title: t('camera'),
            subtitle: t('addCamSub'),
            onTap: () => Navigator.pop(ctx, _PicSource.camera),
          ),
          NSheetRow(
            sf: 'gallery',
            hue: NHue.pink,
            title: Platform.isIOS ? t('photos') : t('galleryWord'),
            subtitle: Platform.isIOS ? t('addPhotosSub') : t('addGallerySub'),
            onTap: () => Navigator.pop(ctx, _PicSource.gallery),
          ),
          NSheetRow(
            sf: 'files',
            hue: NHue.green,
            title: t('filesWord'),
            subtitle: t('addFilesSub'),
            onTap: () => Navigator.pop(ctx, _PicSource.files),
          ),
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

  /// One sheet for the tools: Camera, Gallery (Photos on iPhone), Files and My Files. [withCamera] false leaves
  /// out Camera and Gallery, for tools that need a PDF to start from. [lockedOnly] shows only Files and My Files,
  /// for Unlock and Unmask.
  Future<_DocSource?> _askDocSource({bool lockedOnly = false, bool withCamera = true}) => showGlassSheet<_DocSource>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          NSheetTitle(t('chooseDoc')),
          if (withCamera) ...[
            NSheetRow(
              sf: 'camera',
              hue: NHue.blue,
              title: t('camera'),
              subtitle: t('addCamSub'),
              onTap: () => Navigator.pop(ctx, _DocSource.camera),
            ),
            NSheetRow(
              sf: 'gallery',
              hue: NHue.pink,
              title: Platform.isIOS ? t('photos') : t('galleryWord'),
              subtitle: Platform.isIOS ? t('addPhotosSub') : t('addGallerySub'),
              onTap: () => Navigator.pop(ctx, _DocSource.gallery),
            ),
          ],
          NSheetRow(
            sf: 'files',
            hue: NHue.green,
            title: t('filesWord'),
            subtitle: lockedOnly ? t('docLockedFilesSub') : (withCamera ? t('addFilesSub') : t('pdfFilesSub')),
            onTap: () => Navigator.pop(ctx, _DocSource.device),
          ),
          NSheetRow(
            sf: 'imp',
            hue: NHue.violet,
            title: t('myFiles'),
            subtitle: lockedOnly ? t('docLockedMySub') : t('docMyFilesSub'),
            onTap: () => Navigator.pop(ctx, _DocSource.myFiles),
          ),
        ],
      ),
    ),
  );

  /// Runs the camera or gallery import and returns the document it saved, or null if none.
  Future<ScanDoc?> _newDocFrom(Future<void> Function() run) async {
    final before = {for (final d in Store.all()) d.dir.path};
    await run();
    if (!mounted) return null;
    final fresh = Store.all().where((d) => !before.contains(d.dir.path)).toList();
    return fresh.isEmpty ? null : fresh.first;
  }

  Future<ScanDoc?> _docFromSource(_DocSource src) {
    switch (src) {
      case _DocSource.camera:
        return _newDocFrom(_takePhoto);
      case _DocSource.gallery:
        return _newDocFrom(_fromGallery);
      case _DocSource.device:
        return _importDeviceDoc();
      case _DocSource.myFiles:
        return _pickAppDocument();
    }
  }

  Future<ScanDoc?> _pickDocument({bool lockedOnly = false, bool withCamera = true}) async {
    final src = await _askDocSource(lockedOnly: lockedOnly, withCamera: withCamera);
    if (src == null || !mounted) return null;
    return _docFromSource(src);
  }

  Future<ScanDoc?> _pickAppDocument() async {
    final pool = Store.all().where((d) => !d.isFile).toList();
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
                leading: SfIcon(d.locked ? 'lock' : 'doc'),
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
    bool withCamera = true,
  }) async {
    if (initialDoc != null) {
      if (!await _allowed(initialDoc, 'Open ${initialDoc.name}')) return null;
      return (
        await initialDoc.pdf.readAsBytes(),
        initialDoc.name,
        initialDoc.folder,
      );
    }
    final src = await _askDocSource(withCamera: withCamera);
    if (src == null || !mounted) return null;
    if (src == _DocSource.camera || src == _DocSource.gallery) {
      final fresh = await _docFromSource(src);
      if (fresh == null) return null;
      return (await fresh.pdf.readAsBytes(), fresh.name, fresh.folder);
    }
    if (src == _DocSource.device) {
      final files = await FilePicker.pickFiles(type: FileType.any);
      if (files.isEmpty || !mounted) return null;
      final f = files.first;
      var path = f.path;
      if (path == null || !RegExp(r'\.(pdf|docx)$', caseSensitive: false).hasMatch(path)) {
        _msg('Pick a PDF or Word file');
        return null;
      }
      if (path.toLowerCase().endsWith('.docx')) {
        path = await docxToTempPdf(context, path);
        if (path == null || !mounted) return null;
      }
      final bytes = await File(path).readAsBytes();
      final cleanName = f.name.replaceFirst(
        RegExp(r'\.(pdf|docx)$', caseSensitive: false),
        '',
      );
      return (bytes, cleanName, '');
    }
    final doc = await _pickAppDocument();
    if (doc == null) return null;
    return (await doc.pdf.readAsBytes(), doc.name, doc.folder);
  }

  /// Asks JPG or PNG, then saves the document's pages as pictures.
  Future<void> _exportDocAsImages(ScanDoc d) async {
    final chosenFmt = await showGlassSheet<ExportFormat>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: SfIcon('gallery', color: AppTokens.of(ctx).primary),
              title: Text(t('toJpg')),
              onTap: () => Navigator.pop(ctx, ExportFormat.jpg),
            ),
            ListTile(
              leading: SfIcon('d2img', color: AppTokens.of(ctx).primary),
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
  }

  /// The sheet for a Convert tile: Camera, Gallery (Photos on iPhone), Files, My Files and, except for To Text, Type text.
  Future<_ConvSource?> _askConvertSource(String key) {
    final title = t(switch (key) { 'to_pdf' => 'toPdf', 'to_word' => 'toWord', 'to_image' => 'toImage', 'to_excel' => 'toExcel', 'to_ppt' => 'toPpt', _ => 'toText' });
    final filesSub = t(switch (key) {
      'to_pdf' => 'convFilesToPdf',
      'to_word' => 'convFilesToWord',
      'to_image' => 'convFilesToImage',
      'to_excel' || 'to_ppt' => 'convFilesToOffice',
      _ => 'convFilesToText',
    });
    return showGlassSheet<_ConvSource>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            NSheetTitle(title),
            // To Image starts from a document, so a camera or gallery picture is not offered.
            if (key != 'to_image') ...[
              NSheetRow(
                sf: 'camera',
                hue: NHue.blue,
                title: t('camera'),
                subtitle: t('addCamSub'),
                onTap: () => Navigator.pop(ctx, _ConvSource.camera),
              ),
              NSheetRow(
                sf: 'gallery',
                hue: NHue.pink,
                title: Platform.isIOS ? t('photos') : t('galleryWord'),
                subtitle: Platform.isIOS ? t('addPhotosSub') : t('addGallerySub'),
                onTap: () => Navigator.pop(ctx, _ConvSource.gallery),
              ),
            ],
            NSheetRow(
              sf: 'files',
              hue: NHue.green,
              title: t('filesWord'),
              subtitle: filesSub,
              onTap: () => Navigator.pop(ctx, _ConvSource.files),
            ),
            NSheetRow(
              sf: 'imp',
              hue: NHue.violet,
              title: t('myFiles'),
              subtitle: t('docMyFilesSub'),
              onTap: () => Navigator.pop(ctx, _ConvSource.myFiles),
            ),
            if (key != 'to_text' && key != 'to_excel' && key != 'to_ppt')
              NSheetRow(
                sf: 'etext',
                hue: NHue.yellow,
                title: t('typeText'),
                subtitle: t('typeTextSub'),
                onTap: () => Navigator.pop(ctx, _ConvSource.text),
              ),
          ],
        ),
      ),
    );
  }

  /// Runs a Convert tile ('to_pdf', 'to_word', 'to_image', 'to_text', 'to_excel', 'to_ppt') from the one source sheet.
  Future<void> _runConvert(String key) async {
    final src = await _askConvertSource(key);
    if (src == null || !mounted) return;
    switch (src) {
      case _ConvSource.text:
        switch (key) {
          case 'to_pdf':
            await convertTextToPdf(context, folder: _folder);
            if (mounted) _refresh();
          case 'to_word':
            await convertTextToDocx(context);
          case 'to_image':
            await convertTextToImages(context);
        }
      case _ConvSource.files:
        await _convertFromFile(key);
      case _ConvSource.camera:
      case _ConvSource.gallery:
        final camera = src == _ConvSource.camera;
        if (key == 'to_pdf') {
          await (camera ? _takePhoto() : _fromGallery());
          return;
        }
        final doc = await _newDocFrom(camera ? _takePhoto : _fromGallery);
        if (doc == null || !mounted) return;
        await _convertDoc(key, doc);
      case _ConvSource.myFiles:
        final doc = await _pickAppDocument();
        if (doc == null || !mounted) return;
        await _convertDoc(key, doc);
    }
  }

  /// Converts a document that is already in ScanFam. A scan or a PDF to PDF just saves a PDF copy.
  Future<void> _convertDoc(String key, ScanDoc doc) async {
    if (!await _allowed(doc, 'Convert ${doc.name}') || !mounted) return;
    switch (key) {
      case 'to_pdf':
        try {
          await exportDialog(context, doc, format: ExportFormat.pdf);
        } catch (e) {
          if (mounted) _msg('Could not export: $e');
        }
      case 'to_word':
        await convertPdfToDocx(context, () async => (await doc.pdf.readAsBytes(), doc.name, doc.folder));
      case 'to_image':
        await _exportDocAsImages(doc);
      case 'to_excel':
      case 'to_ppt':
        await convertPdfToOffice(context, () async => (await doc.pdf.readAsBytes(), doc.name, doc.folder), excel: key == 'to_excel');
      case 'to_text':
        await Navigator.push(context, MaterialPageRoute(builder: (_) => OcrScreen(doc: doc)));
        if (mounted) _refresh();
    }
  }

  /// One file from the phone. What happens depends on its type and on the Convert tile.
  Future<void> _convertFromFile(String key) async {
    final picked = await FilePicker.pickFiles(type: FileType.any);
    if (picked.isEmpty || !mounted) return;
    final f = picked.first;
    final path = f.path;
    if (path == null) {
      _msg('Could not read ${f.name}');
      return;
    }
    final ext = RegExp(r'\.([A-Za-z0-9]+)$').firstMatch(path)?.group(1)?.toLowerCase() ?? '';
    final isPicture = ext == 'jpg' || ext == 'jpeg' || ext == 'png';
    final isPdf = ext == 'pdf';
    final isWord = ext == 'docx';
    final isText = ext == 'txt';
    final ok = switch (key) {
      'to_pdf' => isPicture || isPdf || isWord || isText,
      'to_word' => isPicture || isPdf || isText,
      'to_image' => isPicture || isPdf || isWord || isText,
      'to_excel' || 'to_ppt' => isPicture || isPdf,
      _ => isPicture || isPdf || isWord,
    };
    if (!ok) {
      _msg(switch (key) {
        'to_pdf' => 'Pick a picture, Word or text file',
        'to_word' => 'Pick a PDF, picture or text file',
        'to_image' => 'Pick a PDF, Word or text file',
        'to_excel' || 'to_ppt' => 'Pick a PDF or picture file',
        _ => 'Pick a PDF, picture or Word file',
      });
      return;
    }
    if (isText) {
      final text = (await File(path).readAsString()).trim();
      if (text.isEmpty) {
        _msg('This text file is empty');
        return;
      }
      if (!mounted) return;
      switch (key) {
        case 'to_pdf':
          await convertTextToPdf(context, folder: _folder, givenText: text);
          if (mounted) _refresh();
        case 'to_word':
          await convertTextToDocx(context, givenText: text);
        case 'to_image':
          await convertTextToImages(context, givenText: text);
      }
      return;
    }
    if (isWord) {
      switch (key) {
        case 'to_pdf':
          await convertDocxToPdf(context, folder: _folder, docxPath: path);
          if (mounted) _refresh();
        case 'to_image':
          await convertDocxToImages(context, docxPath: path);
        case 'to_text':
          await convertDocxToText(context, docxPath: path);
      }
      return;
    }
    // A PDF or a picture becomes a document in My Files, then the tile runs on it.
    final doc = await _importPickedDoc(f);
    if (doc == null || !mounted) return;
    _refresh();
    if (key == 'to_pdf') {
      await Navigator.push(context, MaterialPageRoute(builder: (_) => PdfSuccessScreen(doc: doc)));
      return;
    }
    await _convertDoc(key, doc);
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
        final idSrc = await _askSource();
        if (idSrc == null || !mounted) return;
        if (idSrc == _PicSource.camera) {
          await _takePhoto(initialMode: CameraMode.idCard, locked: true);
        } else {
          await _idCardFromPictures(idSrc);
        }
      case 'import_photos':
      case 'images_to_pdf':
        _openPhotosSheet();
      case 'open_file':
        await _fromFiles();
      case 'scan_qr':
      case 'qr_scan':
        final qrSrc = await _askSource();
        if (qrSrc == null || !mounted) return;
        await _openQr(qrSrc);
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
        final src = await _pickPdfSource(withCamera: false);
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
        final src = await _pickPdfSource(withCamera: false);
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
        final d = await _pickDocument(withCamera: false);
        if (d == null || !mounted) return;
        await _openEditor(doc: d);
      case 'reorder_pages':
      case 'edit_pages':
        final d = await _pickDocument(withCamera: false);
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
      case 'stamp':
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
          'stamp' => 'stamp',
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
      case 'text_to_pdf':
        await convertTextToPdf(context, folder: _folder);
        if (mounted) _refresh();
      case 'text_to_docx':
        await convertTextToDocx(context);
      case 'text_to_images':
        await convertTextToImages(context);
      case 'docx_to_text':
        await convertDocxToText(context);
      case 'pdf_to_images':
        final d = await _pickDocument(withCamera: false);
        if (d == null || !mounted) return;
        await _exportDocAsImages(d);
      case 'compress_pdf':
      case 'export_jpg':
      case 'export_png':
      case 'save_text':
      case 'protect_pdf':
      case 'lock_pdf':
        // Compress and the exports start from a document. Lock can start from a new scan.
        final d = await _pickDocument(withCamera: const {'protect_pdf', 'lock_pdf'}.contains(tool.id));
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
        final d = await _pickDocument(lockedOnly: true, withCamera: false);
        if (d == null || !mounted) return;
        if (!d.hasMask) {
          _msg('This document has no draft mask boxes.');
          return;
        }
        await exportDialog(context, d, format: ExportFormat.pdf);
      case 'unlock_pdf':
        final unlockSrc = await _askDocSource(lockedOnly: true);
        if (unlockSrc == null || !mounted) return;
        if (unlockSrc == _DocSource.camera || unlockSrc == _DocSource.gallery) {
          // Pictures are never locked, so they are saved as a normal PDF.
          final made = await _docFromSource(unlockSrc);
          if (made != null && mounted) _msg(t('photosNotLocked'));
        } else if (unlockSrc == _DocSource.device) {
          await _fromFiles();
        } else if (Store.all().any((d) => d.locked)) {
          await _selectFolder(Store.safeFolder);
          _selectTab(1);
        } else {
          _msg('No locked documents in My Files');
        }
      case 'print_pdf':
        final d = await _pickDocument(withCamera: false);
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
      if (updated.length >= maxHomeShortcuts) updated.removeLast();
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
            initialChildSize: 0.8,
            maxChildSize: 0.92,
            builder: (_, sc) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.s16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          '${t('homeShortcuts')} (${working.length}/$maxHomeShortcuts)',
                          style: AppType.section(ctx),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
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
                  Text(t('homeShortcutsSub'), style: AppType.metadata(ctx)),
                  const SizedBox(height: AppSpace.s8),
                  Expanded(
                    child: ListView(
                      controller: sc,
                      children: [
                        ReorderableListView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          buildDefaultDragHandles: false,
                          itemCount: working.length,
                          onReorderItem: (oldIndex, newIndex) {
                            setSheet(() {
                              final item = working.removeAt(oldIndex);
                              working.insert(newIndex, item);
                            });
                          },
                          itemBuilder: (_, i) {
                            final tool = findToolById(working[i]);
                            if (tool == null) {
                              return SizedBox.shrink(key: ValueKey('missing_$i'));
                            }
                            return ListTile(
                              key: ValueKey('sel_${tool.id}'),
                              leading: ReorderableDragStartListener(
                                index: i,
                                child: const Icon(Icons.drag_handle_rounded),
                              ),
                              title: Text(t(tool.titleKey)),
                              trailing: IconButton(
                                icon: const Icon(Icons.remove_circle_outline_rounded),
                                onPressed: working.length > 1
                                    ? () => setSheet(() => working.removeAt(i))
                                    : null,
                              ),
                            );
                          },
                        ),
                        const Divider(),
                        for (final tool in allTools)
                          CheckboxListTile(
                            value: working.contains(tool.id),
                            title: Text(t(tool.titleKey)),
                            subtitle: Text(
                              t(tool.subtitleKey),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            secondary: SfIcon(
                              tool.iconName,
                              color: tool.resolveColor(AppTokens.of(ctx)),
                            ),
                            onChanged: (v) {
                              setSheet(() {
                                if (v == true) {
                                  if (!working.contains(tool.id)) {
                                    if (working.length >= maxHomeShortcuts) {
                                      working.removeLast();
                                    }
                                    working.add(tool.id);
                                  }
                                } else if (working.length > 1) {
                                  working.remove(tool.id);
                                }
                              });
                            },
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: AppSpace.s12),
                    child: FilledButton(
                      onPressed: () async {
                        setState(() => _quickToolIds = List.of(working));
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
          onConvert: (key) {
            Navigator.pop(context);
            _runConvert(key);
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
    showAddSheet(
      context,
      onCamera: _takePhoto,
      onGallery: _fromGallery,
      onFiles: _fromFiles,
    );
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final isTablet = width >= 760;
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final clearance = isTablet ? AppSpace.s24 : floatingDockClearance(context) + 12;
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
        onCamera: _takePhoto,
        onGallery: _fromGallery,
        onFiles: _fromFiles,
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
        onConvert: _runConvert,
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
        backgroundColor: Colors.transparent,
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
                        onPressed: _scan,
                        tooltip: t('scan'),
                        child: const SfIcon('scan', size: 26, color: Colors.white),
                      ),
                    ),
                    destinations: [
                      for (final (tab, label) in [
                        (DockTab.home, t('home')),
                        (DockTab.files, t('myFiles')),
                        (DockTab.tools, t('tools')),
                        (DockTab.settings, t('settings')),
                      ])
                        NavigationRailDestination(
                          icon: DockTabIcon(tab, color: AppTokens.of(context).textSupporting),
                          selectedIcon: DockTabIcon(tab, color: const Color(0xFF2F5BD8), filled: true),
                          label: Text(label),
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
                        homeLabel: t('home'),
                        filesLabel: t('myFiles'),
                        toolsLabel: t('tools'),
                        settingsLabel: t('settings'),
                        addLabel: t('addPhotosOrFiles'),
                        onAdd: _openImportSheet,
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}

