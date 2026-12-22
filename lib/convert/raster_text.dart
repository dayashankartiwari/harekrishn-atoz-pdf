import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'doc_model.dart';
import 'docx_to_pdf.dart';

const _headSizes = [20.0, 16.0, 14.0, 12.0, 11.0, 11.0];
const _scale = 2.5; // crisp when zoomed, still a small file

bool _rtl(String s) => RegExp(r'[\u0590-\u08FF]').hasMatch(s);

/// Draws one paragraph with the phone's own text engine, so every script is shaped correctly.
Future<RasterPara?> rasterizePara(DPara p, DocxDoc doc, double maxWidthPt) async {
  final spans = <TextSpan>[
    if (p.listMark != null) TextSpan(text: '${p.listMark}  '),
    for (final r in p.runs)
      TextSpan(
        text: r.text,
        style: TextStyle(
          fontSize: r.size ?? (p.heading > 0 ? _headSizes[(p.heading - 1).clamp(0, 5)] : doc.bodySize),
          fontWeight: r.bold || p.heading > 0 ? FontWeight.w700 : FontWeight.w400,
          fontStyle: r.italic ? FontStyle.italic : FontStyle.normal,
          color: ui.Color(0xFF000000 | (r.color ?? 0)),
          decoration: r.underline ? TextDecoration.underline : null,
          fontFamily: switch (r.font) {
            'cambria' => 'Caladea',
            'sans' => 'LibSans',
            'serif' => 'LibSerif',
            'mono' => 'LibMono',
            _ => 'Carlito',
          },
          fontFamilyFallback: const [
            'NotoSans',
            'NotoSansDevanagari',
            'NotoSansBengali',
            'NotoSansGujarati',
            'NotoSansTamil',
            'NotoSansTelugu',
            'NotoSansArabic',
            'NotoSansSC',
          ],
          height: p.lineHeight == 1.0 ? 1.25 : p.lineHeight * 1.25,
        ),
      ),
  ];
  final plain = p.plain;
  if (plain.trim().isEmpty) return null;
  final width = (maxWidthPt - p.indentLeft).clamp(40.0, 2000.0);
  final tp = TextPainter(
    text: TextSpan(children: spans),
    textDirection: _rtl(plain) ? TextDirection.rtl : TextDirection.ltr,
    textAlign: switch (p.align) {
      DAlign.left => TextAlign.start,
      DAlign.center => TextAlign.center,
      DAlign.right => TextAlign.end,
      DAlign.justify => TextAlign.justify,
    },
  )..layout(maxWidth: width);
  final w = width, h = tp.height.clamp(4.0, 4000.0);
  final rec = ui.PictureRecorder();
  final canvas = ui.Canvas(rec)..scale(_scale);
  tp.paint(canvas, ui.Offset.zero);
  final pic = rec.endRecording();
  final image = await pic.toImage((w * _scale).ceil(), (h * _scale).ceil());
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) return null;
    return RasterPara(data.buffer.asUint8List(), w, h);
  } finally {
    image.dispose();
    pic.dispose();
    tp.dispose();
  }
}
