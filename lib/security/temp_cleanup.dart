import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Lifecycle-safe cleanup for abandoned application-owned temporary files
/// (exports, OCR staging, preview renders) inside the OS temp directory.
///
/// Active sharing files are preserved by requiring [maxAge] (default 24 hours).
/// User-owned source documents and `Store.root` are never touched.
class TempCleanup {
  TempCleanup._();

  static const _ownedExtensions = <String>{
    '.pdf',
    '.jpg',
    '.jpeg',
    '.png',
    '.txt',
    '.docx',
    '.tmp',
  };

  /// Deletes stale temporary files inside [tempDir] older than [maxAge].
  /// Returns the count of deleted files. Errors on individual entries are ignored.
  static Future<int> cleanStaleTempFiles({
    Directory? tempDir,
    Duration maxAge = const Duration(hours: 24),
    DateTime? now,
  }) async {
    try {
      final dir = tempDir ?? await getTemporaryDirectory();
      if (!dir.existsSync()) return 0;
      final cutoff = (now ?? DateTime.now()).subtract(maxAge);
      var deleted = 0;
      for (final entity in dir.listSync(followLinks: false)) {
        if (entity is! File) continue;
        final lower = entity.path.toLowerCase();
        final isOwned = _ownedExtensions.any(lower.endsWith);
        if (!isOwned) continue;
        try {
          final stat = entity.statSync();
          if (stat.modified.isBefore(cutoff)) {
            entity.deleteSync();
            deleted++;
          }
        } catch (_) {}
      }
      if (kDebugMode && deleted > 0) {
        debugPrint('[SECURITY] cleaned $deleted stale temp file(s)');
      }
      return deleted;
    } catch (_) {
      return 0;
    }
  }
}
