import 'dart:math' as math;
import 'dart:typed_data';

import 'doc_model.dart';
import 'text_blocks.dart';

/// A picture found on a PDF page. Box in page points, top-left origin.
class PicRegion {
  PicRegion(this.left, this.top, this.right, this.bottom, this.bytes);

  final double left, top, right, bottom;

  /// A JPEG file.
  final Uint8List bytes;
}

class _Cell {
  _Cell(this.text, this.left, this.right);

  String text;
  double left, right;
}

class _Row {
  _Row(this.top, this.bottom, this.cells);

  double top, bottom;
  final List<_Cell> cells;

  double get height => bottom - top;
}

final _listLead = RegExp(r'^([•●○▪■◦·–—*-]|\(?\d{1,3}[.)]|\(?[a-zA-Z][.)])$');

List<_Row> _rows(List<LineBox> pieces) {
  final sorted = [...pieces]..sort((a, b) => ((a.top + a.bottom) / 2).compareTo((b.top + b.bottom) / 2));
  final grouped = <List<LineBox>>[];
  for (final p in sorted) {
    if (p.text.trim().isEmpty) continue;
    final mid = (p.top + p.bottom) / 2;
    if (grouped.isNotEmpty) {
      final g = grouped.last;
      final top = g.map((e) => e.top).reduce(math.min), bottom = g.map((e) => e.bottom).reduce(math.max);
      if (mid > top && mid < bottom) {
        g.add(p);
        continue;
      }
    }
    grouped.add([p]);
  }
  final rows = <_Row>[];
  for (final g in grouped) {
    g.sort((a, b) => a.left.compareTo(b.left));
    final h = g.map((e) => e.height).reduce(math.max);
    final cells = <_Cell>[];
    for (final p in g) {
      final last = cells.isEmpty ? null : cells.last;
      if (last != null && p.left - last.right <= h * 1.1) {
        last.text = '${last.text} ${p.text.trim()}';
        last.right = math.max(last.right, p.right);
      } else {
        cells.add(_Cell(p.text.trim(), p.left, p.right));
      }
    }
    rows.add(_Row(g.map((e) => e.top).reduce(math.min), g.map((e) => e.bottom).reduce(math.max), cells));
  }
  return rows;
}

/// One detected table: its vertical range and the table itself.
class _Found {
  _Found(this.top, this.bottom, this.table);

  final double top, bottom;
  final DTable table;
}

List<_Found> _detectTables(List<LineBox> pieces) {
  final rows = _rows(pieces);
  final found = <_Found>[];
  var i = 0;
  while (i < rows.length) {
    if (rows[i].cells.length < 2) {
      i++;
      continue;
    }
    var j = i;
    while (j + 1 < rows.length &&
        rows[j + 1].cells.length >= 2 &&
        rows[j + 1].top - rows[j].bottom < rows[j].height * 1.6) {
      j++;
    }
    final run = rows.sublist(i, j + 1);
    final t = run.length >= 3 ? _asTable(run) : null;
    if (t != null) {
      found.add(t);
      i = j + 1;
    } else {
      i++;
    }
  }
  return found;
}

_Found? _asTable(List<_Row> run) {
  final h = run.map((r) => r.height).reduce(math.max);
  final tol = math.max(4.0, h * 0.8);
  // Column starts shared by several rows.
  final all = [for (final r in run) for (final c in r.cells) c.left]..sort();
  final anchors = <double>[];
  final counts = <int>[];
  for (final x in all) {
    if (anchors.isNotEmpty && x - anchors.last <= tol) {
      counts[counts.length - 1]++;
    } else {
      anchors.add(x);
      counts.add(1);
    }
  }
  final keep = [for (var k = 0; k < anchors.length; k++) if (counts[k] >= 2) anchors[k]];
  if (keep.length < 2 || keep.length > 10) return null;
  // Rows must mostly sit on those columns, and the first column must not be bullets or numbers.
  var fit = 0, total = 0;
  for (final r in run) {
    for (final c in r.cells) {
      total++;
      if (keep.any((a) => (c.left - a).abs() <= tol)) fit++;
    }
  }
  if (fit < total * 0.85) return null;
  final firstCol = [for (final r in run) if (r.cells.isNotEmpty && (r.cells.first.left - keep.first).abs() <= tol) r.cells.first.text];
  if (firstCol.isNotEmpty && firstCol.every((t) => _listLead.hasMatch(t))) return null;
  final multi = run.where((r) => r.cells.length >= 2).length;
  if (multi < run.length * 0.7) return null;

  final right = run.map((r) => r.cells.map((c) => c.right).reduce(math.max)).reduce(math.max);
  final widths = [for (var k = 0; k < keep.length; k++) (k + 1 < keep.length ? keep[k + 1] : right) - keep[k]];
  if (widths.length > 1) {
    final others = widths.sublist(0, widths.length - 1)..sort();
    widths[widths.length - 1] = math.max(widths.last, others[others.length ~/ 2] * 0.6);
  }
  final cellsOut = <List<List<DBlock>>>[];
  for (final r in run) {
    final row = List.generate(keep.length, (_) => <String>[]);
    for (final c in r.cells) {
      var col = 0;
      for (var k = 0; k < keep.length; k++) {
        if (c.left >= keep[k] - tol) col = k;
      }
      row[col].add(c.text);
    }
    cellsOut.add([
      for (final texts in row)
        [DPara([DRun(texts.join(' '))], spaceAfter: 0)],
    ]);
  }
  return _Found(run.first.top, run.last.bottom, DTable(cellsOut, widths));
}

/// Lays out one PDF page: text paragraphs, tables found from the column layout, and pictures,
/// in top-to-bottom order. Pieces and pictures are in page points with a top-left origin.
List<DBlock> layoutPage(List<LineBox> pieces, double pageWidth, List<PicRegion> pics, {bool firstBreak = false}) {
  bool inside(LineBox p, double l, double t, double r, double b) {
    final cx = (p.left + p.right) / 2, cy = (p.top + p.bottom) / 2;
    return cx >= l && cx <= r && cy >= t && cy <= b;
  }

  var rest = [
    for (final p in pieces)
      if (!pics.any((q) => inside(p, q.left, q.top, q.right, q.bottom))) p,
  ];
  final tables = _detectTables(rest);
  rest = [
    for (final p in rest)
      if (!tables.any((t) => (p.top + p.bottom) / 2 >= t.top - 0.5 && (p.top + p.bottom) / 2 <= t.bottom + 0.5)) p,
  ];

  final items = <(double, DBlock)>[
    for (final t in tables) (t.top, t.table),
    for (final q in pics) (q.top, DImage(q.bytes, q.right - q.left, q.bottom - q.top)),
  ]..sort((a, b) => a.$1.compareTo(b.$1));

  final out = <DBlock>[];
  var first = firstBreak;
  void text(List<LineBox> lines) {
    if (lines.isEmpty) return;
    out.addAll(linesToBlocks(mergeIntoLines(lines), pageWidth, firstBreak: first));
    first = false;
  }

  rest.sort((a, b) {
    final c = ((a.top + a.bottom) / 2).compareTo((b.top + b.bottom) / 2);
    return c != 0 ? c : a.left.compareTo(b.left);
  });
  var at = 0;
  for (final (top, block) in items) {
    final before = <LineBox>[];
    while (at < rest.length && (rest[at].top + rest[at].bottom) / 2 < top) {
      before.add(rest[at++]);
    }
    text(before);
    if (first && out.isEmpty) out.add(DPageBreak());
    first = false;
    out.add(block);
  }
  text(rest.sublist(at));
  return out;
}

/// Finds picture areas in a rendered page. [bgra] is the page with the text already painted white.
/// Returns boxes as [left, top, right, bottom] in pixels. Plain Dart, safe in an isolate.
List<List<int>> findPictureBoxes(Uint8List bgra, int w, int h) {
  const cell = 8;
  final cw = (w + cell - 1) ~/ cell, ch = (h + cell - 1) ~/ cell;
  final filled = Uint8List(cw * ch);
  for (var cy = 0; cy < ch; cy++) {
    for (var cx = 0; cx < cw; cx++) {
      var dark = 0, n = 0;
      for (var y = cy * cell; y < math.min(h, cy * cell + cell); y++) {
        var i = (y * w + cx * cell) * 4;
        for (var x = cx * cell; x < math.min(w, cx * cell + cell); x++, i += 4) {
          n++;
          if (math.min(bgra[i], math.min(bgra[i + 1], bgra[i + 2])) < 225) dark++;
        }
      }
      if (n > 0 && dark / n > 0.35) filled[cy * cw + cx] = 1;
    }
  }
  // Join touching cells into pieces.
  final seen = Uint8List(cw * ch);
  final boxes = <List<int>>[];
  for (var s = 0; s < cw * ch; s++) {
    if (filled[s] == 0 || seen[s] == 1) continue;
    var minX = cw, minY = ch, maxX = 0, maxY = 0, count = 0;
    final stack = <int>[s];
    seen[s] = 1;
    while (stack.isNotEmpty) {
      final c = stack.removeLast();
      final cx = c % cw, cy = c ~/ cw;
      count++;
      minX = math.min(minX, cx);
      maxX = math.max(maxX, cx);
      minY = math.min(minY, cy);
      maxY = math.max(maxY, cy);
      for (var dy = -1; dy <= 1; dy++) {
        for (var dx = -1; dx <= 1; dx++) {
          final nx = cx + dx, ny = cy + dy;
          if (nx < 0 || ny < 0 || nx >= cw || ny >= ch) continue;
          final k = ny * cw + nx;
          if (filled[k] == 1 && seen[k] == 0) {
            seen[k] = 1;
            stack.add(k);
          }
        }
      }
    }
    final bw = maxX - minX + 1, bh = maxY - minY + 1;
    final area = bw * bh;
    if (bw * cell < 48 || bh * cell < 48) continue;
    if (count / area < 0.3) continue; // frames and rules are mostly empty inside
    if (area > cw * ch * 0.85) continue; // a coloured page, not a picture
    boxes.add([minX * cell, minY * cell, math.min(w, (maxX + 1) * cell), math.min(h, (maxY + 1) * cell)]);
  }
  return boxes;
}
