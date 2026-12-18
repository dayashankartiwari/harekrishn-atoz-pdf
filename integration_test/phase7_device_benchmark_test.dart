import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdf_maker/crop_page.dart';
import 'package:pdf_maker/edit_page.dart';
import 'package:pdf_maker/imaging.dart';
import 'package:pdf_maker/l10n.dart';
import 'package:pdf_maker/main.dart';
import 'package:pdf_maker/ocr.dart' show OcrScript, recognizePages;
import 'package:pdf_maker/pdf_builder.dart';
import 'package:pdf_maker/screens/import_session.dart';
import 'package:pdf_maker/screens/multi_page_review.dart';
import 'package:pdf_maker/store.dart';
import 'package:pdf_maker/viewer_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

Uint8List _makePhoto(int w, int h, int seed) {
  final im = img.Image(width: w, height: h);
  img.fill(im, color: img.ColorRgb8(245, 247, 250));
  img.fillRect(
    im,
    x1: (w * 0.08).round(),
    y1: (h * 0.08).round(),
    x2: (w * 0.92).round(),
    y2: (h * 0.16).round(),
    color: img.ColorRgb8(24 + seed * 15, 58, 138),
  );
  for (var y = (h * 0.22).round(); y < (h * 0.85).round(); y += (h * 0.06).round()) {
    img.fillRect(
      im,
      x1: (w * 0.10).round(),
      y1: y,
      x2: (w * 0.85).round(),
      y2: y + (h * 0.015).round(),
      color: img.ColorRgb8(110, 125, 145),
    );
  }
  return Uint8List.fromList(img.encodeJpg(im, quality: 88));
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final createdIds = <String>[];

  tearDownAll(() async {
    for (final d in Store.all()) {
      if (createdIds.contains(d.id) || d.name.startsWith('P7Test_')) {
        await Store.delete(d);
      }
    }
  });

  testWidgets('Phase 7 Physical Device E2E Workflow & Performance Benchmarks', (tester) async {
    await Store.init();
    final prefs = await SharedPreferences.getInstance();
    final frameTimings = <FrameTiming>[];
    void onTimings(List<FrameTiming> t) => frameTimings.addAll(t);
    SchedulerBinding.instance.addTimingsCallback(onTimings);

    // 1. Measure app launch to interactive Home/Files
    final swStartup = Stopwatch()..start();
    await tester.pumpWidget(HarekrishnApp(prefs: prefs));
    await tester.pumpAndSettle(const Duration(seconds: 3));
    swStartup.stop();

    // 2. Measure 12MP single-image preview, crop, and filter switching
    final jpg12Mp = _makePhoto(4000, 3000, 0);
    final jpgStd = _makePhoto(1200, 1600, 1);

    final swPreview = Stopwatch()..start();
    final preview = await makePreview(jpg12Mp, 1280);
    swPreview.stop();
    expect(preview.isNotEmpty, isTrue);

    final filterTimings = <String, int>{};
    for (final f in [PageFilter.magic, PageFilter.grayscale, PageFilter.blackWhite, PageFilter.clean]) {
      final sw = Stopwatch()..start();
      final out = await applyFilter(preview, f);
      sw.stop();
      expect(out.isNotEmpty, isTrue);
      filterTimings[f.name] = sw.elapsedMilliseconds;
    }

    // 3. Measure PDF creation for 1, 3, 5, 10, 20 photos (incl. 1x 12MP)
    final pdfBuildMs = <int, int>{};
    final pdfBuildKb = <int, int>{};
    Uint8List? sampleThreePdf;
    for (final count in [1, 3, 5, 10, 20]) {
      final pages = <Uint8List>[jpg12Mp, for (var i = 1; i < count; i++) jpgStd];
      final sw = Stopwatch()..start();
      final pdfBytes = await buildPdf(pages, pageSize: PdfPageSizeMode.a4);
      sw.stop();
      expect(pdfBytes.isNotEmpty, isTrue);
      pdfBuildMs[count] = sw.elapsedMilliseconds;
      pdfBuildKb[count] = (pdfBytes.length / 1024).round();
      if (count == 3) sampleThreePdf = pdfBytes;
    }

    // 4. OCR disabled vs OCR enabled benchmark on a single page
    final swOcrOff = Stopwatch()..start();
    final pdfOcrOff = await buildPdf([jpgStd]);
    swOcrOff.stop();
    expect(pdfOcrOff.isNotEmpty, isTrue);

    int? ocrRecognizeMs;
    int? pdfOcrOnMs;
    String ocrStatus = 'ok';
    try {
      final swRec = Stopwatch()..start();
      final ocrPages = await recognizePages([jpgStd], OcrScript.latin);
      swRec.stop();
      ocrRecognizeMs = swRec.elapsedMilliseconds;
      final swBuildOcr = Stopwatch()..start();
      final pdfOcrOn = await buildPdf([jpgStd], ocr: ocrPages);
      swBuildOcr.stop();
      expect(pdfOcrOn.isNotEmpty, isTrue);
      pdfOcrOnMs = swBuildOcr.elapsedMilliseconds;
    } catch (e) {
      ocrStatus = 'error: $e';
    }

    // 5. Measure Store.save & PDF opening latency
    final swSave = Stopwatch()..start();
    final savedDoc = await Store.save(
      name: 'P7Test_Bench_${DateTime.now().millisecondsSinceEpoch}',
      folder: '',
      pages: [for (var i = 0; i < 3; i++) PageSave(jpgStd)],
      rawPdfBytes: sampleThreePdf,
      sourceKind: 'pdf',
    );
    swSave.stop();
    createdIds.add(savedDoc.id);

    // 6. Measure interactive Import -> Crop confirm -> Filters -> Review -> Viewer
    final navKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navKey,
        home: ImportSessionPage(
          loadImages: () async => [jpgStd, jpgStd],
        ),
      ),
    );
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(find.byType(CropView), findsOneWidget);

    final swCropConfirm = Stopwatch()..start();
    final tickFinder = find.byIcon(Icons.check_rounded).last;
    await tester.tap(tickFinder);
    await tester.pumpAndSettle(const Duration(seconds: 1));
    await tester.tap(find.byIcon(Icons.check_rounded).last);
    await tester.pumpAndSettle(const Duration(seconds: 2));
    swCropConfirm.stop();

    expect(find.byType(EditPage), findsOneWidget);
    final swEditorToReview = Stopwatch()..start();
    await tester.tap(find.text(t('done')));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    swEditorToReview.stop();
    expect(find.byType(MultiPageReviewScreen), findsOneWidget);

    // Measure PDF opening in ViewerPage
    final swOpenPdf = Stopwatch()..start();
    navKey.currentState!.push(
      MaterialPageRoute<void>(builder: (_) => ViewerPage(doc: savedDoc)),
    );
    await tester.pumpAndSettle(const Duration(seconds: 2));
    swOpenPdf.stop();
    expect(find.byType(ViewerPage), findsOneWidget);

    SchedulerBinding.instance.removeTimingsCallback(onTimings);
    final maxRssMb = (ProcessInfo.maxRss / (1024 * 1024)).toStringAsFixed(1);
    final curRssMb = (ProcessInfo.currentRss / (1024 * 1024)).toStringAsFixed(1);

    var maxBuildMs = 0.0;
    var maxRasterMs = 0.0;
    var jankyFrames = 0;
    for (final ft in frameTimings) {
      final b = ft.buildDuration.inMicroseconds / 1000.0;
      final r = ft.rasterDuration.inMicroseconds / 1000.0;
      if (b > maxBuildMs) maxBuildMs = b;
      if (r > maxRasterMs) maxRasterMs = r;
      if (b + r > 16.67) jankyFrames++;
    }

    // ignore: avoid_print
    print(
      'PHASE7_DEVICE_METRICS '
      'platform=${Platform.operatingSystem} '
      'startupMs=${swStartup.elapsedMilliseconds} '
      'preview12MpMs=${swPreview.elapsedMilliseconds} '
      'filtersMs=$filterTimings '
      'crop2PagesMs=${swCropConfirm.elapsedMilliseconds} '
      'editorToReviewMs=${swEditorToReview.elapsedMilliseconds} '
      'pdfBuildMs=$pdfBuildMs '
      'pdfBuildKb=$pdfBuildKb '
      'ocrOffBuildMs=${swOcrOff.elapsedMilliseconds} '
      'ocrStatus=$ocrStatus '
      'ocrRecognizeMs=$ocrRecognizeMs '
      'ocrOnBuildMs=$pdfOcrOnMs '
      'storeSaveMs=${swSave.elapsedMilliseconds} '
      'viewerOpenMs=${swOpenPdf.elapsedMilliseconds} '
      'curRssMb=$curRssMb '
      'maxRssMb=$maxRssMb '
      'frames=${frameTimings.length} '
      'jankyFrames=$jankyFrames '
      'maxBuildMs=${maxBuildMs.toStringAsFixed(2)} '
      'maxRasterMs=${maxRasterMs.toStringAsFixed(2)}',
    );
    expect(binding.reportData == null, isFalse);
  });
}
