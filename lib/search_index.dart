import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'ocr.dart';
import 'pdf_builder.dart' show OcrPage;
import 'pdf_ops/pdf_save_helper.dart' show renderPdfThumbnails;
import 'store.dart';

/// Reads the text of every saved document in the background, so the home search can find
/// a word inside any scan or PDF. The text of each page goes to the document's ocr.json and the
/// whole text to its meta.json, the same files an OCR run already writes.
class SearchIndex {
  SearchIndex._();

  /// Documents done and documents to do in the current run. Both 0 when idle.
  static final ValueNotifier<({int done, int total})> progress =
      ValueNotifier((done: 0, total: 0));

  static bool _running = false;
  static Timer? _later;
  static final Set<String> _failed = {};

  /// Starts watching the store. Call once after [Store.init].
  static void start() {
    if (!isOcrBackendAvailable()) {
      if (kDebugMode) {
        debugPrint('SearchIndex: skipping automatic background OCR (OCR backend unavailable)');
      }
      return;
    }
    Store.revision.addListener(_schedule);
    _schedule();
  }

  static void _schedule() {
    if (!isOcrBackendAvailable()) return;
    _later?.cancel();
    _later = Timer(const Duration(seconds: 4), run);
  }

  static bool _needsIndex(ScanDoc d) {
    if (d.locked || _failed.contains(d.id)) return false;
    if (d.dir.path.contains('/${Store.safeFolder}/')) return false;
    if (d.text.trim().isNotEmpty) return false;
    return !File('${d.dir.path}/ocr.json').existsSync();
  }

  static Future<void> run() async {
    if (_running) return;
    _running = true;
    try {
      final todo = Store.all().where((d) => !d.isFile).where(_needsIndex).toList();
      var done = 0;
      progress.value = (done: 0, total: todo.length);
      if (todo.isEmpty) return;
      final script = await loadOcrScript();
      for (final d in todo) {
        try {
          await _indexOne(d, script);
        } catch (e, s) {
          _failed.add(d.id);
          if (kDebugMode) {
            debugPrint('Search index failed for ${d.id}: $e\n$s');
          }
        }
        progress.value = (done: ++done, total: todo.length);
        await Future<void>.delayed(const Duration(milliseconds: 150));
      }
    } finally {
      _running = false;
      progress.value = (done: 0, total: 0);
    }
  }

  static Future<void> _indexOne(ScanDoc d, OcrScript script) async {
    final images = d.isPdfBacked
        ? await renderPdfThumbnails(await d.pdf.readAsBytes(), maxSide: 1800)
        : [
            for (var i = 0; i < d.pages; i++)
              if (d.page(i).existsSync()) await d.page(i).readAsBytes(),
          ];
    if (images.isEmpty) throw StateError('No pages to read');
    final pages = <OcrPage>[];
    for (final img in images) {
      pages.addAll(await recognizePages([img], script));
    }
    await Store.saveIndexedText(d, pages);
  }
}
