import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:image/image.dart' as img;

import 'doc_model.dart';
import 'mini_xml.dart';

class _RPr {
  bool? bold, italic, underline;
  double? size;
  int? color;
  String? font;

  void merge(_RPr o) {
    bold = o.bold ?? bold;
    italic = o.italic ?? italic;
    underline = o.underline ?? underline;
    size = o.size ?? size;
    color = o.color ?? color;
    font = o.font ?? font;
  }
}

class _PPr {
  DAlign? align;
  double? before, after, left, first, line;
  int? heading;
  bool? pageBreakBefore;
  int? numId, ilvl;

  void merge(_PPr o) {
    align = o.align ?? align;
    before = o.before ?? before;
    after = o.after ?? after;
    left = o.left ?? left;
    first = o.first ?? first;
    line = o.line ?? line;
    heading = o.heading ?? heading;
    pageBreakBefore = o.pageBreakBefore ?? pageBreakBefore;
    numId = o.numId ?? numId;
    ilvl = o.ilvl ?? ilvl;
  }
}

class _Style {
  _Style(this.id, this.name, this.basedOn);
  final String id, name;
  final String? basedOn;
  final _RPr r = _RPr();
  final _PPr p = _PPr();
}

/// Maps a Word font name to the look-alike font shipped with the app (same letter widths).
String _fontKey(String f) {
  final s = f.toLowerCase();
  if (s.contains('calibri') || s.contains('carlito')) return 'calibri';
  if (s.contains('cambria') || s.contains('caladea')) return 'cambria';
  if (s.contains('courier') || s.contains('consolas') || s.contains('mono') || s.contains('lucida console')) return 'mono';
  if (s.contains('times') || s.contains('georgia') || s.contains('garamond') || s.contains('palatino') ||
      s.contains('book') || (s.contains('serif') && !s.contains('sans'))) {
    return 'serif';
  }
  if (s.contains('arial') || s.contains('helvetica') || s.contains('verdana') || s.contains('tahoma') ||
      s.contains('segoe') || s.contains('sans')) {
    return 'sans';
  }
  return 'calibri';
}

_RPr _readRPr(XNode? n) {
  final r = _RPr();
  if (n == null) return r;
  bool on(XNode c) => c.attr('val') != '0' && c.attr('val') != 'false' && c.attr('val') != 'none';
  for (final c in n.children) {
    switch (c.name) {
      case 'b':
        r.bold = on(c);
      case 'i':
        r.italic = on(c);
      case 'u':
        r.underline = on(c);
      case 'sz':
        final v = double.tryParse(c.attr('val') ?? '');
        if (v != null) r.size = v / 2;
      case 'color':
        final v = c.attr('val');
        if (v != null && v != 'auto') r.color = int.tryParse(v, radix: 16);
      case 'rFonts':
        final f = c.attr('ascii') ?? c.attr('hAnsi');
        if (f != null) r.font = _fontKey(f);
        final th = c.attr('asciiTheme');
        if (f == null && th != null) r.font = th.startsWith('major') ? 'calibri' : 'calibri';
    }
  }
  return r;
}

_PPr _readPPr(XNode? n) {
  final p = _PPr();
  if (n == null) return p;
  for (final c in n.children) {
    switch (c.name) {
      case 'jc':
        p.align = switch (c.attr('val')) {
          'center' => DAlign.center,
          'right' || 'end' => DAlign.right,
          'both' || 'distribute' => DAlign.justify,
          _ => DAlign.left,
        };
      case 'spacing':
        final b = double.tryParse(c.attr('before') ?? '');
        final a = double.tryParse(c.attr('after') ?? '');
        final l = double.tryParse(c.attr('line') ?? '');
        if (b != null) p.before = b / 20;
        if (a != null) p.after = a / 20;
        if (l != null && (c.attr('lineRule') ?? 'auto') == 'auto') p.line = l / 240;
      case 'ind':
        final l = double.tryParse(c.attr('left') ?? c.attr('start') ?? '');
        final f = double.tryParse(c.attr('firstLine') ?? '');
        final h = double.tryParse(c.attr('hanging') ?? '');
        if (l != null) p.left = l / 20;
        if (f != null) p.first = f / 20;
        if (h != null) p.first = -h / 20;
      case 'outlineLvl':
        final v = int.tryParse(c.attr('val') ?? '');
        if (v != null && v < 6) p.heading = v + 1;
      case 'pageBreakBefore':
        p.pageBreakBefore = c.attr('val') != '0';
      case 'numPr':
        p.numId = int.tryParse(c.child('numId')?.attr('val') ?? '');
        p.ilvl = int.tryParse(c.child('ilvl')?.attr('val') ?? '') ?? 0;
    }
  }
  return p;
}

class _Num {
  _Num(this.fmt, this.text);
  final String fmt, text;
}

String _roman(int n) {
  const m = [(1000, 'm'), (900, 'cm'), (500, 'd'), (400, 'cd'), (100, 'c'), (90, 'xc'), (50, 'l'), (40, 'xl'), (10, 'x'), (9, 'ix'), (5, 'v'), (4, 'iv'), (1, 'i')];
  var s = '';
  for (final (v, r) in m) {
    while (n >= v) {
      s += r;
      n -= v;
    }
  }
  return s;
}

String _fmtNum(String fmt, int n) => switch (fmt) {
      'lowerLetter' => String.fromCharCode(96 + ((n - 1) % 26) + 1),
      'upperLetter' => String.fromCharCode(64 + ((n - 1) % 26) + 1),
      'lowerRoman' => _roman(n),
      'upperRoman' => _roman(n).toUpperCase(),
      _ => '$n',
    };

class _Reader {
  _Reader(this.zip);

  final Archive zip;
  final styles = <String, _Style>{};
  final rels = <String, String>{};
  final nums = <int, Map<int, _Num>>{}; // numId -> level -> format
  final counters = <String, int>{};
  _RPr defaultR = _RPr();
  String? defaultParaStyle;
  final images = <String, Uint8List>{};

  XNode? _xml(String path) {
    final f = zip.find(path);
    if (f == null) return null;
    return parseXml(utf8.decode(f.content, allowMalformed: true));
  }

  void load() {
    final r = _xml('word/_rels/document.xml.rels');
    if (r != null) {
      for (final c in r.all('Relationship')) {
        final id = c.attr('Id'), tg = c.attr('Target');
        if (id != null && tg != null) rels[id] = tg;
      }
    }
    final st = _xml('word/styles.xml');
    if (st != null) {
      final dd = st.child('docDefaults')?.child('rPrDefault')?.child('rPr');
      defaultR = _readRPr(dd);
      for (final s in st.all('style')) {
        final id = s.attr('styleId');
        if (id == null) continue;
        final style = _Style(id, (s.child('name')?.attr('val') ?? '').toLowerCase(), s.child('basedOn')?.attr('val'));
        style.r.merge(_readRPr(s.child('rPr')));
        style.p.merge(_readPPr(s.child('pPr')));
        styles[id] = style;
        if (s.attr('type') == 'paragraph' && s.attr('default') == '1') defaultParaStyle = id;
      }
    }
    final nm = _xml('word/numbering.xml');
    if (nm != null) {
      final abs = <String, Map<int, _Num>>{};
      for (final a in nm.all('abstractNum')) {
        final id = a.attr('abstractNumId');
        if (id == null) continue;
        final lv = <int, _Num>{};
        for (final l in a.all('lvl')) {
          final il = int.tryParse(l.attr('ilvl') ?? '') ?? 0;
          lv[il] = _Num(l.child('numFmt')?.attr('val') ?? 'decimal', l.child('lvlText')?.attr('val') ?? '%1.');
        }
        abs[id] = lv;
      }
      for (final n in nm.all('num')) {
        final id = int.tryParse(n.attr('numId') ?? '');
        final a = n.child('abstractNumId')?.attr('val');
        if (id != null && a != null && abs[a] != null) nums[id] = abs[a]!;
      }
    }
  }

  (_RPr, _PPr) _styleChain(String? id) {
    final chain = <_Style>[];
    var cur = id;
    var guard = 0;
    while (cur != null && styles[cur] != null && guard++ < 12) {
      chain.add(styles[cur]!);
      cur = styles[cur]!.basedOn;
    }
    final r = _RPr(), p = _PPr();
    for (final s in chain.reversed) {
      r.merge(s.r);
      p.merge(s.p);
    }
    for (final s in chain) {
      final nm = s.name;
      if (nm == 'title') p.heading ??= 1;
      final m = RegExp(r'^heading (\d)').firstMatch(nm);
      if (m != null) p.heading = int.parse(m[1]!);
    }
    return (r, p);
  }

  String? _listMark(_PPr p) {
    final id = p.numId;
    if (id == null || id == 0) return null;
    final lv = nums[id];
    if (lv == null) return '•';
    final il = p.ilvl ?? 0;
    final n = lv[il] ?? lv.values.first;
    if (n.fmt == 'bullet') return '•';
    final key = '$id/$il';
    final c = (counters[key] ?? 0) + 1;
    counters[key] = c;
    counters.removeWhere((k, _) => k.startsWith('$id/') && int.parse(k.split('/')[1]) > il);
    return n.text.replaceAll('%${il + 1}', _fmtNum(n.fmt, c));
  }

  Uint8List? _media(String rid) {
    final t = rels[rid];
    if (t == null) return null;
    final path = t.startsWith('/') ? t.substring(1) : 'word/$t';
    final f = zip.find(path);
    return f?.content;
  }

  List<DBlock> paragraph(XNode p) {
    final out = <DBlock>[];
    final ppr = p.child('pPr');
    final direct = _readPPr(ppr);
    final (sr, sp) = _styleChain(ppr?.child('pStyle')?.attr('val') ?? defaultParaStyle);
    final pp = _PPr()
      ..merge(sp)
      ..merge(direct);
    final runs = <DRun>[];
    var pageBreakInside = false;
    var fieldInstr = '';
    var collecting = false;
    var skipResult = false;

    void run(XNode r, _RPr inherit) {
      final rp = _RPr()
        ..merge(defaultR)
        ..merge(sr)
        ..merge(inherit)
        ..merge(_readRPr(r.child('rPr')));
      final text = StringBuffer();
      void flush() {
        if (text.isEmpty) return;
        runs.add(DRun(text.toString(),
            bold: rp.bold ?? false,
            italic: rp.italic ?? false,
            underline: rp.underline ?? false,
            size: rp.size,
            color: rp.color,
            font: rp.font ?? 'calibri'));
        text.clear();
      }

      for (final c in r.children) {
        switch (c.name) {
          case 't':
            if (!skipResult) text.write(c.text);
          case 'instrText':
            if (collecting) fieldInstr += c.text;
          case 'fldChar':
            switch (c.attr('fldCharType')) {
              case 'begin':
                fieldInstr = '';
                collecting = true;
              case 'separate':
                collecting = false;
                final f = fieldInstr.toUpperCase();
                if (f.contains('NUMPAGES')) {
                  text.write('{NUMPAGES}');
                  skipResult = true;
                } else if (RegExp(r'\bPAGE\b').hasMatch(f)) {
                  text.write('{PAGE}');
                  skipResult = true;
                }
              case 'end':
                collecting = false;
                skipResult = false;
            }
          case 'tab':
            text.write('    ');
          case 'br':
            if (c.attr('type') == 'page') {
              flush();
              pageBreakInside = true;
            } else {
              text.write('\n');
            }
          case 'drawing':
            final blip = _findBlip(c);
            if (blip != null) {
              final bytes = _media(blip.$1);
              if (bytes != null) {
                final im = _prepImage(bytes, blip.$2, blip.$3);
                if (im != null) {
                  flush();
                  out.add(im);
                }
              }
            }
        }
      }
      flush();
    }

    void walk(XNode n, _RPr inherit) {
      for (final c in n.children) {
        switch (c.name) {
          case 'r':
            run(c, inherit);
          case 'fldSimple':
            final f = (c.attr('instr') ?? '').toUpperCase();
            if (f.contains('NUMPAGES')) {
              runs.add(DRun('{NUMPAGES}', size: inherit.size));
            } else if (RegExp(r'\bPAGE\b').hasMatch(f)) {
              runs.add(DRun('{PAGE}', size: inherit.size));
            } else {
              walk(c, inherit);
            }
          case 'hyperlink' || 'smartTag' || 'ins' || 'sdt' || 'sdtContent' || 'customXml':
            walk(c, inherit);
        }
      }
    }

    walk(p, _RPr());
    final mark = _listMark(pp);
    final text = runs.map((r) => r.text).join();
    final heading = pp.heading ?? 0;
    final para = DPara(
      runs,
      align: pp.align ?? DAlign.left,
      heading: heading,
      spaceBefore: pp.before ?? 0,
      spaceAfter: pp.after ?? 6,
      indentLeft: (pp.left ?? 0) + (mark != null && (pp.left ?? 0) == 0 ? 18 : 0),
      indentFirst: pp.first ?? 0,
      listMark: mark,
      pageBreakBefore: pp.pageBreakBefore ?? false,
      lineHeight: (pp.line ?? 1.0).clamp(0.8, 3.0),
    );
    if (text.isNotEmpty || out.isEmpty) out.insert(0, para);
    if (pageBreakInside) out.add(DPageBreak());
    return out;
  }

  (String, double, double)? _findBlip(XNode n) {
    String? rid;
    double w = 0, h = 0;
    void go(XNode x) {
      if (x.name == 'extent') {
        w = (double.tryParse(x.attr('cx') ?? '') ?? 0) / 12700;
        h = (double.tryParse(x.attr('cy') ?? '') ?? 0) / 12700;
      }
      if (x.name == 'blip') rid ??= x.attr('embed');
      for (final c in x.children) {
        go(c);
      }
    }

    go(n);
    return rid == null ? null : (rid!, w, h);
  }

  /// Downsizes large pictures once, here, so the PDF stays small and fast.
  DImage? _prepImage(Uint8List bytes, double w, double h) {
    try {
      final im = img.decodeImage(bytes);
      if (im == null) return null;
      var wp = w > 0 ? w : im.width * 0.75;
      var hp = h > 0 ? h : im.height * 0.75;
      final maxPx = (math.max(wp, hp) * 2.2).round().clamp(300, 1600);
      img.Image use = im;
      if (math.max(im.width, im.height) > maxPx) {
        use = img.copyResize(im, width: im.width >= im.height ? maxPx : null, height: im.height > im.width ? maxPx : null);
      }
      final isPng = bytes.length > 4 && bytes[0] == 0x89 && bytes[1] == 0x50;
      final hasAlpha = use.hasAlpha;
      final enc = (isPng && hasAlpha) ? img.encodePng(use) : img.encodeJpg(use, quality: 82);
      return DImage(Uint8List.fromList(enc), wp, hp);
    } catch (_) {
      return null;
    }
  }

  DTable table(XNode t) {
    final widths = <double>[];
    final grid = t.child('tblGrid');
    if (grid != null) {
      for (final g in grid.all('gridCol')) {
        widths.add(double.tryParse(g.attr('w') ?? '') ?? 1000);
      }
    }
    final rows = <List<List<DBlock>>>[];
    for (final tr in t.all('tr')) {
      final cells = <List<DBlock>>[];
      for (final tc in tr.all('tc')) {
        final blocks = <DBlock>[];
        for (final c in tc.children) {
          if (c.name == 'p') blocks.addAll(paragraph(c));
          if (c.name == 'tbl') blocks.add(table(c));
        }
        cells.add(blocks);
      }
      rows.add(cells);
    }
    final cols = rows.fold<int>(0, (a, r) => math.max(a, r.length));
    while (widths.length < cols) {
      widths.add(1000);
    }
    return DTable(rows, widths.sublist(0, math.max(cols, 1)));
  }
}

/// Reads the text, headings, lists, tables and pictures of a .docx. Plain Dart, safe in an isolate.
DocxDoc readDocx(Uint8List bytes) {
  final Archive zip;
  try {
    zip = ZipDecoder().decodeBytes(bytes);
  } catch (_) {
    throw const FormatException('This file is not a Word .docx file.');
  }
  final body = zip.find('word/document.xml');
  if (body == null) throw const FormatException('This file is not a Word .docx file.');
  final r = _Reader(zip)..load();
  final doc = parseXml(utf8.decode(body.content, allowMalformed: true));
  final b = doc.child('body');
  final blocks = <DBlock>[];
  var pw = 595.3, ph = 841.9, ml = 56.7, mr = 56.7, mt = 56.7, mb = 56.7, hd = 35.4, fd = 35.4;
  var hdr = <DBlock>[], ftr = <DBlock>[];

  void walk(XNode n) {
    for (final c in n.children) {
      switch (c.name) {
        case 'p':
          blocks.addAll(r.paragraph(c));
        case 'tbl':
          blocks.add(r.table(c));
        case 'sdt':
          final sc = c.child('sdtContent');
          if (sc != null) walk(sc);
        case 'sectPr':
          final sz = c.child('pgSz'), m = c.child('pgMar');
          if (sz != null) {
            pw = (double.tryParse(sz.attr('w') ?? '') ?? 11906) / 20;
            ph = (double.tryParse(sz.attr('h') ?? '') ?? 16838) / 20;
          }
          List<DBlock> part(String kind) {
            for (final ref in c.all('${kind}Reference')) {
              if ((ref.attr('type') ?? 'default') != 'default') continue;
              final t = r.rels[ref.attr('id') ?? ''];
              if (t == null) continue;
              final x = r._xml(t.startsWith('/') ? t.substring(1) : 'word/$t');
              if (x == null) continue;
              return [for (final pn in x.children) if (pn.name == 'p') ...r.paragraph(pn)];
            }
            return const [];
          }

          hdr = part('header');
          ftr = part('footer');
          if (m != null) {
            hd = (double.tryParse(m.attr('header') ?? '') ?? 708) / 20;
            fd = (double.tryParse(m.attr('footer') ?? '') ?? 708) / 20;
            ml = (double.tryParse(m.attr('left') ?? '') ?? 1134) / 20;
            mr = (double.tryParse(m.attr('right') ?? '') ?? 1134) / 20;
            mt = (double.tryParse(m.attr('top') ?? '') ?? 1134) / 20;
            mb = (double.tryParse(m.attr('bottom') ?? '') ?? 1134) / 20;
          }
      }
    }
  }

  if (b != null) walk(b);
  return DocxDoc(blocks,
      pageWidth: pw,
      pageHeight: ph,
      marginLeft: ml.clamp(20, 200),
      marginRight: mr.clamp(20, 200),
      marginTop: mt.clamp(20, 200),
      marginBottom: mb.clamp(20, 200),
      bodySize: r.defaultR.size ?? 11,
      defaultFont: r.defaultR.font ?? 'calibri',
      header: hdr,
      footer: ftr,
      headerDist: hd,
      footerDist: fd);
}
