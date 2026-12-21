import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import 'imaging.dart';
import 'l10n.dart';
import 'mask_match.dart' show TextLineOfWords;
import 'ocr.dart';
import 'smart_scan.dart';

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
  final blurry = blurScore(im) < blurLimit;
  if (a.$2 && kind != DocKind.idCard) im = removeFingers(im);
  final skew = skewAngle(im);
  if (skew != 0) im = rotateSmall(im, skew);
  if (kind == DocKind.page || kind == DocKind.receipt) im = trimBorder(im);
  final hash = pageHash(im);
  return (img.encodeJpg(im, quality: 95), skew == 0 ? 0 : 1, kind, blurry, hash);
}

int _letters(List<TextLineOfWords> lines) {
  var n = 0;
  for (final l in lines) {
    for (final w in l.words) {
      n += w.text.runes
          .where((r) => (r >= 0x30 && r <= 0x39) || (r >= 0x41 && r <= 0x5A) ||
              (r >= 0x61 && r <= 0x7A) || (r >= 0x900 && r <= 0x97F))
          .length;
    }
  }
  return n;
}

String _lineText(TextLineOfWords l) => l.words.map((w) => w.text).join(' ');

/// Cleans, straightens and inspects one cropped page. Also turns it upright by reading its text,
/// when it was photographed sideways or upside down.
Future<(Uint8List, SmartInfo)> smartPrepare(
  Uint8List jpg, {
  bool fingers = true,
  void Function(String step)? onStep,
}) async {
  onStep?.call('cleaning and straightening the page');
  final r = await compute(_prepare, (jpg, fingers));
  onStep?.call('reading the text to turn the page upright');
  var bytes = r.$1;
  var firstLine = '';
  try {
    final script = await loadOcrScript();
    var (_, _, lines) = await recognizeWordLines(await makePreview(bytes, 1200), script);
    var score = _letters(lines);
    if (score < 40) {
      // Few letters at this angle: try the other three ways up and keep the clearest.
      var bestTurns = 0, bestScore = score;
      var bestLines = lines;
      for (final turns in [1, 2, 3]) {
        final probe = await rotateTurns(await makePreview(bytes, 1200), turns);
        final (_, _, l) = await recognizeWordLines(probe, script);
        final s = _letters(l);
        if (s > bestScore) {
          bestScore = s;
          bestTurns = turns;
          bestLines = l;
        }
      }
      if (bestTurns != 0 && bestScore >= math.max(25, score * 2)) {
        bytes = await rotateTurns(bytes, bestTurns);
        lines = bestLines;
      }
    }
    for (final l in lines) {
      final text = _lineText(l).replaceAll(RegExp(r'[^\p{L}\p{N} ]', unicode: true), '').trim();
      if (RegExp(r'\p{L}{3,}', unicode: true).hasMatch(text)) {
        firstLine = text.length > 30 ? text.substring(0, 30).trim() : text;
        break;
      }
    }
  } catch (_) {
    // Reading text is a bonus. The cleaned page is still good without it.
  }
  return (bytes, SmartInfo(kind: r.$3, blurry: r.$4, hash: r.$5, firstLine: firstLine));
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
