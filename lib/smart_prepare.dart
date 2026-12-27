import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import 'doc_detect.dart' show Quad, warpQuad;
import 'imaging.dart' show decodeNativeRgba;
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

/// Longest side the smart clean-up works at. Pages are saved at this size.
const smartMaxSide = 2000;

/// The phone decodes and shrinks the photo to this long side first. 3200 keeps the cropped page at
/// the same size as before (2400 made every cropped page about a quarter smaller).
const smartWorkSide = 3200;

/// Longest side of the preview shown in the editor.
const _previewSide = 1100;

/// One page, cleaned: the saved copy, the editor preview and what the scanner found out.
class SmartPage {
  const SmartPage({
    required this.base,
    required this.preview,
    required this.previewWidth,
    required this.previewHeight,
    required this.info,
  });

  final Uint8List base;
  final Uint8List preview;
  final int previewWidth;
  final int previewHeight;
  final SmartInfo info;
}

/// Turns, crops, cleans, straightens and inspects one photo, and makes its preview, in one go.
/// The phone shrinks the photo first (native, fast). The Dart image work then runs once, in one
/// background isolate, on pixels that are never encoded and decoded between the steps.
Future<SmartPage> smartPage(
  Uint8List photo, {
  required int turns,
  Quad? quad,
  bool fingers = true,
}) async {
  final (rgba, w, h) = await decodeNativeRgba(photo, quad == null || quad.isFull ? smartMaxSide : smartWorkSide);
  final r = await compute(_chain, (rgba, w, h, turns % 4, quad, fingers));
  return SmartPage(
    base: r.$1,
    preview: r.$2,
    previewWidth: r.$3,
    previewHeight: r.$4,
    info: SmartInfo(kind: r.$5, blurry: r.$6, hash: r.$7, firstLine: ''),
  );
}

(Uint8List, Uint8List, int, int, DocKind, bool, BigInt) _chain(
  (Uint8List, int, int, int, Quad?, bool) a,
) {
  var im = img
      .Image.fromBytes(width: a.$2, height: a.$3, bytes: a.$1.buffer, numChannels: 4)
      .convert(numChannels: 3);
  if (a.$4 != 0) im = img.copyRotate(im, angle: 90.0 * a.$4);
  final q = a.$5;
  if (q != null && !q.isFull) im = warpQuad(im, q);
  im = _fit(im, smartMaxSide);
  final kind = classify(im);
  final blurry = blurScore(im) < blurLimit;
  if (a.$6 && kind != DocKind.idCard) im = removeFingers(im);
  final skew = VisionEngine.safeDeskewAngle(
    skewAngle(im),
    hasConfidentQuad: kind == DocKind.page || kind == DocKind.idCard,
  );
  if (skew != 0) im = rotateSmall(im, skew);
  if (kind == DocKind.page || kind == DocKind.receipt) im = trimBorder(im);
  final hash = pageHash(im);
  final small = _fit(im, _previewSide);
  return (
    img.encodeJpg(im, quality: 90),
    img.encodeJpg(small, quality: 92),
    small.width,
    small.height,
    kind,
    blurry,
    hash,
  );
}

/// Shrinks [im] so its long side is at most [side]. Smaller images come back as they are.
img.Image _fit(img.Image im, int side) {
  final long = im.width > im.height ? im.width : im.height;
  if (long <= side) return im;
  return img.copyResize(
    im,
    width: im.width >= im.height ? side : null,
    height: im.height > im.width ? side : null,
    interpolation: img.Interpolation.average,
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
