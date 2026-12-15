import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/painting.dart' show Rect;
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'mask_match.dart';
import 'pdf_builder.dart';

/// Writing systems the text reader can be set to. Latin covers English.
enum OcrScript {
  latin('English and other Latin', TextRecognitionScript.latin),
  devanagari('Hindi, Marathi (Devanagari)', TextRecognitionScript.devanagiri),
  chinese('Chinese', TextRecognitionScript.chinese),
  japanese('Japanese', TextRecognitionScript.japanese),
  korean('Korean', TextRecognitionScript.korean);

  const OcrScript(this.label, this.mlkit);

  final String label;
  final TextRecognitionScript mlkit;
}

const _scriptKey = 'ocr_script';

Future<OcrScript> loadOcrScript() async {
  final name = (await SharedPreferences.getInstance()).getString(_scriptKey);
  return OcrScript.values.firstWhere((s) => s.name == name, orElse: () => OcrScript.latin);
}

Future<void> saveOcrScript(OcrScript s) async =>
    (await SharedPreferences.getInstance()).setString(_scriptKey, s.name);

/// Reads text from each page image on the device. No network needed.
Future<List<OcrPage>> recognizePages(List<Uint8List> pages, OcrScript script) async {
  final recognizer = TextRecognizer(script: script.mlkit);
  final tmp = await getTemporaryDirectory();
  final out = <OcrPage>[];
  try {
    for (var i = 0; i < pages.length; i++) {
      final file = File('${tmp.path}/ocr_$i.jpg');
      await file.writeAsBytes(pages[i]);
      final size = img.decodeImage(pages[i])!;
      final result = await recognizer.processImage(InputImage.fromFilePath(file.path));
      final lines = <(String, Rect)>[
        for (final b in result.blocks)
          for (final l in b.lines) (l.text, l.boundingBox),
      ];
      out.add(OcrPage(size.width, size.height, lines));
      await file.delete();
    }
  } finally {
    await recognizer.close();
  }
  return out;
}

/// Lines of words with their boxes in pixels, plus the image size. Used to find fields to mask.
Future<(int, int, List<TextLineOfWords>)> recognizeWordLines(Uint8List jpg, OcrScript script) async {
  final recognizer = TextRecognizer(script: script.mlkit);
  final tmp = await getTemporaryDirectory();
  final file = File('${tmp.path}/words.jpg');
  await file.writeAsBytes(jpg);
  try {
    final size = img.decodeImage(jpg)!;
    final result = await recognizer.processImage(InputImage.fromFilePath(file.path));
    final lines = <TextLineOfWords>[
      for (final b in result.blocks)
        for (final l in b.lines)
          TextLineOfWords([
            for (final e in l.elements)
              Word(e.text, Box(e.boundingBox.left, e.boundingBox.top, e.boundingBox.right, e.boundingBox.bottom))
          ])
    ];
    return (size.width, size.height, lines);
  } finally {
    await recognizer.close();
    await file.delete();
  }
}
