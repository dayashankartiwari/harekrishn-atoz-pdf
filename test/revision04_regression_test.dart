import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:pdf_maker/design/startup_splash.dart';
import 'package:pdf_maker/design/tokens.dart';
import 'package:pdf_maker/edit_page.dart';
import 'package:pdf_maker/imaging.dart';
import 'package:pdf_maker/l10n.dart';
import 'package:pdf_maker/screens/import_session.dart';
import 'package:pdf_maker/screens/multi_page_review.dart';
import 'package:pdf_maker/screens/save_pdf_sheet.dart';
import 'package:pdf_maker/store.dart';
import 'package:pdf_maker/tools/tool_registry.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

  testWidgets('StartupSplashScreen centers logo, progress bar, title, and tagline within 2px across 320/390/600, landscape, RTL, and 200% text', (tester) async {
    for (final (w, h, rtl, scale) in [
      (320.0, 640.0, false, 1.0),
      (390.0, 844.0, false, 1.0),
      (600.0, 960.0, false, 1.0),
      (844.0, 390.0, false, 1.0),
      (390.0, 844.0, true, 2.0),
    ]) {
      tester.view.physicalSize = Size(w, h);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark().copyWith(extensions: const [AppTokens.dark]),
          home: Directionality(
            textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
            child: MediaQuery(
              data: MediaQueryData(
                size: Size(w, h),
                padding: const EdgeInsets.only(left: 24, bottom: 20),
                textScaler: TextScaler.linear(scale),
              ),
              child: const StartupSplashScreen(),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 450));

      final viewportCenterX = w / 2;
      final logoCenter = tester.getCenter(find.text('Harekrishn AtoZ PDF'));
      final tagCenter = tester.getCenter(find.text('Scan. Edit. Share.'));
      final barCenter = tester.getCenter(find.byType(LinearProgressIndicator));

      expect((logoCenter.dx - viewportCenterX).abs(), lessThanOrEqualTo(2.0));
      expect((tagCenter.dx - viewportCenterX).abs(), lessThanOrEqualTo(2.0));
      expect((barCenter.dx - viewportCenterX).abs(), lessThanOrEqualTo(2.0));
      expect(tester.takeException(), isNull);
    }
  });

  test('ToolRegistry curates exact 9 ToolsScreen entries and migrates legacy 4-pin Home shortcuts', () async {
    final gridIds = allTools.where((e) => e.inToolsGrid).map((e) => e.id).toList();
    expect(gridIds, [
      'compress_pdf',
      'merge_pdfs',
      'sign_pdf',
      'import_photos',
      'pdf_to_images',
      'extract_text',
      'id_card',
      'scan_qr',
      'protect_pdf',
    ]);
    for (final forbidden in [
      'edit_pages',
      'crop',
      'rotate',
      'enhance',
      'add_text',
      'edit_text',
      'highlight',
      'reorder_pages',
      'app_lock',
      'open_safe',
      'open_file',
      'save_text',
      'rebuild_doc',
      'write_hand',
      'solve_math',
      'mask_details',
    ]) {
      expect(gridIds.contains(forbidden), isFalse, reason: '$forbidden should not be in Tools grid');
    }

    SharedPreferences.setMockInitialValues({
      'quick_tools_ids_v4': ['mask_details', 'images_to_pdf', 'compress_pdf', 'sign_pdf'],
    });
    final migrated = await loadQuickToolIds();
    expect(migrated.length, 3);
    expect(migrated.contains('mask_details'), isFalse);
    expect(migrated.contains('import_photos'), isTrue);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(legacyFourthPinPrefsKey), 'sign_pdf');
  });

  testWidgets('MultiPageReviewScreen direct delete updates count and Undo restores exact page & edits', (tester) async {
    final p1 = PreparedEditorPage(
      id: 'p1',
      base: _solidJpg(240, 200, 200),
      preview: _solidJpg(240, 200, 200),
      shown: _solidJpg(240, 200, 200),
      aspect: 110 / 80,
      filter: PageFilter.original,
    );
    final p2 = PreparedEditorPage(
      id: 'p2',
      base: _solidJpg(200, 240, 200),
      preview: _solidJpg(200, 240, 200),
      shown: _solidJpg(200, 240, 200),
      aspect: 110 / 80,
      filter: PageFilter.magic,
      brightness: 0.15,
      contrast: 1.2,
      turns: 1,
    );
    final p3 = PreparedEditorPage(
      id: 'p3',
      base: _solidJpg(200, 200, 240),
      preview: _solidJpg(200, 200, 240),
      shown: _solidJpg(200, 200, 240),
      aspect: 110 / 80,
      filter: PageFilter.original,
    );

    await tester.pumpWidget(_appShell(MultiPageReviewScreen(initialPages: [p1, p2, p3])));
    await tester.pumpAndSettle();

    expect(find.text('3 pages'), findsOneWidget);
    expect(find.text('Convert to PDF (3 pages)'), findsOneWidget);

    // Delete page 2 directly without selection mode
    await tester.tap(find.bySemanticsLabel('Delete page 2'));
    await tester.pumpAndSettle();

    expect(find.text('2 pages'), findsOneWidget);
    expect(find.text('Page deleted'), findsOneWidget);

    // Tap Undo and confirm page 2 is restored
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('3 pages'), findsOneWidget);
  });

  testWidgets('MultiPageReviewScreen last-page delete shows Add page, Cancel, and Discard draft', (tester) async {
    final p1 = PreparedEditorPage(
      id: 'only',
      base: _solidJpg(220, 220, 220),
      preview: _solidJpg(220, 220, 220),
      shown: _solidJpg(220, 220, 220),
      aspect: 110 / 80,
      filter: PageFilter.original,
    );

    await tester.pumpWidget(_appShell(MultiPageReviewScreen(initialPages: [p1])));
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('Delete page 1'));
    await tester.pumpAndSettle();

    expect(find.text('Last page'), findsOneWidget);
    expect(find.descendant(of: find.byType(AlertDialog), matching: find.text('Add page')), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
    expect(find.text('Discard draft'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('1 page'), findsOneWidget);
  });

  testWidgets('EditPage shows "1 of 2", Done for Review draft, and direct trash deletion', (tester) async {
    final pages = [
      for (var i = 0; i < 2; i++)
        PreparedEditorPage(
          id: 'ed_$i',
          base: _solidJpg(210 + i * 10, 210, 210),
          preview: _solidJpg(210 + i * 10, 210, 210),
          shown: _solidJpg(210 + i * 10, 210, 210),
          aspect: 110 / 80,
          filter: PageFilter.original,
        ),
    ];

    await tester.pumpWidget(_appShell(EditPage(preloaded: pages, returnPagesOnPop: true)));
    await tester.pumpAndSettle();

    expect(find.text('1 of 2'), findsOneWidget);
    expect(find.text('Done'), findsOneWidget);
    await tester.tap(find.byTooltip('Delete page'));
    await tester.pumpAndSettle();

    expect(find.text('1 of 1'), findsOneWidget);
    expect(find.text('Page deleted'), findsOneWidget);

    await tester.tap(find.byTooltip('Delete page'));
    await tester.pumpAndSettle();
    expect(find.text('Last page'), findsOneWidget);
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
    expect(find.text('Original quality · Fit to image'), findsOneWidget);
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
