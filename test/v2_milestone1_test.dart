import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:pdf_maker/design/tokens.dart';
import 'package:pdf_maker/l10n.dart';
import 'package:pdf_maker/main.dart';
import 'package:pdf_maker/screens/search_screen.dart';
import 'package:pdf_maker/store.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_fonts.dart';

Uint8List _sampleThumb() {
  final im = img.Image(width: 180, height: 240);
  img.fill(im, color: img.ColorRgb8(255, 255, 255));
  // Header accent bar & title block
  img.fillRect(im, x1: 20, y1: 22, x2: 96, y2: 34, color: img.ColorRgb8(67, 56, 224));
  img.fillRect(im, x1: 20, y1: 42, x2: 140, y2: 48, color: img.ColorRgb8(180, 184, 204));
  // Table / invoice rows
  for (var y = 68; y <= 180; y += 22) {
    img.fillRect(im, x1: 20, y1: y, x2: 160, y2: y + 7, color: img.ColorRgb8(210, 214, 228));
  }
  // Signature line at bottom
  img.fillRect(im, x1: 100, y1: 208, x2: 158, y2: 214, color: img.ColorRgb8(90, 96, 128));
  return Uint8List.fromList(img.encodeJpg(im, quality: 90));
}

Widget _v2Shell({
  required Widget child,
  Brightness brightness = Brightness.light,
  double textScale = 1.0,
  TextDirection dir = TextDirection.ltr,
}) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: buildAppTheme(brightness),
    home: Directionality(
      textDirection: dir,
      child: MediaQuery(
        data: MediaQueryData(
          size: const Size(390, 844),
          textScaler: TextScaler.linear(textScale),
        ),
        child: Scaffold(
          backgroundColor: AppTokens.dark.canvas,
          body: Builder(
            builder: (ctx) => ColoredBox(
              color: AppTokens.of(ctx).canvas,
              child: child,
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  late Directory storeDir;

  setUpAll(() async {
    await loadGoldenFonts();
    SharedPreferences.setMockInitialValues({});
    appLang.value = 'en';
    storeDir = await Directory.systemTemp.createTemp('atoz_v2_m1_');
    await Store.initAt(storeDir);

    // Seed V1-format document directory directly on disk
    final v1Dir = Directory('${storeDir.path}/1700000000000001')..createSync();
    File('${v1Dir.path}/p0.jpg').writeAsBytesSync(_sampleThumb());
    File('${v1Dir.path}/doc.pdf').writeAsBytesSync(List<int>.filled(2400, 0x25));
    File('${v1Dir.path}/meta.json').writeAsStringSync(jsonEncode({
      'name': 'Seeded V1 Invoice',
      'created': DateTime(2026, 1, 24, 10, 30).toIso8601String(),
      'pages': 1,
      'text': 'Invoice total 238 KB',
      'locked': false,
      'pageMeta': [
        {'filter': 'original', 'overlays': []}
      ],
    }));

    // Seed a Safe-locked document that must never leak into Recent or Search
    await Store.save(
      name: 'Secret Safe Contract',
      folder: Store.safeFolder,
      pages: [PageSave(_sampleThumb())],
      text: 'Confidential Safe text',
    );

    // Seed a locked normal document that must also be excluded from Search & Recent
    final lockedDoc = await Store.save(
      name: 'Locked Passport',
      folder: '',
      pages: [PageSave(_sampleThumb())],
      text: 'Locked passport secret',
    );
    await Store.setLocked(lockedDoc, true);
  });

  testWidgets('Search excludes Safe and locked documents', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final focus = FocusNode();
    addTearDown(focus.dispose);

    await tester.pumpWidget(_v2Shell(
      child: SearchScreen(
        focusNode: focus,
        bottomClearance: 24,
        onRunTool: (_) {},
        onOpenDoc: (_, {initialPage = 0}) {},
      ),
    ));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'Secret');
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    expect(find.text('Secret Safe Contract'), findsNothing);

    await tester.enterText(find.byType(TextField), 'Locked');
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    expect(find.text('Locked Passport'), findsNothing);

    await tester.enterText(find.byType(TextField), 'Seeded');
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    expect(find.text('Seeded V1 Invoice'), findsOneWidget);
  });

}
