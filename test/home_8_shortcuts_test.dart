import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdf_maker/screens/home_screen.dart';
import 'package:pdf_maker/store.dart';
import 'package:pdf_maker/tools/tool_registry.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late Directory tmpRoot;

  setUpAll(() async {
    tmpRoot = await Directory.systemTemp.createTemp('scanfam_8sc_');
    Store.root = tmpRoot;
  });

  tearDownAll(() async {
    try {
      await tmpRoot.delete(recursive: true);
    } catch (_) {}
  });

  test('defaultQuickToolIds has exact 8 shortcuts in approved order', () {
    expect(maxHomeShortcuts, 8);
    expect(defaultQuickToolIds, const [
      'scan_doc',
      'import_photos',
      'import_files',
      'sign_pdf',
      'merge_pdfs',
      'add_text',
      'split_pdf',
      'compress_pdf',
    ]);
  });

  test('migrates legacy 6-shortcut config safely, deduplicates, and fills to 8', () async {
    SharedPreferences.setMockInitialValues({
      'quick_tools_ids_v6': [
        'qr_scan',
        'lock_pdf',
        'scan_doc',
        'merge_pdfs',
        'scan_doc', // duplicate must be dropped
        'split_pdf',
        'edit_pdf',
      ],
    });
    final loaded = await loadQuickToolIds();
    expect(loaded.length, 8);
    expect(loaded.toSet().length, 8);
    // Preserves user-selected 6 in order first
    expect(loaded.take(6).toList(), const [
      'qr_scan',
      'lock_pdf',
      'scan_doc',
      'merge_pdfs',
      'split_pdf',
      'edit_pdf',
    ]);
    // Remaining 2 filled from unused defaults (import_photos, import_files)
    expect(loaded.skip(6).toList(), const ['import_photos', 'import_files']);
  });

  test('save, reorder persistence, cap at 8, and reset to defaults', () async {
    SharedPreferences.setMockInitialValues({});
    final custom = [
      'compress_pdf',
      'split_pdf',
      'qr_scan',
      'lock_pdf',
      'scan_doc',
      'import_photos',
      'import_files',
      'sign_pdf',
      'add_text', // 9th must be dropped
      'qr_scan', // duplicate must be dropped
    ];
    await saveQuickToolIds(custom);
    final reloaded = await loadQuickToolIds();
    expect(reloaded.length, 8);
    expect(reloaded.first, 'compress_pdf');
    expect(reloaded.last, 'sign_pdf');
    expect(reloaded.contains('add_text'), isFalse);

    final reset = await resetQuickToolIds();
    expect(reset, defaultQuickToolIds);
    expect(await loadQuickToolIds(), defaultQuickToolIds);
  });

  testWidgets('HomeScreen reflects customized 8 shortcuts and invokes callbacks', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final invoked = <String>[];
    final customOrder = [
      'compress_pdf',
      'qr_scan',
      'split_pdf',
      'lock_pdf',
      'scan_doc',
      'import_photos',
      'import_files',
      'sign_pdf',
    ];
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(brightness: Brightness.light),
        home: MediaQuery(
          data: const MediaQueryData(size: Size(390, 900)),
          child: Scaffold(
            body: HomeScreen(
              allDocs: const [],
              quickToolIds: customOrder,
              bottomClearance: 100,
              isGridView: false,
              onToggleViewMode: () {},
              onOpenSearch: () {},
              onOpenTools: () {},
              onOpenFolder: (_) {},
              onCamera: () => invoked.add('scan_doc'),
              onGallery: () => invoked.add('import_photos'),
              onFiles: () => invoked.add('import_files'),
              onRunTool: (t) => invoked.add(t.id),
              onToggleFavourite: (_) {},
              onOpenDoc: (_) {},
              docMenuBuilder: (_) => const SizedBox.shrink(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Compress'));
    await tester.tap(find.text('QR / barcode'));
    await tester.tap(find.text('Split'));
    await tester.tap(find.text('Lock File'));
    expect(invoked, const ['compress_pdf', 'qr_scan', 'split_pdf', 'lock_pdf']);
  });
}
