import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:pdf_maker/design/tokens.dart';
import 'package:pdf_maker/imaging.dart';
import 'package:pdf_maker/l10n.dart';
import 'package:pdf_maker/screens/save_pdf_sheet.dart';
import 'package:pdf_maker/store.dart';

Uint8List _solidJpg(int r, int g, int b) {
  final im = img.Image(width: 80, height: 110);
  img.fill(im, color: img.ColorRgb8(r, g, b));
  return Uint8List.fromList(img.encodeJpg(im, quality: 85));
}

Widget _appShell(Widget child) => MaterialApp(
      theme: ThemeData.dark().copyWith(extensions: const [AppTokens.dark]),
      home: child,
    );

void main() {
  setUpAll(() async {
    appLang.value = 'en';
    final tmp = await Directory.systemTemp.createTemp('atoz_rev04_1_test_');
    await Store.initAt(tmp);
  });

  testWidgets('SavePdfSheet displays compact fields and Store.save increments revision', (tester) async {
    SavePdfOptions? captured;
    await tester.pumpWidget(_appShell(
      Builder(
        builder: (ctx) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () async {
                captured = await showSavePdfSheet(
                  ctx,
                  initialName: 'Invoice',
                  pageCount: 2,
                );
              },
              child: const Text('Open Save'),
            ),
          ),
        ),
      ),
    ));

    await tester.tap(find.text('Open Save'));
    await tester.pumpAndSettle();

    expect(find.text('Save PDF'), findsOneWidget);
    expect(find.text('2 pages · My Files'), findsOneWidget);
    expect(find.text('PDF options'), findsOneWidget);
    expect(find.text('Recommended · Fit to image'), findsOneWidget);
    expect(find.text('Save'), findsOneWidget);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(captured?.name, 'Invoice');
    expect(captured?.runOcr, isFalse);

    final beforeRev = Store.revision.value;
    final doc = await tester.runAsync(() => Store.save(
          name: 'Rev04_1 Test Doc',
          folder: '',
          pages: [PageSave(_solidJpg(230, 230, 230), filter: PageFilter.original)],
        ));
    expect(doc, isNotNull);
    expect(Store.revision.value, greaterThan(beforeRev));
  });
}
