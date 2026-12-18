import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf_maker/design/tokens.dart';
import 'package:pdf_maker/l10n.dart';
import 'package:pdf_maker/main.dart';
import 'package:pdf_maker/pdf_ops/pdf_engine.dart';
import 'package:pdf_maker/screens/home_screen.dart';
import 'package:pdf_maker/screens/tools_screen.dart';
import 'package:pdf_maker/store.dart';
import 'package:pdf_maker/tools/tool_registry.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<Uint8List> _buildSampleTextPdf(int pages) async {
  final doc = pw.Document();
  for (var i = 0; i < pages; i++) {
    doc.addPage(
      pw.Page(
        pageFormat: i.isOdd ? PdfPageFormat.a4.landscape : PdfPageFormat.a4,
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text('Scantra Page ${i + 1}', style: const pw.TextStyle(fontSize: 22)),
            pw.SizedBox(height: 12),
            pw.UrlLink(
              destination: 'https://example.com/page/${i + 1}',
              child: pw.Text('Link ${i + 1}'),
            ),
          ],
        ),
      ),
    );
  }
  return Uint8List.fromList(await doc.save());
}

void main() {
  setUpAll(() async {
    appLang.value = 'en';
    final tmp = await Directory.systemTemp.createTemp('atoz_v2_m2_');
    await Store.initAt(tmp);
  });

  test('My Files 4-shortcut migration, deduplication, and Reset to defaults', () async {
    SharedPreferences.setMockInitialValues({
      'quick_tools_ids_v5': ['import', 'merge', 'import', 'compress_pdf', 'edit_pdf', 'split_pdf'],
    });
    final migrated = await loadQuickToolIds();
    expect(migrated, ['import_files', 'merge_pdfs', 'compress_pdf', 'edit_pdf']);

    await saveQuickToolIds(['split_pdf', 'reorder_pdf', 'add_watermark', 'remove_watermark']);
    final custom = await loadQuickToolIds();
    expect(custom, ['split_pdf', 'reorder_pdf', 'add_watermark', 'remove_watermark']);

    final reset = await resetQuickToolIds();
    expect(reset, defaultQuickToolIds);
  });

  test('Tools registry exposes Organise, PDF tools, Watermarks without standalone Crop/Rotate/Filters', () {
    final gridIds = allTools.where((t) => t.inToolsGrid).map((t) => t.id).toSet();
    expect(gridIds.containsAll([
      'merge_pdfs',
      'split_pdf',
      'reorder_pdf',
      'edit_pdf',
      'compress_pdf',
      'sign_pdf',
      'add_watermark',
      'remove_watermark',
    ]), isTrue);
    expect(gridIds.contains('crop'), isFalse);
    expect(gridIds.contains('rotate'), isFalse);
    expect(gridIds.contains('filters'), isFalse);
  });

  test('Split 7-page PDF into 3/3/1 preserves text, links, and rejects invalid/1-page splits', () async {
    final pdf7 = await _buildSampleTextPdf(7);
    final out = splitPdf(pdf7, [
      [0, 1, 2],
      [3, 4, 5],
      [6],
    ]);
    expect(out.length, 3);
    expect(inspectPdf(out[0]).pageCount, 3);
    expect(inspectPdf(out[1]).pageCount, 3);
    expect(inspectPdf(out[2]).pageCount, 1);

    final out3Text = latin1.decode(out[2], allowInvalid: true);
    expect(out3Text.contains('https://example.com/page/7'), isTrue);

    expect(() => splitPdf(pdf7, [[0, 99]]), throwsA(isA<PdfOpException>()));
    expect(() => splitPdf(out[2], [[0]]), throwsA(isA<PdfOpException>()));
  });

  test('Reorder PDF A/B/C to C/A/B preserves page count, links, and order', () async {
    final pdf3 = await _buildSampleTextPdf(3);
    final reordered = reorderPdf(pdf3, [2, 0, 1]);
    expect(inspectPdf(reordered).pageCount, 3);

    // Split back individual pages to verify page 0 is original C, page 1 is A, page 2 is B
    final parts = splitPdf(reordered, [[0], [1], [2]]);
    expect(latin1.decode(parts[0], allowInvalid: true), contains('https://example.com/page/3'));
    expect(latin1.decode(parts[1], allowInvalid: true), contains('https://example.com/page/1'));
    expect(latin1.decode(parts[2], allowInvalid: true), contains('https://example.com/page/2'));
  });

  test('Add Watermark on pages 1 & 3, reimport without app state, remove only page 1, and handle flattened PDFs', () async {
    final pdf3 = await _buildSampleTextPdf(3);
    final origHash = sha256.convert(pdf3).toString();

    final watermarked = addWatermarkToPdf(
      pdf3,
      const WatermarkSpec(text: 'DRAFT COPY', opacity: 0.3, angleDeg: -30),
      targetPages: {0, 2},
    );
    expect(sha256.convert(pdf3).toString(), origHash);

    final inspected = inspectPdf(watermarked);
    expect(inspected.watermarks.length, 1);
    expect(inspected.watermarks.first.isScantra, isTrue);
    expect(inspected.watermarks.first.pages, {0, 2});

    // Remove only on page 1 (index 0); page 3 (index 2) must remain
    final cleanedPage1 = removeWatermarkFromPdf(
      watermarked,
      watermarkIds: [inspected.watermarks.first.id],
      targetPages: {0},
    );
    final after = inspectPdf(cleanedPage1);
    expect(after.watermarks.length, 1);
    expect(after.watermarks.first.pages, {2});

    // Flattened/unwatermarked PDF refuses removal cleanly
    expect(
      () => removeWatermarkFromPdf(pdf3, watermarkIds: ['ScantraWM_1']),
      throwsA(predicate<PdfOpException>(
        (e) => e.message == 'No removable watermark found. Try the original document.',
      )),
    );
  });

  test('Encrypted and signed PDF inspection flags are detected', () {
    final encPdf = Uint8List.fromList(latin1.encode(
      '%PDF-1.4\n1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n'
      '2 0 obj\n<< /Type /Pages /Count 1 /Kids [3 0 R] >>\nendobj\n'
      '3 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 100 100] >>\nendobj\n'
      '4 0 obj\n<< /Filter /Standard /V 2 /R 3 >>\nendobj\n'
      '5 0 obj\n<< /Type /Sig /ByteRange [0 10 20 30] >>\nendobj\n'
      'trailer\n<< /Root 1 0 R /Encrypt 4 0 R >>\n%%EOF\n',
    ));
    final info = inspectPdf(encPdf);
    expect(info.isEncrypted, isTrue);
    expect(info.hasDigitalSignature, isTrue);
    expect(() => splitPdf(encPdf, [[0]]), throwsA(isA<PdfOpException>()));
  });

  testWidgets('My Files 4-shortcut layout, 2x2 wrap, unboxed empty state, and Tools grid render cleanly',
      (tester) async {
    tester.view.physicalSize = const Size(340, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(Brightness.light),
        home: Scaffold(
          backgroundColor: AppTokens.light.canvas,
          body: HomeScreen(
            allDocs: const <ScanDoc>[],
            quickToolIds: defaultQuickToolIds,
            bottomClearance: 84,
            isGridView: false,
            onToggleViewMode: () {},
            onOpenSearch: () {},
            onOpenSettings: () {},
            onOpenTools: () {},
            onOpenFolder: (_) {},
            onRunTool: (_) {},
            onToggleFavourite: (_) {},
            onOpenDoc: (_) {},
            docMenuBuilder: (_) => const SizedBox.shrink(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Import'), findsOneWidget);
    expect(find.text('Merge'), findsOneWidget);
    expect(find.text('Compress'), findsOneWidget);
    expect(find.text('Edit PDF'), findsOneWidget);
    expect(find.text('Tap the camera to scan, or choose Import above.'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(Brightness.light),
        home: Scaffold(
          backgroundColor: AppTokens.light.canvas,
          body: ToolsScreen(
            quickToolIds: defaultQuickToolIds,
            bottomClearance: 84,
            embedded: true,
            onRunTool: (_) {},
            onTogglePin: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Organise'), findsOneWidget);
    expect(find.text('Split PDF'), findsOneWidget);
    expect(find.text('Reorder PDF'), findsOneWidget);
    expect(find.text('Watermarks'), findsOneWidget);
    expect(find.text('Add Watermark'), findsOneWidget);
    expect(find.text('Remove Watermark'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
