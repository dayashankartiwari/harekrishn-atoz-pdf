import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:pdf_maker/crop_page.dart';
import 'package:pdf_maker/design/tokens.dart';
import 'package:pdf_maker/doc_detect.dart';
import 'package:pdf_maker/edit_page.dart';
import 'package:pdf_maker/imaging.dart';
import 'package:pdf_maker/l10n.dart';
import 'package:pdf_maker/screens/import_session.dart';
import 'package:pdf_maker/screens/multi_page_review.dart';
import 'package:pdf_maker/screens/save_pdf_sheet.dart';
import 'package:pdf_maker/store.dart';
import 'package:pdf_maker/viewer_page.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Uint8List _syntheticPage({
  required (int, int, int) borderRgb,
  required (int, int, int) innerRgb,
}) {
  final im = img.Image(width: 240, height: 320);
  img.fill(im, color: img.ColorRgb8(borderRgb.$1, borderRgb.$2, borderRgb.$3));
  img.fillRect(
    im,
    x1: 36,
    y1: 36,
    x2: 204,
    y2: 284,
    color: img.ColorRgb8(innerRgb.$1, innerRgb.$2, innerRgb.$3),
  );
  return Uint8List.fromList(img.encodeJpg(im, quality: 88));
}

Widget _appShell(Widget home) {
  return MaterialApp(
    theme: ThemeData.dark().copyWith(extensions: const [AppTokens.dark]),
    home: home,
  );
}

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    appLang.value = 'en';
    final tmp = await Directory.systemTemp.createTemp('atoz_rev05_1_');
    await Store.initAt(tmp);
  });

  testWidgets(
    'Rev 05.1 mandatory 14-point lifecycle: 4-page crop advance/restore, zero-edit Done, Review reorder/delete/Undo, Save PDF, Viewer -> Home with zero leftover routes, and cancel draft preservation',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final pages = [
        _syntheticPage(borderRgb: (220, 40, 40), innerRgb: (245, 210, 210)),
        _syntheticPage(borderRgb: (40, 190, 40), innerRgb: (210, 245, 210)),
        _syntheticPage(borderRgb: (40, 80, 230), innerRgb: (210, 220, 245)),
        _syntheticPage(borderRgb: (200, 160, 40), innerRgb: (245, 240, 210)),
      ];

      Future<void> pumpReal([int steps = 12]) async {
        for (var i = 0; i < steps; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
          await tester.pump(const Duration(milliseconds: 25));
        }
      }

      // Root Home stub that launches ImportSessionPage
      await tester.pumpWidget(
        _appShell(
          Builder(
            builder: (ctx) => Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () => Navigator.push<void>(
                    ctx,
                    MaterialPageRoute(
                      builder: (_) => ImportSessionPage(
                        loadImages: () async => pages,
                      ),
                    ),
                  ),
                  child: const Text('HomeRootLaunch'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('HomeRootLaunch'));
      for (var i = 0; i < 30; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        await tester.pump(const Duration(milliseconds: 30));
        if (find.text('Crop · 1 of 4').evaluate().isNotEmpty) break;
      }
      await pumpReal();

      // 1 & 2. Four images with different crops + automatic advancement on confirmation tick
      expect(find.text('Crop · 1 of 4'), findsOneWidget);
      expect(find.text('Skip all'), findsOneWidget);

      const quad1 = Quad((0.15, 0.15), (0.85, 0.15), (0.85, 0.85), (0.15, 0.85));
      const quad2 = Quad((0.20, 0.20), (0.80, 0.20), (0.80, 0.80), (0.20, 0.80));
      const quad3 = Quad((0.25, 0.25), (0.75, 0.25), (0.75, 0.75), (0.25, 0.75));
      const quad4 = Quad((0.12, 0.18), (0.88, 0.18), (0.88, 0.82), (0.12, 0.82));

      tester.widget<CropView>(find.byType(CropView)).onQuadChanged?.call(quad1);
      await tester.tap(find.byIcon(Icons.check_rounded));
      await pumpReal();
      expect(find.text('Crop · 2 of 4'), findsOneWidget);

      // 3. Swipe back to page 1 and verify confirmed crop is restored
      await tester.fling(find.byType(CropView), const Offset(300, 0), 900);
      await pumpReal();
      expect(find.text('Crop · 1 of 4'), findsOneWidget);
      expect(tester.widget<CropView>(find.byType(CropView)).initialQuad?.tl.$1, closeTo(0.15, 0.01));

      // Advance back through 1 -> 2 -> 3 -> 4
      await tester.tap(find.byIcon(Icons.check_rounded));
      await pumpReal();
      expect(find.text('Crop · 2 of 4'), findsOneWidget);
      tester.widget<CropView>(find.byType(CropView)).onQuadChanged?.call(quad2);
      await tester.tap(find.byIcon(Icons.check_rounded));
      await pumpReal();
      expect(find.text('Crop · 3 of 4'), findsOneWidget);
      tester.widget<CropView>(find.byType(CropView)).onQuadChanged?.call(quad3);
      await tester.tap(find.byIcon(Icons.check_rounded));
      await pumpReal();
      expect(find.text('Crop · 4 of 4'), findsOneWidget);
      tester.widget<CropView>(find.byType(CropView)).onQuadChanged?.call(quad4);

      // 4. Final tick opens Filters (EditPage)
      await tester.tap(find.byIcon(Icons.check_rounded));
      for (var i = 0; i < 35; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        await tester.pump(const Duration(milliseconds: 30));
        if (find.byType(EditPage).evaluate().isNotEmpty) break;
      }
      await pumpReal(6);
      expect(find.byType(EditPage), findsOneWidget);

      // 5. Done without making any edits -> opens MultiPageReviewScreen immediately
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.byType(MultiPageReviewScreen), findsOneWidget);
      expect(find.text('4 pages'), findsOneWidget);

      // 6 & 7. Reopen page 1 from Review, apply Grayscale filter, tap Done -> returns to existing Review
      await tester.tap(
        find.descendant(of: find.byType(MultiPageReviewScreen), matching: find.byType(Image)).first,
      );
      await tester.pumpAndSettle();
      expect(find.byType(EditPage), findsOneWidget);
      await tester.tap(find.text('Grayscale'));
      await pumpReal(8);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.byType(MultiPageReviewScreen), findsOneWidget);

      // 8. Long-press thumbnail reorder (drag tile 0 to tile 1)
      final tile0 = tester.getCenter(find.text('1').first);
      final tile1 = tester.getCenter(find.text('2').first);
      final gesture = await tester.startGesture(tile0);
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 120));
      await gesture.moveTo(tile1);
      await tester.pump(const Duration(milliseconds: 120));
      await gesture.up();
      await tester.pumpAndSettle();

      // 9. Delete page 1 and Undo -> restores count 4 -> 3 -> 4
      await tester.tap(find.byIcon(Icons.delete_outline_rounded).first);
      await tester.pumpAndSettle();
      expect(find.text('3 pages'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(find.text('4 pages'), findsOneWidget);

      // 14. Open Save PDF and cancel -> preserves editable draft
      await tester.tap(find.byIcon(Icons.picture_as_pdf_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Close').last);
      await tester.pumpAndSettle();
      expect(find.byType(MultiPageReviewScreen), findsOneWidget);
      expect(find.text('4 pages'), findsOneWidget);

      // 10. Save PDF -> verify actual PDF output & ViewerPage
      await tester.tap(find.byIcon(Icons.picture_as_pdf_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      for (var i = 0; i < 180; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
        await tester.pump(const Duration(milliseconds: 40));
        if (find.byType(ViewerPage).evaluate().isNotEmpty) break;
      }
      await pumpReal(5);
      expect(
        find.byType(ViewerPage),
        findsOneWidget,
        reason: 'Still visible: Save=${find.text('Save').evaluate().length}, '
            'Review=${find.byType(MultiPageReviewScreen).evaluate().length}, '
            'SnackBar=${find.byType(SnackBar).evaluate().length}, '
            'Home=${find.text('HomeRootLaunch').evaluate().length}',
      );

      final savedDocs = Store.all();
      expect(savedDocs, isNotEmpty);
      expect(savedDocs.first.pages, 4);
      expect(savedDocs.first.pdf.existsSync(), isTrue);
      expect(savedDocs.first.pdf.lengthSync(), greaterThan(500));

      // 11 & 12. Back from Viewer returns directly to HomeRootLaunch with zero Crop/Edit/Review left
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('HomeRootLaunch'), findsOneWidget);
      expect(find.byType(CropView), findsNothing);
      expect(find.byType(EditPage), findsNothing);
      expect(find.byType(MultiPageReviewScreen), findsNothing);
      expect(find.byType(ViewerPage), findsNothing);
    },
  );

  testWidgets(
    'Rev 05.1 SavePdfSheet keeps keyboard closed by default and dismisses focus when changing PDF options',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        _appShell(
          Builder(
            builder: (ctx) => Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () => showSavePdfSheet(
                    ctx,
                    initialName: 'TestDoc',
                    pageCount: 2,
                  ),
                  child: const Text('OpenSave'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('OpenSave'));
      await tester.pumpAndSettle();

      bool textFieldFocused() => tester
          .widgetList<EditableText>(find.byType(EditableText))
          .any((e) => e.focusNode.hasFocus);

      // Keyboard closed by default (no focus on EditableText)
      expect(textFieldFocused(), isFalse);

      // Tap name field to focus it
      await tester.tap(find.byType(TextField).first);
      await tester.pump();
      expect(textFieldFocused(), isTrue);

      // Expand PDF options -> dismisses keyboard
      await tester.tap(find.text('PDF options'));
      await tester.pumpAndSettle();
      expect(textFieldFocused(), isFalse);

      // Focus name again, then tap A4 -> dismisses keyboard
      await tester.tap(find.byType(TextField).first);
      await tester.pump();
      expect(textFieldFocused(), isTrue);
      await tester.tap(find.text('A4'));
      await tester.pump();
      expect(textFieldFocused(), isFalse);

      // Tap Small chip -> stays unfocused
      await tester.tap(find.text('Small'));
      await tester.pump();
      expect(textFieldFocused(), isFalse);

      // Tap Custom -> shows numeric keyboard field & presets
      await tester.tap(find.text('Custom'));
      await tester.pumpAndSettle();
      expect(find.text('200 KB'), findsOneWidget);
    },
  );

  testWidgets('Rev 05.1 captures Review, Save, and Viewer screenshots', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final pBytes = _syntheticPage(borderRgb: (210, 220, 235), innerRgb: (250, 250, 252));
    final prepared = [
      PreparedEditorPage(
        id: 'g1',
        title: 'Page 1',
        base: pBytes,
        preview: pBytes,
        shown: pBytes,
        aspect: 320 / 240,
        filter: PageFilter.original,
      ),
      PreparedEditorPage(
        id: 'g2',
        title: 'Page 2',
        base: pBytes,
        preview: pBytes,
        shown: pBytes,
        aspect: 320 / 240,
        filter: PageFilter.original,
      ),
    ];

    // 1. Multi-page Review screenshot
    await tester.pumpWidget(
      _appShell(
        MultiPageReviewScreen(
          initialPages: prepared,
          initialName: 'Invoice 2026',
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/rev05_1_review_dark.png'));

    // 2. Save PDF sheet screenshot
    await tester.tap(find.byIcon(Icons.picture_as_pdf_rounded));
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/rev05_1_save_dark.png'));
    await tester.tap(find.byTooltip('Close').last);
    await tester.pumpAndSettle();

    // 3. Viewer screenshot
    final doc = await tester.runAsync(
      () => Store.save(
        name: 'Invoice 2026',
        folder: '',
        pages: [
          PageSave(pBytes, base: pBytes, filter: PageFilter.original),
          PageSave(pBytes, base: pBytes, filter: PageFilter.original),
        ],
      ),
    );
    await tester.pumpWidget(_appShell(ViewerPage(doc: doc!)));
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump(const Duration(milliseconds: 25));
    }
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/rev05_1_viewer_dark.png'));
  });
}
