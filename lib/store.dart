import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/painting.dart' show FileImage, PaintingBinding;
import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:path_provider/path_provider.dart';

import 'imaging.dart';
import 'pdf_builder.dart';

/// One saved document: a folder holding meta.json, doc.pdf and p0.jpg, p1.jpg...
class ScanDoc {
  ScanDoc(
    this.dir,
    this.name,
    this.created,
    this.pages,
    this.text,
    this.pageMeta, {
    this.locked = false,
    this.favourite = false,
    this.tags = const [],
  });

  final Directory dir;
  final String name;
  final DateTime created;
  final int pages;
  final String text;
  final bool locked; // needs the phone's fingerprint, face or PIN to open
  final bool favourite;
  final List<String> tags;
  final List<dynamic> pageMeta; // per page: filter and overlays

  String get id => dir.path.split('/').last;
  String get folder {
    final parent = dir.parent.path.split('/').last;
    return parent == 'scans' ? '' : parent;
  }

  bool get hasMask => pageMeta.any((m) =>
      ((m as Map)['overlays'] as List).any((o) => (o as Map)['mask'] == true));

  bool get hasWatermark => pageMeta.any((m) =>
      ((m as Map)['overlays'] as List).any((o) => (o as Map)['wm'] == true));

  File get pdf => File('${dir.path}/doc.pdf');
  File page(int i) => File('${dir.path}/p$i.jpg');
  File get thumb => page(0);

  /// Size of doc.pdf in bytes, or null if not yet readable.
  int? get pdfSizeBytes {
    try {
      return pdf.existsSync() ? pdf.lengthSync() : null;
    } catch (_) {
      return null;
    }
  }
}

/// One page as saved: the flattened picture plus what is needed to edit it again.
class PageSave {
  PageSave(this.finalJpg,
      {Uint8List? base, this.filter = PageFilter.original, List<PageOverlay>? overlays})
      : base = base ?? finalJpg,
        overlays = overlays ?? [];

  final Uint8List finalJpg; // what the PDF shows
  final Uint8List base; // rotated, no filter, no overlays
  final PageFilter filter;
  final List<PageOverlay> overlays;
}

class Store {
  static late Directory root;

  /// Folder that needs fingerprint, face or PIN to open. Kept out of search and Recent.
  static const safeFolder = 'Safe';

  static const _stagingPrefix = '.staging_';
  static const _backupPrefix = '.backup_';

  static bool _isInternalDir(Directory d) {
    final name = d.path.split('/').last;
    return name.startsWith(_stagingPrefix) || name.startsWith(_backupPrefix);
  }

  static Future<void> init() async {
    final base = await getApplicationDocumentsDirectory();
    await initAt(Directory('${base.path}/scans'));
  }

  /// Initializes storage at a specific [rootDir]. Useful for isolated tests.
  static Future<void> initAt(Directory rootDir) async {
    root = rootDir;
    await root.create(recursive: true);
    await Directory('${root.path}/$safeFolder').create();
    _cleanupStaleStaging();
  }

  static void _cleanupStaleStaging() {
    if (!root.existsSync()) return;
    for (final entry in root.listSync(recursive: true).whereType<Directory>()) {
      final name = entry.path.split('/').last;
      if (name.startsWith(_stagingPrefix)) {
        try {
          entry.deleteSync(recursive: true);
        } catch (_) {}
      }
    }
  }

  static Directory _folderDir(String folder) =>
      folder.isEmpty ? root : Directory('${root.path}/$folder');

  static List<String> folders() => root
      .listSync()
      .whereType<Directory>()
      .where((d) => !_isInternalDir(d) && !File('${d.path}/meta.json').existsSync())
      .map((d) => d.path.split('/').last)
      .toList()
    ..sort();

  static Future<void> createFolder(String name) =>
      Directory('${root.path}/$name').create();

  static ScanDoc? _read(Directory d) {
    if (_isInternalDir(d)) return null;
    final meta = File('${d.path}/meta.json');
    if (!meta.existsSync()) return null;
    final m = jsonDecode(meta.readAsStringSync()) as Map<String, dynamic>;
    final rawTags = m['tags'];
    final tags = rawTags is List ? [for (final t in rawTags) t.toString()] : const <String>[];
    return ScanDoc(
      d,
      m['name'] as String,
      DateTime.parse(m['created'] as String),
      m['pages'] as int,
      m['text'] as String,
      (m['pageMeta'] as List?) ?? const [],
      locked: m['locked'] == true,
      favourite: m['favourite'] == true,
      tags: tags,
    );
  }

  static List<ScanDoc> list(String folder) {
    final dir = _folderDir(folder);
    if (!dir.existsSync()) return [];
    return dir
        .listSync()
        .whereType<Directory>()
        .where((d) => !_isInternalDir(d))
        .map(_read)
        .whereType<ScanDoc>()
        .toList()
      ..sort((a, b) => b.created.compareTo(a.created));
  }

  static List<ScanDoc> all() => [
        ...list(''),
        for (final f in folders().where((f) => f != safeFolder)) ...list(f),
      ];

  /// Incremented on every save, delete, rename, favourite, tag, or move so
  /// Home and My Files stay synchronized immediately without tab switching.
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);

  /// Writes pages, builds the PDF (with a hidden text layer when [ocr] given)
  /// into a sibling staging directory, verifies the output, and swaps atomically
  /// with rollback on failure. Pass [existing] to overwrite it.
  static Future<ScanDoc> save({
    ScanDoc? existing,
    required String name,
    required String folder,
    required List<PageSave> pages,
    List<OcrPage>? ocr,
    String text = '',
    PdfPageSizeMode pageSize = PdfPageSizeMode.fit,
    PdfMarginMode marginMode = PdfMarginMode.none,
    String? password,
  }) async {
    final id = existing?.id ?? DateTime.now().microsecondsSinceEpoch.toString();
    final parentDir = _folderDir(folder);
    await parentDir.create(recursive: true);
    final targetDir = Directory('${parentDir.path}/$id');
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final stagingDir = Directory('${parentDir.path}/$_stagingPrefix${id}_$stamp');
    await stagingDir.create(recursive: true);

    try {
      final pageMeta = <Map<String, dynamic>>[];
      for (var i = 0; i < pages.length; i++) {
        final p = pages[i];
        await File('${stagingDir.path}/p$i.jpg').writeAsBytes(p.finalJpg, flush: true);
        final editable = !identical(p.base, p.finalJpg);
        if (editable) {
          await File('${stagingDir.path}/b$i.jpg').writeAsBytes(p.base, flush: true);
        }
        final ov = <Map<String, dynamic>>[];
        for (var k = 0; k < p.overlays.length; k++) {
          final o = p.overlays[k];
          await File('${stagingDir.path}/o${i}_$k.png').writeAsBytes(o.png, flush: true);
          ov.add({
            'file': 'o${i}_$k.png',
            'fx': o.fx,
            'fy': o.fy,
            'fw': o.fw,
            'a': o.aspect,
            'mask': o.mask,
            'wm': o.watermark,
          });
        }
        pageMeta.add({'base': editable, 'filter': p.filter.name, 'overlays': ov});
      }

      final pdfBytes = await buildPdf(
        [for (final p in pages) p.finalJpg],
        ocr: ocr,
        password: password,
        pageSize: pageSize,
        marginMode: marginMode,
      );
      final stagedPdf = File('${stagingDir.path}/doc.pdf');
      await stagedPdf.writeAsBytes(pdfBytes, flush: true);
      if (!stagedPdf.existsSync() || stagedPdf.lengthSync() == 0) {
        throw StateError('Staged PDF verification failed');
      }

      if (ocr != null) {
        await File('${stagingDir.path}/ocr.json')
            .writeAsString(jsonEncode([for (final o in ocr) o.toJson()]), flush: true);
      }

      final created = existing?.created ?? DateTime.now();
      final stagedMeta = File('${stagingDir.path}/meta.json');
      await stagedMeta.writeAsString(
        jsonEncode({
          'name': name,
          'created': created.toIso8601String(),
          'pages': pages.length,
          'text': text,
          'pageMeta': pageMeta,
          'locked': existing?.locked ?? false,
          'favourite': existing?.favourite ?? false,
          'tags': existing?.tags ?? const <String>[],
        }),
        flush: true,
      );

      // Swap staged directory into targetDir with backup/rollback.
      Directory? backupDir;
      if (targetDir.existsSync()) {
        backupDir = Directory('${parentDir.path}/$_backupPrefix${id}_$stamp');
        await targetDir.rename(backupDir.path);
      }
      try {
        await stagingDir.rename(targetDir.path);
      } catch (e) {
        if (backupDir != null && backupDir.existsSync() && !targetDir.existsSync()) {
          await backupDir.rename(targetDir.path);
        }
        rethrow;
      }

      if (backupDir != null && backupDir.existsSync()) {
        await backupDir.delete(recursive: true);
      }
      if (existing != null && existing.dir.path != targetDir.path && existing.dir.existsSync()) {
        await existing.dir.delete(recursive: true);
      }

      final saved = _read(targetDir)!;
      try {
        PaintingBinding.instance.imageCache.evict(FileImage(saved.thumb));
      } catch (_) {}
      revision.value++;
      return saved;
    } catch (e) {
      if (stagingDir.existsSync()) {
        try {
          await stagingDir.delete(recursive: true);
        } catch (_) {}
      }
      rethrow;
    }
  }

  /// Pages of a saved document with everything needed to keep editing them.
  static List<PageSave> loadPages(ScanDoc d) {
    return [
      for (var i = 0; i < d.pages; i++)
        () {
          final fin = d.page(i).readAsBytesSync();
          final m = i < d.pageMeta.length ? d.pageMeta[i] as Map<String, dynamic> : null;
          if (m == null || m['base'] != true) return PageSave(fin);
          return PageSave(fin,
              base: File('${d.dir.path}/b$i.jpg').readAsBytesSync(),
              filter: PageFilter.values.byName(m['filter'] as String),
              overlays: [
                for (final o in m['overlays'] as List)
                  PageOverlay(
                      File('${d.dir.path}/${(o as Map)['file']}').readAsBytesSync(),
                      (o['fx'] as num).toDouble(),
                      (o['fy'] as num).toDouble(),
                      (o['fw'] as num).toDouble(),
                      (o['a'] as num).toDouble(),
                      mask: o['mask'] == true,
                      watermark: o['wm'] == true)
              ]);
        }()
    ];
  }

  /// The page as shown to others. Unmasked leaves out the black mask boxes; [watermark] false leaves out watermarks.
  static Future<Uint8List> renderPage(PageSave p,
      {required bool masked, bool watermark = true}) async {
    final keep = p.overlays.where((o) => (masked || !o.mask) && (watermark || !o.watermark)).toList();
    // Nothing is left out, so the saved page is already exactly what is wanted.
    if (keep.length == p.overlays.length) return p.finalJpg;
    if (identical(p.base, p.finalJpg)) return p.finalJpg;
    return bakeOverlays(await applyFilter(p.base, p.filter), keep);
  }

  /// Recognised text of each page, or null when the document was saved without OCR.
  static List<OcrPage>? loadOcr(ScanDoc d) {
    final f = File('${d.dir.path}/ocr.json');
    if (!f.existsSync()) return null;
    return [
      for (final j in jsonDecode(f.readAsStringSync()) as List)
        OcrPage.fromJson(j as Map<String, dynamic>)
    ];
  }

  static Future<void> delete(ScanDoc d) async {
    await d.dir.delete(recursive: true);
    revision.value++;
  }

  static Future<void> rename(ScanDoc d, String name) async {
    final meta = File('${d.dir.path}/meta.json');
    final m = jsonDecode(await meta.readAsString()) as Map<String, dynamic>;
    m['name'] = name;
    await meta.writeAsString(jsonEncode(m));
    revision.value++;
  }

  static Future<void> setLocked(ScanDoc d, bool locked) async {
    final meta = File('${d.dir.path}/meta.json');
    final m = jsonDecode(await meta.readAsString()) as Map<String, dynamic>;
    m['locked'] = locked;
    await meta.writeAsString(jsonEncode(m));
    revision.value++;
  }

  static Future<void> setFavourite(ScanDoc d, bool favourite) async {
    final meta = File('${d.dir.path}/meta.json');
    final m = jsonDecode(await meta.readAsString()) as Map<String, dynamic>;
    m['favourite'] = favourite;
    await meta.writeAsString(jsonEncode(m));
    revision.value++;
  }

  static Future<void> setTags(ScanDoc d, List<String> tags) async {
    final meta = File('${d.dir.path}/meta.json');
    final m = jsonDecode(await meta.readAsString()) as Map<String, dynamic>;
    m['tags'] = tags;
    await meta.writeAsString(jsonEncode(m));
    revision.value++;
  }

  static Future<void> move(ScanDoc d, String folder) async {
    final target = Directory('${_folderDir(folder).path}/${d.id}');
    await target.parent.create(recursive: true);
    await d.dir.rename(target.path);
    revision.value++;
  }
}
