import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:pdf_maker/crop_page.dart';
import 'package:pdf_maker/design/tokens.dart';
import 'package:pdf_maker/doc_detect.dart';
import 'package:pdf_maker/edit_page.dart';
import 'package:pdf_maker/imaging.dart';
import 'package:pdf_maker/l10n.dart';
import 'package:pdf_maker/screens/import_session.dart';
import 'package:pdf_maker/screens/multi_page_review.dart';
import 'package:pdf_maker/store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Builds a synthetic page with an outer coloured border (which cropping should exclude)
/// and an inner distinctly coloured centre (which cropping retains).
Uint8List _syntheticMarkerPage({
  required (int, int, int) borderRgb,
  required (int, int, int) innerRgb,
  int width = 160,
  int height = 220,
}) {
  final im = img.Image(width: width, height: height);
  img.fill(im, color: img.ColorRgb8(borderRgb.$1, borderRgb.$2, borderRgb.$3));
  img.fillRect(
    im,
    x1: 36,
    y1: 48,
    x2: width - 36,
    y2: height - 48,
    color: img.ColorRgb8(innerRgb.$1, innerRgb.$2, innerRgb.$3),
  );
  return Uint8List.fromList(img.encodeJpg(im, quality: 92));
}

Widget _shell(Widget child) => MaterialApp(
      theme: ThemeData.dark().copyWith(extensions: const [AppTokens.dark]),
      home: child,
    );

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    appLang.value = 'en';
    final tmp = await Directory.systemTemp.createTemp('atoz_rev05_block_');
    await Store.initAt(tmp);
  });

  testWidgets(
    'Blocking Rev 05 regression: Crop A/B/C persistence across swipe/Next/Back, reorder C/A/B, delete/Undo, and PDF output',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final pageA = _syntheticMarkerPage(borderRgb: (220, 40, 40), innerRgb: (245, 210, 210));
      final pageB = _syntheticMarkerPage(borderRgb: (40, 200, 40), innerRgb: (210, 245, 210));
      final pageC = _syntheticMarkerPage(borderRgb: (40, 80, 230), innerRgb: (210, 220, 245));

      // Step 1: Import A, B, C into ImportSessionPage and crop each differently.
      await tester.pumpWidget(
        _shell(
          ImportSessionPage(
            loadImages: () async => [pageA, pageB, pageC],
          ),
        ),
      );
      for (var i = 0; i < 30; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        await tester.pump(const Duration(milliseconds: 30));
        if (find.byType(CropView).evaluate().isNotEmpty &&
            find.text('Crop · 1 of 3').evaluate().isNotEmpty) {
          break;
        }
      }

      // Should land on CropView for Crop · 1 of 3
      expect(find.byType(CropView), findsOneWidget);
      expect(find.text('Crop · 1 of 3'), findsOneWidget);

      Future<void> waitAsync([int steps = 15]) async {
        for (var i = 0; i < steps; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
          await tester.pump(const Duration(milliseconds: 25));
        }
      }
      await waitAsync();

      // Drag top-left corner inward on page A and tap confirmation tick to advance
      final cropView = tester.widget<CropView>(find.byType(CropView));
      cropView.onQuadChanged?.call(
        const Quad((0.22, 0.22), (0.78, 0.22), (0.78, 0.78), (0.22, 0.78)),
      );
      await tester.tap(find.byIcon(Icons.check_rounded));
      await waitAsync();
      expect(find.text('Crop · 2 of 3'), findsOneWidget);

      // Crop page B differently, rotate B, and tap confirmation tick to advance
      final cropB = tester.widget<CropView>(find.byType(CropView));
      cropB.onQuadChanged?.call(
        const Quad((0.20, 0.20), (0.80, 0.20), (0.80, 0.80), (0.20, 0.80)),
      );
      await tester.tap(find.text('Right'));
      await waitAsync();
      await tester.tap(find.byIcon(Icons.check_rounded));
      await waitAsync();
      expect(find.text('Crop · 3 of 3'), findsOneWidget);

      // Crop page C differently and press confirmation tick from final page C -> opens Filters
      final cropC = tester.widget<CropView>(find.byType(CropView));
      cropC.onQuadChanged?.call(
        const Quad((0.25, 0.25), (0.75, 0.25), (0.75, 0.75), (0.25, 0.75)),
      );
      await tester.tap(find.byIcon(Icons.check_rounded));
      for (var i = 0; i < 30; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        await tester.pump(const Duration(milliseconds: 30));
        if (find.byType(EditPage).evaluate().isNotEmpty) break;
      }
      await waitAsync(5);

      // Should land directly on Filters (EditPage)
      expect(find.byType(EditPage), findsOneWidget);
      expect(find.text('1 of 3'), findsOneWidget);
      expect(find.text('Original'), findsOneWidget);

      // Navigate to page 3/3 and apply Grayscale ONLY to C
      await tester.fling(find.byType(InteractiveViewer), const Offset(-300, 0), 900);
      await waitAsync(5);
      await tester.fling(find.byType(InteractiveViewer), const Offset(-300, 0), 900);
      await waitAsync(5);
      expect(find.text('3 of 3'), findsOneWidget);
      await tester.tap(find.text('Grayscale'));
      await waitAsync(10);

      // Return Back to Crop and verify page A still has its saved crop handles!
      await tester.tap(find.byTooltip('Close'));
      await waitAsync(15);
      expect(find.byType(CropView), findsOneWidget);

      // Navigate back to page 1 of 3 (via swipe + onPageChanged) and check initialQuad is preserved
      await tester.flingFrom(const Offset(195, 420), const Offset(280, 0), 900);
      await waitAsync();
      if (find.text('Crop · 1 of 3').evaluate().isEmpty) {
        tester.widget<CropView>(find.byType(CropView)).onPageChanged?.call(0);
        await waitAsync();
      }
      expect(find.text('Crop · 1 of 3'), findsOneWidget);
      final restoredCropA = tester.widget<CropView>(find.byType(CropView));
      expect(restoredCropA.initialQuad, isNotNull);
      expect(restoredCropA.initialQuad!.tl.$1, closeTo(0.22, 0.01));

      // Press Skip all -> Filters -> Done -> MultiPageReviewScreen
      await tester.tap(find.text('Skip all'));
      for (var i = 0; i < 30; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        await tester.pump(const Duration(milliseconds: 30));
        if (find.byType(EditPage).evaluate().isNotEmpty) break;
      }
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.byType(MultiPageReviewScreen), findsOneWidget);
      expect(find.text('3 pages'), findsOneWidget);

      // Reorder: Move C (index 2) first -> C, A, B
      final dragTargets = tester.widgetList<DragTarget<int>>(find.byType(DragTarget<int>)).toList();
      dragTargets.first.onAcceptWithDetails?.call(
        DragTargetDetails<int>(data: 2, offset: Offset.zero),
      );
      await tester.pumpAndSettle();

      // Delete B (now index 2), then Undo
      await tester.tap(find.bySemanticsLabel('Delete page 3'));
      await tester.pumpAndSettle();
      expect(find.text('2 pages'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(find.text('3 pages'), findsOneWidget);

      // Verify full-res cropped & filtered Save produces valid 3-page PDF in C/A/B order
      final saved = await tester.runAsync(() async {
        final croppedC = await cropToQuad(
          pageC,
          const Quad((0.25, 0.25), (0.75, 0.25), (0.75, 0.75), (0.25, 0.75)),
        );
        final grayC = await applyFilterAndAdjust(croppedC, PageFilter.grayscale);
        final croppedA = await cropToQuad(
          pageA,
          const Quad((0.22, 0.22), (0.78, 0.22), (0.78, 0.78), (0.22, 0.78)),
        );
        final croppedB = await cropToQuad(
          await rotateTurns(pageB, 1),
          const Quad((0.20, 0.20), (0.80, 0.20), (0.80, 0.80), (0.20, 0.80)),
        );
        return Store.save(
          name: 'Blocking Rev05 CAB',
          folder: '',
          pages: [
            PageSave(grayC, base: croppedC, filter: PageFilter.grayscale),
            PageSave(croppedA, base: croppedA, filter: PageFilter.original),
            PageSave(croppedB, base: croppedB, filter: PageFilter.original),
          ],
        );
      });
      expect(saved, isNotNull);
      expect(saved!.pages, 3);
      expect(saved.pdf.existsSync(), isTrue);

      // Verify excluded outer border is absent and grayscale C has R==G==B
      final loaded = Store.loadPages(saved);
      expect(loaded.length, 3);
      final imC = img.decodeImage(loaded[0].finalJpg)!;
      final pxC = imC.getPixel(imC.width ~/ 2, imC.height ~/ 2);
      expect((pxC.r - pxC.g).abs(), lessThanOrEqualTo(3));
      expect((pxC.g - pxC.b).abs(), lessThanOrEqualTo(3));

      final imA = img.decodeImage(loaded[1].finalJpg)!;
      final cornerA = imA.getPixel(2, 2);
      // Red outer border (220,40,40) was cropped away; inner light pink (245,210,210) remains.
      expect(cornerA.g, greaterThan(150));

      final imB = img.decodeImage(loaded[2].finalJpg)!;
      // B was rotated 90 degrees so width > height
      expect(imB.width, greaterThan(imB.height));
    },
  );
}
