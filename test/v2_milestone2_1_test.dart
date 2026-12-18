import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart' as pw_pdf;
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf_maker/design/tokens.dart';
import 'package:pdf_maker/imaging.dart';
import 'package:pdf_maker/l10n.dart';
import 'package:pdf_maker/main.dart';
import 'package:pdf_maker/onboarding.dart';
import 'package:pdf_maker/pdf_builder.dart';
import 'package:pdf_maker/pdf_ops/pdf_engine.dart';
import 'package:pdf_maker/screens/watermark_screen.dart';
import 'package:pdf_maker/store.dart';
import 'package:pdf_maker/tools/tool_registry.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<Uint8List> _buildSelectablePdf(int pages) async {
  final doc = pw.Document();
  for (var i = 1; i <= pages; i++) {
    doc.addPage(
      pw.Page(
        pageFormat: pw_pdf.PdfPageFormat.a4,
        build: (ctx) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text('Scantra Page $i', style: const pw.TextStyle(fontSize: 20)),
            pw.UrlLink(
              destination: 'https://example.com/page/$i',
              child: pw.Text('Open link $i'),
            ),
          ],
        ),
      ),
    );
  }
  return Uint8List.fromList(await doc.save());
}

void main() {
  late Directory tempRoot;

  setUp(() async {
    tempRoot = await Directory.systemTemp.createTemp('scantra_m21_test_');
    await Store.initAt(tempRoot);
  });

  tearDown(() async {
    if (tempRoot.existsSync()) {
      await tempRoot.delete(recursive: true);
    }
  });

  test('Phase 1A: PDF-backed Store.save preserves exact bytes/hash and missing thumbnails stay absent', () async {
    final pdfBytes = await _buildSelectablePdf(3);
    final originalHash = sha256.convert(pdfBytes).toString();

    final saved = await Store.save(
      name: 'Contract',
      folder: '',
      pages: [
        PageSave(Uint8List.fromList([1, 2, 3])),
        PageSave(Uint8List(0)), // missing page 2 thumbnail
        PageSave(Uint8List.fromList([7, 8, 9])),
      ],
      rawPdfBytes: pdfBytes,
      sourceKind: 'pdf',
    );

    expect(saved.isPdfBacked, isTrue);
    expect(saved.pages, 3);
    expect(
      sha256.convert(saved.pdf.readAsBytesSync()).toString(),
      originalHash,
    );
    expect(saved.page(0).existsSync(), isTrue);
    expect(saved.page(1).existsSync(), isFalse);
    expect(saved.page(2).existsSync(), isTrue);

    final loaded = Store.loadPages(saved);
    expect(loaded.length, 3);
    expect(loaded[0].finalJpg, Uint8List.fromList([1, 2, 3]));
    expect(loaded[1].finalJpg, isEmpty);
    expect(loaded[2].finalJpg, Uint8List.fromList([7, 8, 9]));
  });

  test('Phase 1B: batch split rollback on part 2/3 failure leaves zero partial entries and retry succeeds', () async {
    final pdfBytes = await _buildSelectablePdf(7);
    final parts = splitPdf(pdfBytes, [
      [0, 1, 2],
      [3, 4, 5],
      [6],
    ]);
    expect(parts.length, 3);

    final items = [
      for (var i = 0; i < parts.length; i++)
        BatchPdfItem(
          name: 'Split Part ${i + 1}',
          pdfBytes: parts[i],
          pageCount: i < 2 ? 3 : 1,
        ),
    ];

    // Failure on part 2
    await expectLater(
      Store.saveBatchPdfCopies(
        folder: '',
        items: items,
        onStageItem: (idx, _) async {
          if (idx == 1) {
            throw const FileSystemException(
              'Simulated write failure on part 2',
            );
          }
        },
      ),
      throwsA(isA<FileSystemException>()),
    );
    expect(Store.list(''), isEmpty);

    // Failure on part 3
    await expectLater(
      Store.saveBatchPdfCopies(
        folder: '',
        items: items,
        onStageItem: (idx, _) async {
          if (idx == 2) {
            throw const FileSystemException(
              'Simulated write failure on part 3',
            );
          }
        },
      ),
      throwsA(isA<FileSystemException>()),
    );
    expect(Store.list(''), isEmpty);

    // Simulated interrupted uncommitted manifest recovery
    final staleStage = Directory(
      '${tempRoot.path}/.staging_interrupted_0_stage',
    )..createSync();
    final manifest = File('${tempRoot.path}/.batch_manifest_999.json')
      ..writeAsStringSync(
        jsonEncode({
          'committed': false,
          'entries': [
            {'staging': staleStage.path, 'target': '${tempRoot.path}/999_0'},
          ],
        }),
      );
    Store.recoverInterruptedBatches();
    expect(staleStage.existsSync(), isFalse);
    expect(manifest.existsSync(), isFalse);
    expect(Store.list(''), isEmpty);

    // Clean retry succeeds and publishes all 3 parts atomically
    final published = await Store.saveBatchPdfCopies(folder: '', items: items);
    expect(published.length, 3);
    expect(Store.list('').length, 3);
    expect(published.every((d) => d.isPdfBacked), isTrue);

    // Second batch avoids duplicate names
    final published2 = await Store.saveBatchPdfCopies(folder: '', items: items);
    expect(published2.map((d) => d.name).toSet(), {
      'Split Part 1 (2)',
      'Split Part 2 (2)',
      'Split Part 3 (2)',
    });
  });

  test('Phase 2: nested /Pages inheritance, literal "(12 0 R)" preservation, and clone-on-write shared /Resources', () {
    const rawPdf = '''%PDF-1.4
1 0 obj
<< /Type /Catalog /Pages 2 0 R >>
endobj
2 0 obj
<< /Type /Pages /Count 3 /Kids [3 0 R 4 0 R] /MediaBox [0 0 595 842] /Rotate 90 /Resources 5 0 R >>
endobj
3 0 obj
<< /Type /Pages /Parent 2 0 R /Count 2 /Kids [6 0 R 7 0 R] >>
endobj
4 0 obj
<< /Type /Pages /Parent 2 0 R /Count 1 /Kids [8 0 R] >>
endobj
5 0 obj
<< /Font << /F1 << /Type /Font /Subtype /Type1 /BaseFont /Helvetica >> >> >>
endobj
6 0 obj
<< /Type /Page /Parent 3 0 R /Contents 9 0 R /Annots [12 0 R] >>
endobj
7 0 obj
<< /Type /Page /Parent 3 0 R /Contents 10 0 R >>
endobj
8 0 obj
<< /Type /Page /Parent 4 0 R /Contents 11 0 R >>
endobj
9 0 obj
<< /Length 28 >>
stream
BT /F1 12 Tf (Page 1) Tj ET
endstream
endobj
10 0 obj
<< /Length 28 >>
stream
BT /F1 12 Tf (Page 2) Tj ET
endstream
endobj
11 0 obj
<< /Length 28 >>
stream
BT /F1 12 Tf (Page 3) Tj ET
endstream
endobj
12 0 obj
<< /Type /Annot /Subtype /Text /Rect [10 10 50 50] /Contents (See 12 0 R) >>
endobj
trailer
<< /Root 1 0 R >>
%%EOF
''';
    final bytes = Uint8List.fromList(latin1.encode(rawPdf));

    final parts = splitPdf(bytes, [
      [0],
      [1, 2],
    ]);
    expect(parts.length, 2);
    final p1Text = latin1.decode(parts[0], allowInvalid: true);
    expect(p1Text, contains('/MediaBox [0 0 595 842]'));
    expect(p1Text, contains('/Rotate 90'));
    expect(p1Text, contains('/BaseFont /Helvetica'));
    expect(p1Text, contains('(See 12 0 R)'));

    final wmPdf = addWatermarkToPdf(
      bytes,
      const WatermarkSpec(text: 'DRAFT'),
      targetPages: {0, 2},
    );
    final infoBefore = inspectPdf(wmPdf);
    expect(infoBefore.watermarks.length, 1);
    expect(infoBefore.watermarks.first.pages, {0, 2});

    final cleaned = removeWatermarkFromPdf(
      wmPdf,
      watermarkIds: [infoBefore.watermarks.first.id],
      targetPages: {0},
    );
    final infoAfter = inspectPdf(cleaned);
    expect(infoAfter.watermarks.length, 1);
    expect(infoAfter.watermarks.first.pages, {2});
  });

  testWidgets(
    'Phase 2: RemoveWatermarkScreen exposes All/Current/Selected page scope',
    (tester) async {
      final pdfBytes = await _buildSelectablePdf(3);
      final wmBytes = addWatermarkToPdf(
        pdfBytes,
        const WatermarkSpec(text: 'CONFIDENTIAL'),
        targetPages: {0, 2},
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.light().copyWith(
            extensions: const [AppTokens.light],
          ),
          home: RemoveWatermarkScreen(
            sourceBytes: wmBytes,
            sourceName: 'TestDoc',
          ),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 150)),
      );
      await tester.pumpAndSettle();

      expect(find.text('All'), findsOneWidget);
      expect(find.text('Current (1)'), findsOneWidget);
      expect(find.text('Selected'), findsOneWidget);
      expect(find.text('Removes from 2 of 3 pages'), findsOneWidget);

      await tester.tap(find.text('Selected'));
      await tester.pumpAndSettle();
      expect(find.text('Removes from 1 of 3 pages'), findsOneWidget);
      await tester.tap(find.text('3'));
      await tester.pumpAndSettle();
      expect(find.text('Removes from 2 of 3 pages'), findsOneWidget);
    },
  );

  test('Phase 4: all tools resolve non-raw titleKey and subtitleKey across all 16 locales', () {
    final prevLang = appLang.value;
    try {
      final allSpecs = [...allTools, ...utilityTools];
      expect(allSpecs.map((s) => s.id).toSet().length, allSpecs.length);
      for (final code in langs.keys) {
        appLang.value = code;
        for (final spec in allSpecs) {
          final title = t(spec.titleKey);
          final sub = t(spec.subtitleKey);
          expect(
            title,
            isNotEmpty,
            reason: '${spec.id}.titleKey empty in $code',
          );
          expect(
            title,
            isNot(spec.titleKey),
            reason: '${spec.id}.titleKey raw in $code',
          );
          expect(
            sub,
            isNotEmpty,
            reason: '${spec.id}.subtitleKey empty in $code',
          );
          expect(
            sub,
            isNot(spec.subtitleKey),
            reason: '${spec.id}.subtitleKey raw in $code',
          );
        }
      }
    } finally {
      appLang.value = prevLang;
    }
  });

  testWidgets(
    'Phase 4: global theme switch updates AppTokens across root and persists',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final prevTheme = appTheme.value;
      addTearDown(() => appTheme.value = prevTheme);

      await setTheme(ThemeMode.light);
      await tester.pumpWidget(HarekrishnApp(prefs: prefs));
      await tester.pumpAndSettle();
      final lightCtx = tester.element(find.byType(Scaffold).first);
      expect(AppTokens.of(lightCtx).canvas, AppTokens.light.canvas);

      await setTheme(ThemeMode.dark);
      await tester.pumpAndSettle();
      final darkCtx = tester.element(find.byType(Scaffold).first);
      expect(AppTokens.of(darkCtx).canvas, AppTokens.dark.canvas);
      expect(prefs.getString(themeKey), 'dark');
    },
  );

  test('Phase 5: isolate PDF ops and async Store.loadPagesAsync benchmark on 1/10/100-page PDFs', () async {
    for (final count in [1, 10, 100]) {
      final bytes = await _buildSelectablePdf(count);
      final swInspect = Stopwatch()..start();
      final info = await inspectPdfAsync(bytes);
      swInspect.stop();
      expect(info.pageCount, count);

      final swWm = Stopwatch()..start();
      final wmBytes = await addWatermarkToPdfAsync(
        bytes,
        const WatermarkSpec(text: 'BENCH'),
        targetPages: {0},
      );
      swWm.stop();
      expect(inspectPdf(wmBytes).watermarks.length, 1);

      final swReorder = Stopwatch()..start();
      final reordered = await reorderPdfAsync(
        bytes,
        List.generate(count, (i) => count - 1 - i),
      );
      swReorder.stop();
      expect(inspectPdf(reordered).pageCount, count);

      // ignore: avoid_print
      print(
        'Phase 5 benchmark ($count pages): inspect=${swInspect.elapsedMilliseconds}ms, '
        'watermark=${swWm.elapsedMilliseconds}ms, reorder=${swReorder.elapsedMilliseconds}ms',
      );
    }

    final samplePdf = await _buildSelectablePdf(4);
    final saved = await Store.save(
      name: 'AsyncBench',
      folder: '',
      pages: [
        for (var i = 0; i < 4; i++) PageSave(Uint8List.fromList([i + 1])),
      ],
      rawPdfBytes: samplePdf,
      sourceKind: 'pdf',
    );
    final swLoad = Stopwatch()..start();
    final loaded = await Store.loadPagesAsync(saved);
    swLoad.stop();
    expect(loaded.length, 4);
    // ignore: avoid_print
    print(
      'Phase 5 Store.loadPagesAsync (4 pages): ${swLoad.elapsedMilliseconds}ms',
    );
  });

  test('Phase 7: 1/3/5/10/20-photo (incl. 12MP) preview and PDF build benchmark', () async {
    final img12Mp = img.Image(width: 4000, height: 3000);
    img.fill(img12Mp, color: img.ColorRgb8(244, 246, 250));
    img.fillRect(img12Mp, x1: 120, y1: 120, x2: 3880, y2: 420, color: img.ColorRgb8(25, 45, 110));
    final jpg12Mp = Uint8List.fromList(img.encodeJpg(img12Mp, quality: 88));

    final imgStd = img.Image(width: 1200, height: 1600);
    img.fill(imgStd, color: img.ColorRgb8(250, 250, 252));
    img.fillRect(imgStd, x1: 80, y1: 80, x2: 1120, y2: 260, color: img.ColorRgb8(30, 60, 140));
    final jpgStd = Uint8List.fromList(img.encodeJpg(imgStd, quality: 85));

    final swPreview = Stopwatch()..start();
    final preview = await makePreview(jpg12Mp, 1280);
    swPreview.stop();
    expect(preview.isNotEmpty, isTrue);

    final swFilter = Stopwatch()..start();
    final filtered = await applyFilter(preview, PageFilter.magic);
    swFilter.stop();
    expect(filtered.isNotEmpty, isTrue);

    final swBw = Stopwatch()..start();
    final bw = await applyFilter(preview, PageFilter.blackWhite);
    swBw.stop();
    expect(bw.isNotEmpty, isTrue);

    // ignore: avoid_print
    print(
      'Phase 7 12MP single-image: preview=${swPreview.elapsedMilliseconds}ms, '
      'magic=${swFilter.elapsedMilliseconds}ms, bw=${swBw.elapsedMilliseconds}ms',
    );

    for (final count in [1, 3, 5, 10, 20]) {
      final pages = <Uint8List>[
        jpg12Mp,
        for (var i = 1; i < count; i++) jpgStd,
      ];
      final swPdf = Stopwatch()..start();
      final pdfBytes = await buildPdf(
        pages,
        pageSize: PdfPageSizeMode.a4,
      );
      swPdf.stop();
      expect(pdfBytes.isNotEmpty, isTrue);
      // ignore: avoid_print
      print(
        'Phase 7 buildPdf ($count photos, incl. 1x12MP): '
        '${swPdf.elapsedMilliseconds}ms, size=${(pdfBytes.length / 1024).round()}KB',
      );
    }
  });
}
