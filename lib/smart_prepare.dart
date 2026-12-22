import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import 'l10n.dart';
import 'smart_scan.dart';
import 'vision/vision_engine.dart';

/// What the smart scanner found out about one page.
class SmartInfo {
  const SmartInfo({
    required this.kind,
    required this.blurry,
    required this.hash,
    this.firstLine = '',
  });

  final DocKind kind;
  final bool blurry;
  final BigInt hash;

  /// First readable line of text, used to name the document. Empty when none was found.
  final String firstLine;
}

/// Below this Laplacian variance a page is treated as blurry (sharp pages scored about 1500,
/// a heavily blurred copy about 30).
const blurLimit = 120.0;

/// Two pages with this many or fewer different bits (of 64) count as the same page.
const duplicateBits = 5;

(Uint8List, int, DocKind, bool, BigInt) _prepare((Uint8List, bool) a) {
  var im = img.decodeImage(a.$1)!;
  final kind = classify(im);
  final blur = blurScore(im);
  final blurry = blur < blurLimit;
  if (a.$2 && kind != DocKind.idCard) im = removeFingers(im);
  final skew = VisionEngine.safeDeskewAngle(
    skewAngle(im),
    hasConfidentQuad: kind == DocKind.page || kind == DocKind.idCard,
  );
  if (skew != 0) im = rotateSmall(im, skew);
  if (kind == DocKind.page || kind == DocKind.receipt) im = trimBorder(im);
  final hash = pageHash(im);
  return (img.encodeJpg(im, quality: 95), skew == 0 ? 0 : 1, kind, blurry, hash);
}

/// Cleans, straightens and inspects one cropped page using lightweight,
/// non-OCR geometry & image heuristics only.
///
/// Compulsory MLKit OCR (previously up to 4× sequential rotations) was removed
/// from this path to prevent iOS native/Jetsam crashes on handwritten notes and
/// eliminate multi-second crop-to-editor stalls on Android. Explicit OCR
/// features (Extract Text, Searchable PDF) remain unchanged.
Future<(Uint8List, SmartInfo)> smartPrepare(
  Uint8List jpg, {
  bool fingers = true,
  void Function(String step)? onStep,
}) async {
  onStep?.call('cleaning and straightening the page');
  final r = await compute(_prepare, (jpg, fingers));
  return (
    r.$1,
    SmartInfo(kind: r.$3, blurry: r.$4, hash: r.$5, firstLine: ''),
  );
}

String kindName(DocKind k) => switch (k) {
  DocKind.idCard => t('kindIdCard'),
  DocKind.receipt => t('kindReceipt'),
  DocKind.whiteboard => t('kindWhiteboard'),
  DocKind.page => t('kindPage'),
};

/// Name for a new document: its first line of text, else its kind, plus the date.
String suggestName(SmartInfo first) {
  final d = DateTime.now().toString().substring(0, 10);
  final base = first.firstLine.isNotEmpty ? first.firstLine : kindName(first.kind);
  return '$base $d';
}
