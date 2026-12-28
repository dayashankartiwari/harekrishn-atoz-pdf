import 'dart:math' as math;

import 'doc_model.dart';

/// One piece of text with its box on the page (top-left origin, any unit).
class LineBox {
  LineBox(this.text, this.left, this.top, this.right, this.bottom);

  String text;
  double left, top, right, bottom;

  double get height => bottom - top;
  double get width => right - left;
}

/// Joins pieces that sit on the same row into lines. Pieces arrive in reading order.
List<LineBox> mergeIntoLines(List<LineBox> pieces) {
  final out = <LineBox>[];
  LineBox? cur;
  var curEndsSpace = false;
  for (final p in pieces) {
    if (p.text.trim().isEmpty) continue;
    if (cur != null) {
      final mid = (p.top + p.bottom) / 2;
      final sameRow = mid > cur.top && mid < cur.bottom;
      if (sameRow && p.left >= cur.right - cur.height * 0.3) {
        final gap = p.left - cur.right;
        final space = gap > cur.height * 0.15 || curEndsSpace || p.text.startsWith(RegExp(r'\s'));
        cur.text = cur.text + (space ? ' ' : '') + p.text.trim();
        curEndsSpace = RegExp(r'\s$').hasMatch(p.text);
        cur.right = math.max(cur.right, p.right);
        cur.top = math.min(cur.top, p.top);
        cur.bottom = math.max(cur.bottom, p.bottom);
        continue;
      }
      out.add(cur);
    }
    cur = LineBox(p.text.trim(), p.left, p.top, p.right, p.bottom);
    curEndsSpace = RegExp(r'\s$').hasMatch(p.text);
  }
  if (cur != null) out.add(cur);
  return out;
}

final _bullet = RegExp(r'^[•●○▪■◦·–—*-]\s+');
final _numbered = RegExp(r'^(\(?\d{1,3}[.)]|\(?[a-zA-Z][.)])\s+');
final _sentenceEnd = RegExp(r'[.!?:;"”)]$');

/// Turns lines of a page into paragraphs, headings and bullets.
/// [pageWidth] is in the same unit as the boxes. [firstBreak] puts a page break before the first paragraph.
List<DBlock> linesToBlocks(List<LineBox> lines, double pageWidth, {bool firstBreak = false}) {
  if (lines.isEmpty) return [];
  final hs = [for (final l in lines) l.height]..sort();
  final mh = hs[hs.length ~/ 2].clamp(1.0, 1e9);
  final maxRight = lines.map((l) => l.right).reduce(math.max);
  final minLeft = lines.map((l) => l.left).reduce(math.min);

  final groups = <List<LineBox>>[];
  List<LineBox>? cur;
  LineBox? prev;
  var blockLeft = 0.0;
  for (final l in lines) {
    var fresh = cur == null || prev == null;
    if (!fresh) {
      final p = prev;
      final gap = l.top - p.bottom;
      final jumpUp = l.top < p.top - mh * 0.5;
      final indented = l.left > blockLeft + mh * 1.5;
      final prevShort = p.right < maxRight - pageWidth * 0.12 && _sentenceEnd.hasMatch(p.text);
      final sizeChange = math.max(l.height, p.height) > math.min(l.height, p.height) * 1.12;
      fresh = gap > mh * 0.8 || jumpUp || indented || prevShort || sizeChange || _bullet.hasMatch(l.text) || _numbered.hasMatch(l.text);
    }
    if (fresh) {
      cur = [l];
      groups.add(cur);
      blockLeft = l.left;
    } else {
      cur!.add(l);
    }
    prev = l;
  }

  final out = <DBlock>[];
  var first = true;
  final center = pageWidth / 2;
  for (final g in groups) {
    var text = g.first.text;
    for (var i = 1; i < g.length; i++) {
      final nx = g[i].text;
      if (text.endsWith('-') && nx.isNotEmpty && RegExp(r'^[a-z]').hasMatch(nx)) {
        text = text.substring(0, text.length - 1) + nx;
      } else {
        text = '$text $nx';
      }
    }
    String? mark;
    if (_bullet.hasMatch(text)) {
      mark = '•';
      text = text.replaceFirst(_bullet, '');
    }
    final gh = g.map((l) => l.height).reduce((a, b) => a + b) / g.length;
    var heading = 0;
    if (g.length == 1 && text.length <= 120 && mark == null) {
      if (gh > mh * 1.45) {
        heading = 1;
      } else if (gh > mh * 1.2) {
        heading = 2;
      }
    }
    var align = DAlign.left;
    final gl = g.map((l) => l.left).reduce(math.min), gr = g.map((l) => l.right).reduce(math.max);
    final allCentred = g.every((l) => ((l.left + l.right) / 2 - center).abs() < pageWidth * 0.035);
    if (allCentred && (g.length > 1 || (gr - gl) < (maxRight - minLeft) * 0.8)) align = DAlign.center;
    out.add(DPara(
      [DRun(text)],
      align: align,
      heading: heading,
      listMark: mark,
      pageBreakBefore: first && firstBreak,
      spaceAfter: heading > 0 ? 8 : 6,
    ));
    first = false;
  }
  return out;
}
