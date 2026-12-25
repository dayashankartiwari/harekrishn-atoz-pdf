/// One piece of text found on a page, with its box in page pixels.
typedef TextSeg = ({String text, double l, double t, double r, double b});

/// Turns the text pieces of a page into table rows. Pieces on the same line become one row. Columns are found
/// where several rows have text above each other. Where no columns are found, each line is one cell.
List<List<String>> segmentsToRows(List<TextSeg> input, double pageWidth) {
  final segs = [for (final s in input) if (s.text.trim().isNotEmpty) s];
  if (segs.isEmpty) return const [];
  final heights = [for (final s in segs) s.b - s.t]..sort();
  final h = heights[heights.length ~/ 2].clamp(4.0, 200.0);

  // Rows: same vertical middle.
  segs.sort((a, b) => (a.t + a.b).compareTo(b.t + b.b));
  final rows = <List<TextSeg>>[];
  final mids = <double>[];
  for (final s in segs) {
    final mid = (s.t + s.b) / 2;
    if (rows.isNotEmpty && (mid - mids.last).abs() <= h * 0.6) {
      rows.last.add(s);
      mids[mids.length - 1] = (mids.last + mid) / 2;
    } else {
      rows.add([s]);
      mids.add(mid);
    }
  }
  for (final r in rows) {
    r.sort((a, b) => a.l.compareTo(b.l));
  }

  // Cells: pieces that are close together belong to one cell.
  final cells = <List<TextSeg>>[];
  for (final r in rows) {
    final out = <TextSeg>[];
    for (final s in r) {
      if (out.isNotEmpty && s.l - out.last.r < h * 1.2) {
        final p = out.removeLast();
        out.add((text: '${p.text} ${s.text}', l: p.l, t: p.t < s.t ? p.t : s.t, r: s.r > p.r ? s.r : p.r, b: p.b > s.b ? p.b : s.b));
      } else {
        out.add(s);
      }
    }
    cells.add(out);
  }

  // Columns: sideways ranges that cells from several rows share. Wide lines (text) do not make columns.
  final narrow = <(double, double, int)>[]; // left, right, row
  for (var i = 0; i < cells.length; i++) {
    for (final c in cells[i]) {
      if (c.r - c.l < pageWidth * 0.45) narrow.add((c.l, c.r, i));
    }
  }
  narrow.sort((a, b) => a.$1.compareTo(b.$1));
  final cols = <({double l, double r, Set<int> rows})>[];
  for (final n in narrow) {
    if (cols.isNotEmpty && n.$1 <= cols.last.r) {
      final last = cols.removeLast();
      cols.add((l: last.l, r: n.$2 > last.r ? n.$2 : last.r, rows: last.rows..add(n.$3)));
    } else {
      cols.add((l: n.$1, r: n.$2, rows: {n.$3}));
    }
  }
  final real = [for (final c in cols) if (c.rows.length >= 2) c];
  if (real.length < 2) {
    return [for (final r in cells) [r.map((c) => c.text).join(' ')]];
  }

  int columnOf(TextSeg c) {
    final mid = (c.l + c.r) / 2;
    for (var i = 0; i < real.length; i++) {
      if (mid >= real[i].l - h && mid <= real[i].r + h) return i;
    }
    var best = 0;
    for (var i = 0; i < real.length; i++) {
      if (real[i].l <= c.l) best = i;
    }
    return best;
  }

  final table = <List<String>>[];
  for (final r in cells) {
    final row = List<String>.filled(real.length, '');
    if (r.length == 1 && r.first.r - r.first.l >= pageWidth * 0.45) {
      row[0] = r.first.text; // a heading or paragraph line stays in the first column
    } else {
      for (final c in r) {
        final i = columnOf(c);
        row[i] = row[i].isEmpty ? c.text : '${row[i]} ${c.text}';
      }
    }
    table.add(row);
  }
  return table;
}
