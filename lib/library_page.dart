import 'dart:typed_data';

import 'package:cunning_document_scanner/cunning_document_scanner.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'edit_page.dart';
import 'imaging.dart';
import 'lock.dart';
import 'pdf_builder.dart';
import 'pickers.dart';
import 'qr_page.dart';
import 'export_dialog.dart';
import 'ink_page.dart';
import 'math_page.dart';
import 'store.dart';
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

  @override
  void initState() {
    super.initState();
    _refresh();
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

  Future<void> _openEditor({ScanDoc? doc, List<Uint8List> pages = const []}) async {
    await Navigator.push(context,
        MaterialPageRoute(builder: (_) => EditPage(doc: doc, initial: pages, folder: _folder)));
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
      await _openEditor(pages: await _normalizeAll(r.images));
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
          title: const Text('Back side'),
          content: const Text('Scan the back of the card too? Both sides go on one page.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Front only')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Scan back')),
          ],
        ),
      );
      final back = both == true ? await _scanOne() : null;
      await _openEditor(pages: [await composeIdCard(front, back)]);
    } catch (e) {
      _msg('ID card scan failed: $e');
    }
  }

  /// The phone's own camera photo, untouched: no crop, no resize, no extra compression.
  Future<void> _takePhoto() async {
    final f = await ImagePicker().pickImage(source: ImageSource.camera);
    if (f == null) return;
    await _openEditor(pages: await _normalizeAll([f.path]));
  }

  Future<void> _fromGallery() async {
    final f = await ImagePicker().pickMultiImage();
    if (f.isEmpty) return;
    await _openEditor(pages: await _normalizeAll(f.map((x) => x.path).toList()));
  }

  Future<void> _fromFiles() async {
    try {
      final pages = await pickFilesAsPages(context);
      if (pages.isEmpty) return;
      await _openEditor(pages: pages);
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
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, c.text.trim()), child: const Text('OK')),
        ],
      ),
    );
    c.dispose();
    return (v == null || v.isEmpty) ? null : v;
  }

  Future<void> _newFolder() async {
    final n = await _ask('New folder');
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
      case 'share':
        try {
          await exportDialog(context, d);
        } catch (e) {
          _msg('Could not share: $e');
        }
      case 'rename':
        final n = await _ask('Rename', initial: d.name);
        if (n != null) await Store.rename(d, n);
      case 'move':
        final target = await showDialog<String>(
          context: context,
          builder: (_) => SimpleDialog(title: const Text('Move to'), children: [
            SimpleDialogOption(onPressed: () => Navigator.pop(context, ''), child: const Text('Main list')),
            for (final f in Store.folders())
              SimpleDialogOption(onPressed: () => Navigator.pop(context, f), child: Text(f)),
          ]),
        );
        if (target != null && target != d.folder) await Store.move(d, target);
      case 'delete':
        final ok = await showDialog<bool>(
          context: context,
          builder: (_) => AlertDialog(
            title: Text('Delete "${d.name}"?'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
              FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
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
        title: Text(selecting ? '${_picked.length} selected' : appTitle),
        leading: selecting
            ? IconButton(icon: const Icon(Icons.close), onPressed: () => setState(_picked.clear))
            : null,
        actions: [
          if (selecting)
            IconButton(
              tooltip: 'Merge into one document',
              icon: const Icon(Icons.merge_type),
              onPressed: _picked.length > 1 ? _merge : null,
            )
          else ...[
            IconButton(tooltip: 'New folder', icon: const Icon(Icons.create_new_folder), onPressed: _newFolder),
            const AppLockSwitch(),
          ],
        ],
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: TextField(
            decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search), hintText: 'Search names and scanned text'),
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
                    label: Text(f.isEmpty ? 'All scans' : f),
                    selected: _folder == f,
                    onSelected: (_) {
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
              ? const Center(child: Text('Nothing here yet. Tap + to scan or import.'))
              : ListView.builder(
                  itemCount: _docs.length,
                  itemBuilder: (_, i) {
                    final d = _docs[i];
                    final on = _picked.contains(d.id);
                    return ListTile(
                      selected: on,
                      leading: d.locked
                          ? const SizedBox(width: 48, height: 56, child: Icon(Icons.lock))
                          : Image.file(d.thumb, width: 48, height: 56, fit: BoxFit.cover, cacheWidth: 120),
                      title: Text(d.name),
                      subtitle: Text('${d.pages} page${d.pages == 1 ? '' : 's'}  ${d.created.toString().substring(0, 16)}'),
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
                                const PopupMenuItem(value: 'edit', child: Text('Edit pages')),
                                const PopupMenuItem(value: 'share', child: Text('Share or export')),
                                PopupMenuItem(value: 'lock', child: Text(d.locked ? 'Remove lock' : 'Lock in app')),
                                const PopupMenuItem(value: 'rename', child: Text('Rename')),
                                const PopupMenuItem(value: 'move', child: Text('Move to folder')),
                                const PopupMenuItem(value: 'delete', child: Text('Delete')),
                              ],
                            ),
                    );
                  },
                ),
        ),
      ]),
      floatingActionButton: PopupMenuButton<VoidCallback>(
        onSelected: (f) => f(),
        itemBuilder: (_) => [
          PopupMenuItem(value: _scan, child: const Text('Scan document')),
          PopupMenuItem(value: _takePhoto, child: const Text('Take photo (full quality)')),
          PopupMenuItem(value: _scanIdCard, child: const Text('Scan ID card (both sides)')),
          PopupMenuItem(
              value: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const QrPage())),
              child: const Text('QR / barcode reader')),
          PopupMenuItem(
              value: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const InkPage())),
              child: const Text('Handwriting to text')),
          PopupMenuItem(
              value: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MathPage())),
              child: const Text('Math solver')),
          PopupMenuItem(value: _fromGallery, child: const Text('Import from gallery')),
          PopupMenuItem(value: _fromFiles, child: const Text('Import images or PDF from Drive / Files')),
        ],
        child: const FloatingActionButton.extended(
          onPressed: null,
          icon: Icon(Icons.add),
          label: Text('Add'),
        ),
      ),
    );
  }
}
