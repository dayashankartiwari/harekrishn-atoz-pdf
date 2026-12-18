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
import 'package:pdf_maker/l10n.dart';
import 'package:pdf_maker/main.dart';
import 'package:pdf_maker/onboarding.dart' show appTheme;
import 'package:pdf_maker/pdf_ops/pdf_engine.dart';
import 'package:pdf_maker/pdf_ops/pdf_save_helper.dart';
import 'package:pdf_maker/screens/import_session.dart';
import 'package:pdf_maker/screens/multi_page_review.dart';
import 'package:pdf_maker/screens/reorder_pdf_screen.dart';
import 'package:pdf_maker/screens/split_pdf_screen.dart';
import 'package:pdf_maker/screens/watermark_screen.dart';
import 'package:pdf_maker/store.dart';
import 'package:pdf_maker/viewer_page.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:shared_preferences/shared_preferences.dart';

Uint8List _realisticDocImage(int kind, {int w = 900, int h = 1200}) {
  final im = img.Image(width: w, height: h);
  // Subtle desk border around paper so Crop detects a real document boundary
  img.fill(im, color: img.ColorRgb8(182, 162, 140));
  img.fillRect(im, x1: 55, y1: 65, x2: w - 55, y2: h - 65, color: img.ColorRgb8(252, 252, 255));
  final headerColor = switch (kind) {
    0 => img.ColorRgb8(28, 58, 138), // Invoice navy
    1 => img.ColorRgb8(15, 118, 110), // Receipt teal
    2 => img.ColorRgb8(180, 83, 9), // Photo/chart amber
    _ => img.ColorRgb8(67, 56, 224), // Contract indigo
  };
  img.fillRect(im, x1: 85, y1: 95, x2: w - 85, y2: 195, color: headerColor);
  // Simulated table / text lines with realistic contrast
  for (var y = 240; y < h - 200; y += 58) {
    final lineW = ((y ~/ 58) % 4 == 0) ? w - 220 : w - 140;
    img.fillRect(
      im,
      x1: 100,
      y1: y,
      x2: lineW,
      y2: y + 18,
      color: (y % 116 == 0) ? img.ColorRgb8(55, 65, 81) : img.ColorRgb8(148, 163, 184),
    );
  }
  // Colored accent box or photo block
  if (kind == 2) {
    img.fillRect(im, x1: 120, y1: 480, x2: w - 120, y2: 840, color: img.ColorRgb8(37, 99, 235));
    img.fillRect(im, x1: 180, y1: 540, x2: w - 180, y2: 780, color: img.ColorRgb8(251, 191, 36));
  }
  return Uint8List.fromList(img.encodeJpg(im, quality: 92));
}

Future<Uint8List> _buildSamplePdf(int pages) async {
  final doc = pw.Document();
  for (var i = 1; i <= pages; i++) {
    doc.addPage(
      pw.Page(
        pageFormat: pw_pdf.PdfPageFormat.a4,
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Container(
              color: pw_pdf.PdfColors.indigo800,
              padding: const pw.EdgeInsets.all(12),
              child: pw.Text(
                'North Studio · Invoice #INV-104$i',
                style: pw.TextStyle(color: pw_pdf.PdfColors.white, fontSize: 18),
              ),
            ),
            pw.SizedBox(height: 12),
            pw.Text('Bill to: Acme Technologies Inc.', style: const pw.TextStyle(fontSize: 13)),
            pw.Text('Page $i of $pages · Total: \$480.00', style: const pw.TextStyle(fontSize: 13)),
            pw.SizedBox(height: 8),
            pw.UrlLink(
              destination: 'https://scantra.example.org/inv/$i',
              child: pw.Text('View statement online', style: const pw.TextStyle(color: pw_pdf.PdfColors.blue)),
            ),
          ],
        ),
      ),
    );
  }
  return Uint8List.fromList(await doc.save());
}

Future<void> _shot(IntegrationTestWidgetsFlutterBinding binding, String name) async {
  await binding.convertFlutterSurfaceToImage();
  await binding.takeScreenshot('phase7/$name');
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Phase 6.1 continuous realistic workflow & runtime screenshots', (tester) async {
    await Store.init();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('library_tab_index', 0);
    await prefs.setBool('home_grid_view', false);
    await prefs.setBool('app_lock', false);
    appLang.value = 'en';

    for (final existing in Store.all()) {
      await Store.delete(existing);
    }

    final tmpDir = await Directory.systemTemp.createTemp('scantra_p61_');
    final photoPaths = <String>[];
    for (var i = 0; i < 4; i++) {
      final f = File('${tmpDir.path}/sample_$i.jpg')..writeAsBytesSync(_realisticDocImage(i));
      photoPaths.add(f.path);
    }

    final samplePdf7 = await _buildSamplePdf(7);
    final savedInvoice = await savePdfCopyToStore(
      name: 'North Studio Invoice',
      folder: '',
      pdfBytes: samplePdf7,
      text: 'North Studio Invoice INV-1041 Acme Technologies',
    );

    // 01 Startup
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(Brightness.light),
        home: const StartupSplashScreen(),
      ),
    );
    await tester.pump();
    await Future<void>.delayed(const Duration(milliseconds: 220));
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

    // 18 Populated Search (single heading!)
    await tester.tap(find.byIcon(Icons.search_outlined).first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Invoice');
    await Future<void>.delayed(const Duration(milliseconds: 280));
    await tester.pumpAndSettle();
    await _shot(binding, '18_search');
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Continuous 4-photo workflow: ImportSessionPage -> Crop all 4 -> Filters -> Markup -> Review -> Save -> Viewer -> My Files -> Reopen!
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(Brightness.dark),
        home: ImportSessionPage(
          loadPaths: () async => photoPaths,
        ),
      ),
    );
    for (var i = 0; i < 40; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 50));
      if (find.byType(CropView).evaluate().isNotEmpty) break;
    }
    await tester.pumpAndSettle();
    await _shot(binding, '07_crop');

    // Confirm Crop on all 4 pages
    for (var p = 0; p < 4; p++) {
      await tester.tap(find.byIcon(Icons.check_rounded).last);
      await Future<void>.delayed(const Duration(milliseconds: 120));
      await tester.pumpAndSettle();
    }
    for (var i = 0; i < 40; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 50));
      if (find.byType(EditPage).evaluate().isNotEmpty) break;
    }
    // Wait for async filter thumbnails to warm
    await Future<void>.delayed(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();

    // Apply Enhance on page 1, switch to page 2 & apply Grayscale
    await tester.tap(find.text('Enhance'));
    await Future<void>.delayed(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    await _shot(binding, '08_filters');

    // Tap Done -> MultiPageReviewScreen (4 distinct thumbnails!)
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.byType(MultiPageReviewScreen), findsOneWidget);
    expect(find.text('4 pages'), findsOneWidget);
    await _shot(binding, '10_page_review');

    // Reopen page 1 -> open Mark up -> Add text -> capture genuine 09_markup!
    await tester.tap(find.byType(Image).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mark up'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add text'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Approved');
    await tester.tap(find.text('Add'));
    await Future<void>.delayed(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    await _shot(binding, '09_markup');
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    // Convert to PDF -> Save PDF sheet (expanded PDF options) -> Save -> Viewer!
    await tester.tap(find.text('Convert to PDF (4 pages)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('PDF options'));
    await tester.pumpAndSettle();
    await _shot(binding, '11_save_pdf');
    await tester.tap(find.text('Save'));
    for (var i = 0; i < 60; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));
      if (find.byType(ViewerPage).evaluate().isNotEmpty) break;
    }
    await tester.pumpAndSettle();
    expect(find.byType(ViewerPage), findsOneWidget);
    await _shot(binding, '12_pdf_viewer');

    // Independently validate exported 4-page PDF using pdfrx
    final newest = Store.list('').first;
    expect(newest.pages, 4);
    final check = await PdfDocument.openData(newest.pdf.readAsBytesSync());
    try {
      expect(check.pages.length, 4);
    } finally {
      await check.dispose();
    }

    // Utilities screenshots: Split, Reorder, Watermark Add/Remove, Compression
    final parts = await splitPdfAsync(samplePdf7, [
      [0, 1, 2],
      [3, 4, 5],
      [6],
    ]);
    await tester.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(Brightness.light),
        home: SplitPdfScreen(sourceBytes: samplePdf7, sourceName: 'North Studio Invoice'),
      ),
    );
    await tester.pumpAndSettle();
    await _shot(binding, '13_split_pdf');

    await tester.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(Brightness.light),
        home: ReorderPdfScreen(sourceBytes: parts[0], sourceName: 'North Studio Invoice'),
      ),
    );
    await tester.pumpAndSettle();
    await _shot(binding, '14_reorder_pdf');

    final wmAdded = await addWatermarkToPdfAsync(
      parts[0],
      const WatermarkSpec(text: 'CONFIDENTIAL'),
      targetPages: {0, 2},
    );
    await tester.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(Brightness.light),
        home: AddWatermarkScreen(sourceBytes: parts[0], sourceName: 'North Studio Invoice'),
      ),
    );
    await tester.pumpAndSettle();
    await _shot(binding, '15_watermark_add');

    await tester.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(Brightness.light),
        home: RemoveWatermarkScreen(sourceBytes: wmAdded, sourceName: 'North Studio Invoice'),
      ),
    );
    for (var i = 0; i < 30; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 50));
      if (find.text('Removes from 2 of 3 pages').evaluate().isNotEmpty) break;
    }
    await tester.pumpAndSettle();
    expect(find.text('Removes from 2 of 3 pages'), findsOneWidget);
    await _shot(binding, '16_watermark_remove');

    await tester.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(Brightness.light),
        home: Builder(
          builder: (ctx) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              exportDialog(ctx, savedInvoice, format: ExportFormat.pdfSmall);
            });
            return const Scaffold(body: SizedBox.shrink());
          },
        ),
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    await _shot(binding, '17_compression');

    if (tmpDir.existsSync()) await tmpDir.delete(recursive: true);
  });
}
