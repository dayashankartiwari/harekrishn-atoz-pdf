import 'dart:io';

import 'package:flutter/services.dart';

bool _loaded = false;

/// Loads the bundled NotoSans font and Flutter's MaterialIcons font into the
/// test binding so golden screenshots render real glyphs instead of Ahem boxes.
Future<void> loadGoldenFonts() async {
  if (_loaded) return;
  _loaded = true;

  final notoFile = File('assets/fonts/NotoSans-Regular.ttf');
  if (notoFile.existsSync()) {
    final bytes = ByteData.sublistView(await notoFile.readAsBytes());
    final noto = FontLoader('NotoSans')..addFont(Future.value(bytes));
    await noto.load();
    final roboto = FontLoader('Roboto')..addFont(Future.value(bytes));
    await roboto.load();
  }

  final iconCandidates = [
    '/Volumes/MacProjects/Development/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    '${Platform.environment['FLUTTER_ROOT'] ?? ''}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  ];
  for (final path in iconCandidates) {
    if (path.isEmpty) continue;
    final f = File(path);
    if (f.existsSync()) {
      final bytes = ByteData.sublistView(await f.readAsBytes());
      final icons = FontLoader('MaterialIcons')..addFont(Future.value(bytes));
      await icons.load();
      break;
    }
  }
}
