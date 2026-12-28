import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pdf_maker/convert/doc_model.dart';
import 'package:pdf_maker/convert/page_layout.dart';
import 'package:pdf_maker/convert/text_blocks.dart';

void main() {
  test('picture tiles that touch become one picture; a page-sized box is dropped', () {
    final boxes = mergePictureBoxes([
      [100, 100, 400, 130],
      [100, 130, 400, 300],
      [10, 10, 590, 830],
    ], 595, 842);
    expect(boxes.length, 1);
    expect(boxes.first, [100, 100, 400, 300]);
  });

  test('text lying on a picture is not repeated as text and no table is made from it', () {
    final pics = [PicRegion(100, 200, 400, 400, Uint8List(0))];
    final pieces = [
      LineBox('1. Install the server.', 100, 100, 300, 112),
      for (var r = 0; r < 5; r++) ...[
        LineBox('Name', 110, 210 + r * 20.0, 150, 220 + r * 20.0),
        LineBox('Date modified', 220, 210 + r * 20.0, 300, 220 + r * 20.0),
        LineBox('Type', 330, 210 + r * 20.0, 360, 220 + r * 20.0),
      ],
      LineBox('2. Run it.', 100, 420, 200, 432),
    ];
    final blocks = layoutPage(pieces, 595, pics);
    expect(blocks.whereType<DTable>(), isEmpty);
    expect(blocks.whereType<DImage>().length, 1);
    final text = blocks.whereType<DPara>().map((p) => p.plain).join('|');
    expect(text, '1. Install the server.|2. Run it.');
  });

  test('two columns of text are read left column first, then right column', () {
    final p = <LineBox>[LineBox('Annual Report', 60, 40, 540, 64)];
    for (var i = 0; i < 6; i++) {
      p.add(LineBox('Left column line ${i + 1} with some words in it', 60, 100 + i * 14.0, 280, 110 + i * 14.0));
      p.add(LineBox('Right column line ${i + 1} with some words in it', 320, 100 + i * 14.0, 540, 110 + i * 14.0));
    }
    final blocks = layoutPage(p, 595, []);
    expect(blocks.whereType<DTable>(), isEmpty);
    final paras = blocks.whereType<DPara>().map((x) => x.plain).toList();
    expect(paras.length, 3);
    expect(paras[1].startsWith('Left column line 1'), isTrue);
    expect(paras[1].endsWith('line 6 with some words in it'), isTrue);
    expect(paras[2].startsWith('Right column line 1'), isTrue);
  });
}
