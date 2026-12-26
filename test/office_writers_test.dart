import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf_maker/convert/ocr_table.dart';
import 'package:pdf_maker/convert/pptx_writer.dart';
import 'package:pdf_maker/convert/xlsx_writer.dart';

TextSeg _s(String t, double l, double top, double r) => (text: t, l: l, t: top, r: r, b: top + 20);

String _file(Uint8List zip, String name) =>
    utf8.decode(ZipDecoder().decodeBytes(zip).findFile(name)!.content as List<int>);

void main() {
  test('a table with right-aligned numbers is split into rows and columns', () {
    final rows = segmentsToRows([
      _s('Shop Invoice 2026', 100, 40, 500),
      _s('Item', 100, 100, 160), _s('Qty', 420, 100, 460), _s('Price', 600, 100, 660),
      _s('Notebook', 100, 130, 220), _s('2', 440, 130, 460), _s('45.50', 610, 130, 660),
      _s('Pen set', 100, 160, 180), _s('10', 430, 160, 460), _s('120', 625, 160, 660),
    ], 800);
    expect(rows, [
      ['Shop Invoice 2026', '', ''],
      ['Item', 'Qty', 'Price'],
      ['Notebook', '2', '45.50'],
      ['Pen set', '10', '120'],
    ]);
  });

  test('plain lines of text stay one cell per line', () {
    final rows = segmentsToRows([_s('First line', 50, 50, 300), _s('Second line', 50, 80, 320)], 800);
    expect(rows, [['First line'], ['Second line']]);
  });

  test('Excel file holds the text, numbers as numbers, and unique sheet names', () {
    final x = buildXlsx([
      XSheet('Page 1', [['Item', 'Qty'], ['Pen & ink', '3']]),
      XSheet('Page 1', [['a']]),
    ]);
    final wb = _file(x, 'xl/workbook.xml');
    expect(wb, contains('name="Page 1"'));
    expect(wb, contains('name="Page 1 2"'));
    final sheet = _file(x, 'xl/worksheets/sheet1.xml');
    expect(sheet, contains('Pen &amp; ink'));
    expect(sheet, contains('<c r="B2"><v>3</v></c>'));
  });

  test('PowerPoint file has one slide per page and keeps the words as text', () {
    final img = Uint8List.fromList([1, 2, 3]);
    final p = buildPptx([
      PptxSlide(image: img, png: false, width: 2000, height: 1000, lines: [(text: 'A & B', l: 10, t: 10, r: 200, b: 40)]),
      PptxSlide(image: img, png: false, width: 2000, height: 1000),
    ]);
    final a = ZipDecoder().decodeBytes(p);
    expect(a.findFile('ppt/slides/slide1.xml'), isNotNull);
    expect(a.findFile('ppt/slides/slide2.xml'), isNotNull);
    expect(a.findFile('ppt/slides/slide3.xml'), isNull);
    expect(_file(p, 'ppt/slides/slide1.xml'), contains('A &amp; B'));
    expect(_file(p, 'ppt/presentation.xml'), contains('<p:sldSz cx="12192000" cy="6096000"/>'));
  });
}
