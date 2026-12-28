import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/painting.dart' show FileImage, PaintingBinding;
import 'package:flutter/foundation.dart' show ValueNotifier, debugPrint, kDebugMode;
import 'package:path_provider/path_provider.dart';

import 'imaging.dart';
import 'pdf_builder.dart';
import 'security/safe_vault.dart';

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
    this.sourceKind = 'scan',
    this.ext,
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
  final String sourceKind; // 'scan' | 'pdf' | 'file'
  final String? ext; // file kind only: docx, txt, jpg, zip

  bool get isPdfBacked => sourceKind == 'pdf';
  bool get isFile => sourceKind == 'file';
  File get file => File('${dir.path}/file.$ext');

  String get id => dir.path.split('/').last;
  String get folder {
    final parent = dir.parent.path.split('/').last;
    return parent == 'scans' ? '' : parent;
  }

  bool get hasMask => pageMeta.any(
    (m) =>
        ((m as Map)['overlays'] as List).any((o) => (o as Map)['mask'] == true),
  );

  bool get hasWatermark => pageMeta.any(
    (m) =>
        ((m as Map)['overlays'] as List).any((o) => (o as Map)['wm'] == true),
  );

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
  PageSave(
    this.finalJpg, {
    Uint8List? base,
    this.filter = PageFilter.original,
    List<PageOverlay>? overlays,
  }) : base = base ?? finalJpg,
       overlays = overlays ?? [];

  final Uint8List finalJpg; // what the PDF shows
  final Uint8List base; // rotated, no filter, no overlays
  final PageFilter filter;
  final List<PageOverlay> overlays;
}

/// One PDF part for atomic batch publication (e.g. Split PDF).
class BatchPdfItem {
  const BatchPdfItem({
    required this.name,
    required this.pdfBytes,
    this.thumbs = const [],
    this.text = '',
    this.pageCount,
  });

  final String name;
  final Uint8List pdfBytes;
  final List<Uint8List> thumbs;
  final String text;
  final int? pageCount;
}

class Store {
  static late Directory root;

  /// Folder that needs fingerprint, face or PIN to open. Kept out of search and Recent.
  static const safeFolder = 'Safe';

  static const _stagingPrefix = '.staging_';
  static const _backupPrefix = '.backup_';
  static const _batchManifestPrefix = '.batch_manifest_';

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

  /// Staging folders and batch records are only ever created directly in the
  /// library root or in one of its folders, so only those two levels are listed.
  /// Walking every page file of every document made each start slower as the
  /// library grew.
  static List<FileSystemEntity> _publishEntries() {
    final top = root.listSync();
    return [
      ...top,
      for (final d in top.whereType<Directory>())
        if (!_isInternalDir(d) && !File('${d.path}/meta.json').existsSync()) ...d.listSync(),
    ];
  }

  static void _cleanupStaleStaging() {
    if (!root.existsSync()) return;
    _recoverBatchManifests();
    for (final entry in _publishEntries().whereType<Directory>()) {
      final name = entry.path.split('/').last;
      if (name.startsWith(_stagingPrefix)) {
        try {
          entry.deleteSync(recursive: true);
        } catch (_) {}
      }
    }
  }

  /// Recovers or cleans up any interrupted batch publish operations using
  /// their durable `.batch_manifest_*.json` records. Only files created by
  /// that batch operation are touched.
  static void recoverInterruptedBatches() => _recoverBatchManifests();

  static void _recoverBatchManifests() {
    if (!root.existsSync()) return;
    for (final f in _publishEntries().whereType<File>()) {
      final fname = f.path.split('/').last;
      if (!fname.startsWith(_batchManifestPrefix) || !fname.endsWith('.json')) {
        continue;
      }
      try {
        final data = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
        final committed = data['committed'] == true;
        final entries = (data['entries'] as List?) ?? const [];
        if (!committed) {
          // Interrupted before commit: delete any targets already renamed by
          // this batch (if any) and all staging dirs created by it.
          for (final e in entries) {
            final map = e as Map<String, dynamic>;
            final staging = Directory(map['staging'] as String);
            if (staging.existsSync()) {
              try {
                staging.deleteSync(recursive: true);
              } catch (_) {}
            }
          }
        } else {
          // Committed: finish moving any unmoved staging dirs, or clean stale staging.
          for (final e in entries) {
            final map = e as Map<String, dynamic>;
            final staging = Directory(map['staging'] as String);
            final target = Directory(map['target'] as String);
            if (staging.existsSync() && !target.existsSync()) {
              try {
                staging.renameSync(target.path);
              } catch (_) {}
            } else if (staging.existsSync()) {
              try {
                staging.deleteSync(recursive: true);
              } catch (_) {}
            }
          }
        }
        if (f.existsSync()) f.deleteSync();
      } catch (_) {
        try {
          if (f.existsSync()) f.deleteSync();
        } catch (_) {}
      }
    }
  }

  static Directory _folderDir(String folder) =>
      folder.isEmpty ? root : Directory('${root.path}/$folder');

  static List<String> folders() =>
      root
          .listSync()
          .whereType<Directory>()
          .where(
            (d) =>
                !_isInternalDir(d) && !File('${d.path}/meta.json').existsSync(),
          )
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
    final tags = rawTags is List
        ? [for (final t in rawTags) t.toString()]
        : const <String>[];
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
      sourceKind: (m['sourceKind'] as String?) ?? 'scan',
      ext: m['ext'] as String?,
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
    PdfPageSizeMode? pageSize,
    PdfMarginMode? marginMode,
    String? password,
    Uint8List? rawPdfBytes,
    String? sourceKind,
  }) async {
    final id = existing?.id ?? DateTime.now().microsecondsSinceEpoch.toString();
    final parentDir = _folderDir(folder);
    await parentDir.create(recursive: true);
    final targetDir = Directory('${parentDir.path}/$id');
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final stagingDir = Directory(
      '${parentDir.path}/$_stagingPrefix${id}_$stamp',
    );
    await stagingDir.create(recursive: true);

    try {
      final pageMeta = <Map<String, dynamic>>[];
      for (var i = 0; i < pages.length; i++) {
        final p = pages[i];
        if (p.finalJpg.isNotEmpty) {
          await File('${stagingDir.path}/p$i.jpg')
              .writeAsBytes(p.finalJpg, flush: true);
        }
        final editable = p.base.isNotEmpty && !identical(p.base, p.finalJpg);
        if (editable) {
          await File('${stagingDir.path}/b$i.jpg')
              .writeAsBytes(p.base, flush: true);
        }
        final ov = <Map<String, dynamic>>[];
        for (var k = 0; k < p.overlays.length; k++) {
          final o = p.overlays[k];
          await File('${stagingDir.path}/o${i}_$k.png')
              .writeAsBytes(o.png, flush: true);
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
        pageMeta.add({
          'base': editable,
          'filter': p.filter.name,
          'overlays': ov,
        });
      }

      final pdfBytes =
          rawPdfBytes ??
          await buildPdf(
            [for (final p in pages) p.finalJpg],
            ocr: ocr,
            password: password,
            pageSize: pageSize ?? defaultPageSize.value,
            marginMode: marginMode ?? defaultMargin.value,
          );
      final stagedPdf = File('${stagingDir.path}/doc.pdf');
      await stagedPdf.writeAsBytes(pdfBytes, flush: true);
      if (!stagedPdf.existsSync() || stagedPdf.lengthSync() == 0) {
        throw StateError('Staged PDF verification failed');
      }

      if (ocr != null) {
        await File('${stagingDir.path}/ocr.json').writeAsString(
          jsonEncode([for (final o in ocr) o.toJson()]),
          flush: true,
        );
      }

      final created = existing?.created ?? DateTime.now();
      final effectiveKind =
          sourceKind ??
          (rawPdfBytes != null ? 'pdf' : (existing?.sourceKind ?? 'scan'));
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
          'sourceKind': effectiveKind,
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
        if (backupDir != null &&
            backupDir.existsSync() &&
            !targetDir.existsSync()) {
          await backupDir.rename(targetDir.path);
        }
        rethrow;
      }

      if (backupDir != null && backupDir.existsSync()) {
        await backupDir.delete(recursive: true);
      }
      if (existing != null &&
          existing.dir.path != targetDir.path &&
          existing.dir.existsSync()) {
        await existing.dir.delete(recursive: true);
      }

      final saved = _read(targetDir)!;
      freshIds.add(id);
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

  /// Atomically stages and publishes a batch of PDF-backed documents (such as
  /// Split PDF parts) using a durable manifest. On any failure or interruption,
  /// zero partial documents are exposed and only files created by this batch
  /// are cleaned up.
  static Future<List<ScanDoc>> saveBatchPdfCopies({
    required String folder,
    required List<BatchPdfItem> items,
    Future<void> Function(int index, File stagedPdf)? onStageItem,
  }) async {
    if (items.isEmpty) return const [];
    final parentDir = _folderDir(folder);
    await parentDir.create(recursive: true);

    final existingNames = list(folder).map((d) => d.name.toLowerCase()).toSet();
    final batchStamp = DateTime.now().microsecondsSinceEpoch;
    final manifestFile = File(
      '${parentDir.path}/$_batchManifestPrefix$batchStamp.json',
    );

    final stagingDirs = <Directory>[];
    final targetDirs = <Directory>[];
    final manifestEntries = <Map<String, String>>[];

    try {
      for (var i = 0; i < items.length; i++) {
        final item = items[i];
        var candidate = item.name.trim().isEmpty
            ? 'Document'
            : item.name.trim();
        if (existingNames.contains(candidate.toLowerCase())) {
          var suffix = 2;
          while (existingNames.contains('$candidate ($suffix)'.toLowerCase())) {
            suffix++;
          }
          candidate = '$candidate ($suffix)';
        }
        existingNames.add(candidate.toLowerCase());

        final id = '${batchStamp}_$i';
        final stagingDir = Directory(
          '${parentDir.path}/$_stagingPrefix${id}_stage',
        );
        final targetDir = Directory('${parentDir.path}/$id');
        await stagingDir.create(recursive: true);
        stagingDirs.add(stagingDir);
        targetDirs.add(targetDir);
        manifestEntries.add({
          'staging': stagingDir.path,
          'target': targetDir.path,
        });

        final stagedPdf = File('${stagingDir.path}/doc.pdf');
        await stagedPdf.writeAsBytes(item.pdfBytes, flush: true);
        if (onStageItem != null) {
          await onStageItem(i, stagedPdf);
        }
        if (!stagedPdf.existsSync() || stagedPdf.lengthSync() == 0) {
          throw StateError(
            'Staged batch PDF verification failed for part ${i + 1}',
          );
        }

        final count = item.pageCount ?? item.thumbs.length;
        final pageMeta = <Map<String, dynamic>>[];
        for (var p = 0; p < count; p++) {
          if (p < item.thumbs.length && item.thumbs[p].isNotEmpty) {
            await File('${stagingDir.path}/p$p.jpg')
                .writeAsBytes(item.thumbs[p], flush: true);
          }
          pageMeta.add({
            'base': false,
            'filter': PageFilter.original.name,
            'overlays': const [],
          });
        }

        await File('${stagingDir.path}/meta.json').writeAsString(
          jsonEncode({
            'name': candidate,
            'created': DateTime.fromMicrosecondsSinceEpoch(batchStamp + i)
                .toIso8601String(),
            'pages': count,
            'text': item.text,
            'pageMeta': pageMeta,
            'locked': false,
            'favourite': false,
            'tags': const <String>[],
            'sourceKind': 'pdf',
          }),
          flush: true,
        );
      }

      // Persist manifest uncommitted first, then mark committed once all parts staged.
      await manifestFile.writeAsString(
        jsonEncode({'committed': false, 'entries': manifestEntries}),
        flush: true,
      );
      await manifestFile.writeAsString(
        jsonEncode({'committed': true, 'entries': manifestEntries}),
        flush: true,
      );

      final moved = <int>[];
      try {
        for (var i = 0; i < stagingDirs.length; i++) {
          await stagingDirs[i].rename(targetDirs[i].path);
          moved.add(i);
        }
      } catch (e) {
        for (final idx in moved.reversed) {
          if (targetDirs[idx].existsSync() && !stagingDirs[idx].existsSync()) {
            try {
              await targetDirs[idx].rename(stagingDirs[idx].path);
            } catch (_) {}
          }
        }
        rethrow;
      }

      if (manifestFile.existsSync()) {
        await manifestFile.delete();
      }

      final docs = <ScanDoc>[];
      for (final target in targetDirs) {
        final doc = _read(target);
        if (doc != null) {
          try {
            PaintingBinding.instance.imageCache.evict(FileImage(doc.thumb));
          } catch (_) {}
          docs.add(doc);
        }
      }
      revision.value++;
      return docs;
    } catch (e) {
      for (final s in stagingDirs) {
        if (s.existsSync()) {
          try {
            await s.delete(recursive: true);
          } catch (_) {}
        }
      }
      if (manifestFile.existsSync()) {
        try {
          await manifestFile.delete();
        } catch (_) {}
      }
      rethrow;
    }
  }

  /// Asynchronous version of [loadPages] that avoids synchronous disk reads on the UI isolate.
  static Future<List<PageSave>> loadPagesAsync(ScanDoc d) async {
    final result = <PageSave>[];
    for (var i = 0; i < d.pages; i++) {
      final pageFile = d.page(i);
      final fin = await pageFile.exists()
          ? await pageFile.readAsBytes()
          : Uint8List(0);
      final m = i < d.pageMeta.length
          ? d.pageMeta[i] as Map<String, dynamic>
          : null;
      if (m == null || m['base'] != true) {
        result.add(PageSave(fin));
        continue;
      }
      final baseFile = File('${d.dir.path}/b$i.jpg');
      final baseBytes = await baseFile.exists()
          ? await baseFile.readAsBytes()
          : fin;
      final overlays = <PageOverlay>[];
      for (final o in m['overlays'] as List) {
        final om = o as Map;
        overlays.add(
          PageOverlay(
            await File('${d.dir.path}/${om['file']}').readAsBytes(),
            (om['fx'] as num).toDouble(),
            (om['fy'] as num).toDouble(),
            (om['fw'] as num).toDouble(),
            (om['a'] as num).toDouble(),
            mask: om['mask'] == true,
            watermark: om['wm'] == true,
          ),
        );
      }
      result.add(
        PageSave(
          fin,
          base: baseBytes,
          filter: PageFilter.values.byName(m['filter'] as String),
          overlays: overlays,
        ),
      );
    }
    return result;
  }

  /// Pages of a saved document with everything needed to keep editing them.
  static List<PageSave> loadPages(ScanDoc d) {
    return [
      for (var i = 0; i < d.pages; i++)
        () {
          final pageFile = d.page(i);
          final fin = pageFile.existsSync()
              ? pageFile.readAsBytesSync()
              : Uint8List(0);
          final m = i < d.pageMeta.length
              ? d.pageMeta[i] as Map<String, dynamic>
              : null;
          if (m == null || m['base'] != true) return PageSave(fin);
          final baseFile = File('${d.dir.path}/b$i.jpg');
          final baseBytes = baseFile.existsSync()
              ? baseFile.readAsBytesSync()
              : fin;
          return PageSave(
            fin,
            base: baseBytes,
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
                  watermark: o['wm'] == true,
                ),
            ],
          );
        }(),
    ];
  }

  /// The page as shown to others. Unmasked leaves out the black mask boxes; [watermark] false leaves out watermarks.
  static Future<Uint8List> renderPage(
    PageSave p, {
    required bool masked,
    bool watermark = true,
  }) async {
    final keep = p.overlays
        .where((o) => (masked || !o.mask) && (watermark || !o.watermark))
        .toList();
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
        OcrPage.fromJson(j as Map<String, dynamic>),
    ];
  }

  /// Stores text read in the background. Skips a document that got text or was removed meanwhile.
  static Future<void> saveIndexedText(ScanDoc d, List<OcrPage> pages) async {
    final meta = File('${d.dir.path}/meta.json');
    if (!meta.existsSync()) return;
    final m = jsonDecode(await meta.readAsString()) as Map<String, dynamic>;
    final ocrFile = File('${d.dir.path}/ocr.json');
    if ((m['text'] as String).trim().isNotEmpty || ocrFile.existsSync()) return;
    await ocrFile.writeAsString(jsonEncode([for (final o in pages) o.toJson()]));
    m['text'] = pages.map((p) => p.text).join('\n\n');
    await meta.writeAsString(jsonEncode(m));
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

  /// Encrypts sensitive document files (`doc.pdf`, `p*.jpg`, `ocr.json`) inside
  /// [dir] transactionally via OS-backed AES-256-GCM. Never deletes originals on
  /// failure; returns the count of newly encrypted files.
  static Future<int> encryptDocContents(Directory dir) async {
    var count = 0;
    if (!dir.existsSync()) return 0;
    for (final entity in dir.listSync()) {
      if (entity is! File) continue;
      final name = entity.path.split('/').last;
      if (name == 'meta.json' || name.endsWith('.tmp')) continue;
      try {
        if (await SafeVault.encryptFileAtomically(entity)) count++;
      } catch (e) {
        if (kDebugMode) debugPrint('[VAULT] skip encrypt $name: $e');
      }
    }
    return count;
  }

  /// Restores encrypted document files inside [dir] back to plaintext after
  /// explicit user authorization.
  static Future<int> decryptDocContents(Directory dir) async {
    var count = 0;
    if (!dir.existsSync()) return 0;
    for (final entity in dir.listSync()) {
      if (entity is! File) continue;
      final name = entity.path.split('/').last;
      if (name == 'meta.json' || name.endsWith('.tmp')) continue;
      try {
        if (await SafeVault.decryptFileAtomically(entity)) count++;
      } catch (e) {
        if (kDebugMode) debugPrint('[VAULT] skip decrypt $name: $e');
      }
    }
    return count;
  }

  static Future<void> setLocked(ScanDoc d, bool locked) async {
    final meta = File('${d.dir.path}/meta.json');
    final m = jsonDecode(await meta.readAsString()) as Map<String, dynamic>;
    m['locked'] = locked;
    await meta.writeAsString(jsonEncode(m));
    if (locked) {
      await encryptDocContents(d.dir);
    } else {
      await decryptDocContents(d.dir);
    }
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

  /// Makes a copy of a document next to it, named with (copy) added.
  static Future<ScanDoc> duplicate(ScanDoc d) async {
    final id = DateTime.now().microsecondsSinceEpoch.toString();
    final target = Directory('${d.dir.parent.path}/$id');
    await target.create(recursive: true);
    await for (final e in d.dir.list()) {
      if (e is File) {
        await e.copy('${target.path}/${e.uri.pathSegments.last}');
      }
    }
    final meta = File('${target.path}/meta.json');
    final m = jsonDecode(await meta.readAsString()) as Map<String, dynamic>;
    m['name'] = '${d.name} (copy)';
    await meta.writeAsString(jsonEncode(m));
    revision.value++;
    return all().firstWhere((x) => x.id == id);
  }

  /// The newest saved item. My Files shows it in green until something else is saved.
  /// Bumped to ask the app shell to show My Files.
  static final ValueNotifier<int> showMyFiles = ValueNotifier<int>(0);

  static final Set<String> freshIds = <String>{};

  /// Stores a ready file (Word, Text, picture, zip) as its own item in My Files.
  static Future<ScanDoc> saveFile(File f, {String? name, String folder = ''}) async {
    final base = f.path.split('/').last;
    final dot = base.lastIndexOf('.');
    final ext = dot < 0 ? 'bin' : base.substring(dot + 1).toLowerCase();
    final id = DateTime.now().microsecondsSinceEpoch.toString();
    final parent = _folderDir(folder);
    final target = Directory('${parent.path}/$id');
    await target.create(recursive: true);
    await f.copy('${target.path}/file.$ext');
    await File('${target.path}/meta.json').writeAsString(
      jsonEncode({
        'name': name ?? (dot < 0 ? base : base.substring(0, dot)),
        'created': DateTime.now().toIso8601String(),
        'pages': 0,
        'text': '',
        'pageMeta': const <dynamic>[],
        'locked': false,
        'favourite': false,
        'tags': const <String>[],
        'sourceKind': 'file',
        'ext': ext,
      }),
      flush: true,
    );
    freshIds.add(id);
    revision.value++;
    return _read(target)!;
  }

  static Future<void> move(ScanDoc d, String folder) async {
    final target = Directory('${_folderDir(folder).path}/${d.id}');
    await target.parent.create(recursive: true);
    await d.dir.rename(target.path);
    if (folder == safeFolder) {
      await encryptDocContents(target);
    } else if (d.folder == safeFolder && !d.locked) {
      await decryptDocContents(target);
    }
    revision.value++;
  }
}
