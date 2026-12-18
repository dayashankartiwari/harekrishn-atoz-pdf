import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart' as pw_pdf;
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf_maker/crop_page.dart';
import 'package:pdf_maker/design/startup_splash.dart';
import 'package:pdf_maker/edit_page.dart';
import 'package:pdf_maker/export_dialog.dart';
import 'package:pdf_maker/imaging.dart';
import 'package:pdf_maker/l10n.dart';
import 'package:pdf_maker/main.dart';
import 'package:pdf_maker/onboarding.dart' show appTheme;
import 'package:pdf_maker/pdf_builder.dart';
import 'package:pdf_maker/pdf_ops/pdf_engine.dart';
import 'package:pdf_maker/pdf_ops/pdf_save_helper.dart';
import 'package:pdf_maker/screens/import_session.dart';
import 'package:pdf_maker/screens/multi_page_review.dart';
import 'package:pdf_maker/screens/reorder_pdf_screen.dart';
import 'package:pdf_maker/screens/save_pdf_sheet.dart';
import 'package:pdf_maker/screens/split_pdf_screen.dart';
import 'package:pdf_maker/screens/watermark_screen.dart';
import 'package:pdf_maker/store.dart';
import 'package:pdf_maker/viewer_page.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:shared_preferences/shared_preferences.dart';

Uint8List _samplePhoto(int seed, {int width = 800, int height = 1040}) {
  final im = img.Image(width: width, height: height);
  img.fill(im, color: img.ColorRgb8(248, 249, 252));
  final accent = switch (seed % 3) {
    0 => img.ColorRgb8(67, 56, 224),
    1 => img.ColorRgb8(15, 118, 110),
    _ => img.ColorRgb8(180, 83, 9),
  };
  img.fillRect(im, x1: 60, y1: 70, x2: width - 60, y2: 120, color: accent);
  for (var y = 170; y < height - 140; y += 52) {
    img.fillRect(
      im,
      x1: 72,
      y1: y,
      x2: width - 90 - ((y % 3) * 40),
      y2: y + 18,
      color: img.ColorRgb8(190, 196, 214),
    );
  }
  return Uint8List.fromList(img.encodeJpg(im, quality: 90));
}

Future<Uint8List> _buildRichPdf(int pages) async {
  final photo = _samplePhoto(1, width: 320, height: 220);
  final pwImg = pw.MemoryImage(photo);
  final doc = pw.Document();
  for (var i = 1; i <= pages; i++) {
    doc.addPage(
      pw.Page(
        pageFormat: i.isEven ? pw_pdf.PdfPageFormat.letter : pw_pdf.PdfPageFormat.a4,
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text('Scantra Phase 6 Document Page $i', style: const pw.TextStyle(fontSize: 20)),
            pw.SizedBox(height: 8),
            pw.UrlLink(
              destination: 'https://scantra.example.org/doc/$i',
              child: pw.Text('Verify link $i'),
            ),
            pw.SizedBox(height: 12),
            if (i <= 3) pw.Image(pwImg, width: 160, height: 110),
          ],
        ),
      ),
    );
  }
  return Uint8List.fromList(await doc.save());
}

Future<void> _shot(IntegrationTestWidgetsFlutterBinding binding, String name) async {
  await binding.convertFlutterSurfaceToImage();
  await binding.takeScreenshot('phase6/$name');
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Phase 6D/6E/6F: PDFium validation, 18 simulator screenshots, and simulator timings', (tester) async {
    final swBoot = Stopwatch()..start();
    await Store.init();
    final prefs = await SharedPreferences.getInstance();
    swBoot.stop();
    await prefs.setInt('library_tab_index', 0);
    await prefs.setBool('home_grid_view', false);
    await prefs.setBool('app_lock', false);
    appLang.value = 'en';

    // --- 6D: Independent PDFium (pdfrx) PDF Integrity Validation ---
    final richPdf7 = await _buildRichPdf(7);
    final splitParts = await splitPdfAsync(richPdf7, [
      [0, 1, 2],
      [3, 4, 5],
      [6],
    ]);
    expect(splitParts.length, 3);
    final partCheck = await PdfDocument.openData(splitParts[0]);
    try {
      expect(partCheck.pages.length, 3);
      final p1Text = await partCheck.pages[0].loadText();
      expect(p1Text?.fullText, contains('Scantra Phase 6 Document Page 1'));
      final p1Links = await partCheck.pages[0].loadLinks();
      expect(p1Links, isNotEmpty);
    } finally {
      await partCheck.dispose();
    }

    final reordered3 = await reorderPdfAsync(splitParts[0], [2, 0, 1]);
    final reorderCheck = await PdfDocument.openData(reordered3);
    try {
      expect(reorderCheck.pages.length, 3);
      expect((await reorderCheck.pages[0].loadText())?.fullText, contains('Page 3'));
      expect((await reorderCheck.pages[1].loadText())?.fullText, contains('Page 1'));
    } finally {
      await reorderCheck.dispose();
    }

    final wmAdded = await addWatermarkToPdfAsync(
      splitParts[0],
      const WatermarkSpec(text: 'CONFIDENTIAL'),
      targetPages: {0, 2},
    );
    final wmInfo = await inspectPdfAsync(wmAdded);
    expect(wmInfo.watermarks.length, 1);
    final wmCleaned = await removeWatermarkFromPdfAsync(
      wmAdded,
      watermarkIds: [wmInfo.watermarks.first.id],
      targetPages: {0},
    );
    final wmCheck = await PdfDocument.openData(wmCleaned);
    try {
      expect(wmCheck.pages.length, 3);
      expect((await wmCheck.pages[0].loadText())?.fullText, contains('Page 1'));
    } finally {
      await wmCheck.dispose();
    }
    expect((await inspectPdfAsync(wmCleaned)).watermarks.first.pages, {2});

    // --- 6F: Simulator 100-page PDF & 4-photo PDF timings ---
    final pdf100 = await _buildRichPdf(100);
    final sw100Inspect = Stopwatch()..start();
    final info100 = await inspectPdfAsync(pdf100);
    sw100Inspect.stop();
    expect(info100.pageCount, 100);

    final sw100Reorder = Stopwatch()..start();
    final reordered100 = await reorderPdfAsync(pdf100, List.generate(100, (i) => 99 - i));
    sw100Reorder.stop();
    expect((await inspectPdfAsync(reordered100)).pageCount, 100);

    final photos4 = [for (var i = 0; i < 4; i++) _samplePhoto(i)];
    final sw4PhotoPdf = Stopwatch()..start();
    final fourPhotoPdf = await buildPdf(photos4);
    sw4PhotoPdf.stop();
    expect(fourPhotoPdf.isNotEmpty, isTrue);

    // Seed sample documents for UI screenshots
    for (final existing in Store.all()) {
      await Store.delete(existing);
    }
    final savedSample = await savePdfCopyToStore(
      name: 'Agreement',
      folder: '',
      pdfBytes: richPdf7,
      text: 'Scantra Phase 6 Document Page 1',
    );
    await savePdfCopyToStore(
      name: 'Receipt',
      folder: '',
      pdfBytes: splitParts[1],
      text: 'Scantra Phase 6 Document Page 4',
    );

    // --- 6E: 18 Runtime Screenshots ---
    // 01 Startup
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(Brightness.light),
        home: const StartupSplashScreen(),
      ),
    );
    await tester.pump();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 450));
    await _shot(binding, '01_startup');

    // 02 My Files Light
    appTheme.value = ThemeMode.light;
    await tester.pumpWidget(HarekrishnApp(prefs: prefs));
    await tester.pumpAndSettle();
    await _shot(binding, '02_my_files_light');

    // 03 My Files Dark
    appTheme.value = ThemeMode.dark;
    await tester.pumpAndSettle();
    await _shot(binding, '03_my_files_dark');

    // 06 Import sheet
    await tester.tap(find.text('Import').first);
    await tester.pumpAndSettle();
    await _shot(binding, '06_import');
    Navigator.of(tester.element(find.byType(Scaffold).first)).pop();
    await tester.pumpAndSettle();

    // 04 Tools
    appTheme.value = ThemeMode.light;
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tools').last);
    await tester.pumpAndSettle();
    await _shot(binding, '04_tools');

    // 05 Settings
    await tester.tap(find.byIcon(Icons.settings_outlined).first);
    await tester.pumpAndSettle();
    await _shot(binding, '05_settings');
    await tester.pageBack();
    await tester.pumpAndSettle();

    // 18 Search
    await tester.tap(find.byIcon(Icons.search_outlined).first);
    await tester.pumpAndSettle();
    await _shot(binding, '18_search');
    await tester.pageBack();
    await tester.pumpAndSettle();

    // 07 Crop
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(Brightness.dark),
        home: CropView(
          image: photos4[0],
          index: 1,
          total: 2,
          onBack: () {},
          onConfirm: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _shot(binding, '07_crop');

    final prepared = [
      for (var i = 0; i < 4; i++)
        PreparedEditorPage(
          id: 'p$i',
          base: photos4[i],
          preview: photos4[i],
          shown: photos4[i],
          aspect: 800 / 1040,
          filter: PageFilter.original,
        ),
    ];

    // 08 Filters
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(Brightness.dark),
        home: EditPage(preloaded: prepared, filtersLanding: true),
      ),
    );
    await tester.pumpAndSettle();
    await _shot(binding, '08_filters');

    // 09 Markup (normal edit toolbar)
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(Brightness.dark),
        home: EditPage(preloaded: prepared, filtersLanding: false),
      ),
    );
    await tester.pumpAndSettle();
    await _shot(binding, '09_markup');

    // 10 Page Review
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(Brightness.dark),
        home: MultiPageReviewScreen(initialPages: prepared),
      ),
    );
    await tester.pumpAndSettle();
    await _shot(binding, '10_page_review');

    // 11 Save PDF
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(Brightness.light),
        home: Scaffold(
          body: Builder(
            builder: (ctx) => Center(
              child: FilledButton(
                onPressed: () => showSavePdfSheet(
                  ctx,
                  initialName: 'Agreement',
                  pageCount: 4,
                  folderLabel: null,
                  defaultOcr: false,
                ),
                child: const Text('Open Save'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open Save'));
    await tester.pumpAndSettle();
    await _shot(binding, '11_save_pdf');
    Navigator.of(tester.element(find.text('Save PDF'))).pop();
    await tester.pumpAndSettle();

    // 12 PDF Viewer
    final swViewer = Stopwatch()..start();
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(Brightness.light),
        home: ViewerPage(doc: savedSample),
      ),
    );
    await tester.pumpAndSettle();
    swViewer.stop();
    await _shot(binding, '12_pdf_viewer');

    // 13 Split PDF
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(Brightness.light),
        home: SplitPdfScreen(sourceBytes: richPdf7, sourceName: 'Agreement'),
      ),
    );
    await tester.pumpAndSettle();
    await _shot(binding, '13_split_pdf');

    // 14 Reorder PDF
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(Brightness.light),
        home: ReorderPdfScreen(sourceBytes: splitParts[0], sourceName: 'Agreement'),
      ),
    );
    await tester.pumpAndSettle();
    await _shot(binding, '14_reorder_pdf');

    // 15 Watermark Addition
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(Brightness.light),
        home: AddWatermarkScreen(sourceBytes: splitParts[0], sourceName: 'Agreement'),
      ),
    );
    await tester.pumpAndSettle();
    await _shot(binding, '15_watermark_add');

    // 16 Watermark Removal
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(Brightness.light),
        home: RemoveWatermarkScreen(sourceBytes: wmAdded, sourceName: 'Agreement'),
      ),
    );
    await tester.pumpAndSettle();
    await _shot(binding, '16_watermark_remove');

    // 17 Compression
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(Brightness.light),
        home: Scaffold(
          body: Builder(
            builder: (ctx) => Center(
              child: FilledButton(
                onPressed: () => exportDialog(ctx, savedSample, format: ExportFormat.pdfSmall),
                child: const Text('Open Compress'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open Compress'));
    await tester.pump();
    await Future<void>.delayed(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    await _shot(binding, '17_compression');

    final rssMb = (ProcessInfo.currentRss / (1024 * 1024)).toStringAsFixed(1);
    // ignore: avoid_print
    print(
      'PHASE6_SIMULATOR_METRICS: boot=${swBoot.elapsedMilliseconds}ms, '
      'fourPhotoPdf=${sw4PhotoPdf.elapsedMilliseconds}ms, '
      'viewerFirstPaint=${swViewer.elapsedMilliseconds}ms, '
      'pdf100Inspect=${sw100Inspect.elapsedMilliseconds}ms, '
      'pdf100Reorder=${sw100Reorder.elapsedMilliseconds}ms, '
      'peakRss=${rssMb}MB',
    );
  });
}
