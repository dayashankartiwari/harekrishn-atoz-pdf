import 'dart:typed_data';

/// Shared shape of a document for the four converters.
sealed class DBlock {}

enum DAlign { left, center, right, justify }

class DRun {
  DRun(
    this.text, {
    this.bold = false,
    this.italic = false,
    this.underline = false,
    this.size,
    this.color,
    this.font = 'calibri',
  });

  final String text;
  final bool bold;
  final bool italic;
  final bool underline;

  /// Points. Null means the body size.
  final double? size;

  /// 0xRRGGBB. Null means black.
  final int? color;
  /// Font family key: calibri, cambria, sans, serif or mono.
  final String font;
}

class DPara extends DBlock {
  DPara(
    this.runs, {
    this.align = DAlign.left,
    this.heading = 0,
    this.spaceBefore = 0,
    this.spaceAfter = 6,
    this.indentLeft = 0,
    this.indentFirst = 0,
    this.listMark,
    this.pageBreakBefore = false,
    this.lineHeight = 1.0,
  });

  final List<DRun> runs;
  final DAlign align;

  /// 0 for body text, 1 to 6 for headings.
  final int heading;
  final double spaceBefore;
  final double spaceAfter;
  final double indentLeft;
  final double indentFirst;
  final String? listMark;
  final bool pageBreakBefore;
  final double lineHeight;

  String get plain => runs.map((r) => r.text).join();
}

class DImage extends DBlock {
  DImage(this.bytes, this.widthPt, this.heightPt, {this.align = DAlign.left});

  /// A JPEG or PNG file.
  final Uint8List bytes;
  final double widthPt;
  final double heightPt;
  final DAlign align;
}

class DTable extends DBlock {
  DTable(this.rows, this.columnWidths);

  /// rows -> cells -> blocks
  final List<List<List<DBlock>>> rows;

  /// Relative widths, one per column.
  final List<double> columnWidths;
}

class DPageBreak extends DBlock {}

class DocxDoc {
  DocxDoc(
    this.blocks, {
    this.pageWidth = 595.3,
    this.pageHeight = 841.9,
    this.marginLeft = 56.7,
    this.marginRight = 56.7,
    this.marginTop = 56.7,
    this.marginBottom = 56.7,
    this.bodySize = 11,
    this.defaultFont = 'calibri',
    this.header = const [],
    this.footer = const [],
    this.headerDist = 35.4,
    this.footerDist = 35.4,
  });

  final List<DBlock> blocks;
  final double pageWidth, pageHeight;
  final double marginLeft, marginRight, marginTop, marginBottom;
  final double bodySize;
  final String defaultFont;

  /// Header and footer of the page. The tokens {PAGE} and {NUMPAGES} are filled in per page.
  final List<DBlock> header, footer;
  final double headerDist, footerDist;

  double get contentWidth => pageWidth - marginLeft - marginRight;
}
