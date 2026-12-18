import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:pdf_maker/crop_page.dart';
import 'package:pdf_maker/design/tokens.dart';
import 'package:pdf_maker/edit_page.dart';
import 'package:pdf_maker/l10n.dart';
import 'package:pdf_maker/library_page.dart';
import 'package:pdf_maker/main.dart';
import 'package:pdf_maker/screens/import_session.dart';
import 'package:pdf_maker/screens/multi_page_review.dart';
import 'package:pdf_maker/screens/tools_screen.dart';
import 'package:pdf_maker/store.dart';
import 'package:pdf_maker/tools/tool_guide.dart';
import 'package:pdf_maker/tools/tool_icon.dart';
import 'package:pdf_maker/tools/tool_registry.dart';
import 'package:pdf_maker/ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Uint8List _samplePage() {
  final im = img.Image(width: 120, height: 160);
  img.fill(im, color: img.ColorRgb8(245, 245, 245));
  return Uint8List.fromList(img.encodeJpg(im, quality: 85));
}

Widget _harness({
  required Widget child,
  Brightness brightness = Brightness.dark,
  Size size = const Size(390, 844),
  double textScale = 1.0,
}) {
  final tk = brightness == Brightness.dark ? AppTokens.dark : AppTokens.light;
  return MediaQuery(
    data: MediaQueryData(
      size: size,
      textScaler: TextScaler.linear(textScale),
    ),
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: Locale(appLang.value),
      supportedLocales: [for (final c in langs.keys) Locale(c)],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: ThemeData(
        useMaterial3: true,
        brightness: brightness,
        colorScheme: ColorScheme(
          brightness: brightness,
          primary: tk.primary,
          onPrimary: tk.onPrimary,
          secondary: tk.capture,
          onSecondary: tk.onPrimary,
          error: tk.destructive,
          onError: tk.onPrimary,
          surface: tk.panel,
          onSurface: tk.textPrimary,
        ),
        extensions: [tk],
        scaffoldBackgroundColor: Colors.transparent,
      ),
      builder: (context, c) => GlassBackground(child: SafeArea(top: false, child: c!)),
      home: child,
    ),
  );
}

void main() {
  late Directory tempRoot;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    tempRoot = await Directory.systemTemp.createTemp('atoz_ui_test_');
    await Store.initAt(tempRoot);
    final jpg = _samplePage();
    await Store.save(
      name: 'Passport Scan.pdf',
      folder: '',
      pages: [PageSave(jpg), PageSave(jpg)],
      text: 'Republic of India Passport',
    );
    await Store.save(
      name: 'Electricity Bill May',
      folder: '',
      pages: [PageSave(jpg)],
      text: 'Amount due 1450 INR',
    );
  });

  tearDown(() async {
    appLang.value = 'en';
    reducedEffects.value = false;
    if (tempRoot.existsSync()) {
      await tempRoot.delete(recursive: true);
    }
  });

  testWidgets('renders Home, Tools, Files without overflow across 320, 390, 600 widths and 200% scale, with plural labels', (tester) async {
    for (final width in [320.0, 390.0, 600.0]) {
      for (final scale in [1.0, 2.0]) {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(_harness(
          size: Size(width, 844),
          textScale: scale,
          child: const LibraryPage(),
        ));
        await tester.pumpAndSettle();

        expect(find.text('Home'), findsWidgets);
        if (scale == 1.0 && width >= 390) {
          expect(find.text('Passport Scan.pdf'), findsOneWidget);
          expect(find.textContaining('1 page ·'), findsOneWidget);
          expect(find.textContaining('2 pages ·'), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      }
    }
  });

  testWidgets('launches directly into Home without onboarding and hides files when app lock is active', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    SharedPreferences.setMockInitialValues({'lang': 'en', 'app_lock': false});
    final prefsUnlocked = await SharedPreferences.getInstance();
    await tester.pumpWidget(HarekrishnApp(prefs: prefsUnlocked));
    await tester.pumpAndSettle();
    expect(find.byType(LibraryPage), findsOneWidget);
    expect(find.text('Passport Scan.pdf'), findsOneWidget);

    SharedPreferences.setMockInitialValues({'lang': 'en', 'app_lock': true});
    final prefsLocked = await SharedPreferences.getInstance();
    await tester.pumpWidget(HarekrishnApp(key: const ValueKey('locked_app'), prefs: prefsLocked));
    await tester.pump();
    expect(find.text('Passport Scan.pdf'), findsNothing);
    expect(find.text('Unlock'), findsOneWidget);
  });

  testWidgets('covers every ToolSpec with a bundled SVG asset and 7 default Home shortcuts', (tester) async {
    expect(defaultQuickToolIds.length, 7);
    expect(defaultQuickToolIds, [
      'scan_doc',
      'import_photos',
      'merge_pdfs',
      'compress_pdf',
      'extract_text',
      'pdf_to_images',
      'id_card',
    ]);

    for (final tool in allTools) {
      final path = ToolIcon.assetById[tool.id];
      expect(path, isNotNull, reason: 'Missing SVG mapping for ${tool.id}');
      expect(File(path!).existsSync(), isTrue, reason: 'Missing SVG file $path');
    }
    expect(File(ToolIcon.assetById['all_tools']!).existsSync(), isTrue);
  });

  testWidgets('Home More opens ToolsScreen directly and Create (+) opens creation choices', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(_harness(child: const LibraryPage()));
    await tester.pumpAndSettle();

    // Home More opens ToolsScreen directly in one tap
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    expect(find.byType(ToolsScreen), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();

    // Create (+) opens creation choices with translated 'Open a file'
    await tester.tap(find.byIcon(Icons.add_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Open a file'), findsOneWidget);
    expect(find.text('openFile'), findsNothing);
    expect(find.text('More tools'), findsNothing);
  });

  testWidgets('supports Hindi, Marathi, Arabic RTL and reduced effects', (tester) async {
    reducedEffects.value = true;
    for (final lang in ['hi', 'mr', 'ar']) {
      appLang.value = lang;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(_harness(child: const LibraryPage()));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('uninterrupted ImportSessionPage never exposes Home or No pages during delayed crop handoff', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final completer = Completer<List<Uint8List>>();
    await tester.pumpWidget(_harness(
      child: Builder(
        builder: (ctx) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => Navigator.push(
                ctx,
                PageRouteBuilder<void>(
                  opaque: true,
                  transitionDuration: Duration.zero,
                  pageBuilder: (_, _, _) => ImportSessionPage(
                    skipCrop: false,
                    loadImages: () => completer.future,
                  ),
                ),
              ),
              child: const Text('Start'),
            ),
          ),
        ),
      ),
    ));

    await tester.tap(find.text('Start'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Start'), findsNothing);
    expect(find.text('No pages'), findsNothing);

    final jpg = _samplePage();
    completer.complete([jpg, jpg]);
    for (var i = 0; i < 25; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
      await tester.pump(const Duration(milliseconds: 40));
      if (find.descendant(of: find.byType(CropView), matching: find.byType(Image)).evaluate().isNotEmpty &&
          find.text('Crop · 1 of 2').evaluate().isNotEmpty) {
        break;
      }
    }
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump(const Duration(milliseconds: 50));

    // Crop · 1 of 2 with Skip all & confirmation tick
    expect(find.text('Crop · 1 of 2'), findsOneWidget);
    expect(find.text('Skip all'), findsOneWidget);
    expect(find.text('No pages'), findsNothing);
    await tester.tap(find.byIcon(Icons.check_rounded));
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
      await tester.pump(const Duration(milliseconds: 40));
      if (find.text('Crop · 2 of 2').evaluate().isNotEmpty) break;
    }
    expect(find.text('Crop · 2 of 2'), findsOneWidget);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.byIcon(Icons.check_rounded));

    // Intermediate frames while handing off directly to Filters (EditPage)
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
      await tester.pump(const Duration(milliseconds: 40));
      expect(find.text('Start'), findsNothing);
      expect(find.text('No pages'), findsNothing);
      if (find.byType(EditPage).evaluate().isNotEmpty) break;
    }
    await tester.pumpAndSettle();

    expect(find.byType(EditPage), findsOneWidget);
    expect(find.text('Original'), findsOneWidget);
    expect(find.text('Adjust'), findsOneWidget);
    expect(find.text('Done'), findsOneWidget);

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    expect(find.byType(MultiPageReviewScreen), findsOneWidget);
    expect(find.text('2 pages'), findsOneWidget);
    expect(find.text('No pages'), findsNothing);
  });

  testWidgets('ToolGuide persists acknowledgement once', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    var result1 = false;
    var result2 = false;
    await tester.pumpWidget(_harness(
      child: Builder(
        builder: (ctx) => Scaffold(
          body: Column(
            children: [
              ElevatedButton(
                onPressed: () async {
                  result1 = await maybeShowToolGuide(
                    ctx,
                    toolId: 'extract_text',
                    fallbackTitle: 'Extract text',
                    fallbackSummary: 'Summary',
                    icon: Icons.description_outlined,
                    accentColor: Colors.blue,
                  );
                },
                child: const Text('First'),
              ),
              ElevatedButton(
                onPressed: () async {
                  result2 = await maybeShowToolGuide(
                    ctx,
                    toolId: 'extract_text',
                    fallbackTitle: 'Extract text',
                    fallbackSummary: 'Summary',
                    icon: Icons.description_outlined,
                    accentColor: Colors.blue,
                  );
                },
                child: const Text('Second'),
              ),
            ],
          ),
        ),
      ),
    ));

    await tester.tap(find.text('First'));
    await tester.pumpAndSettle();
    expect(find.text('Choose a page'), findsOneWidget);
    await tester.tap(find.text('Choose a page'));
    await tester.pumpAndSettle();
    expect(result1, isTrue);

    await tester.tap(find.text('Second'));
    await tester.pumpAndSettle();
    expect(find.text('Choose a page'), findsNothing);
    expect(result2, isTrue);
  });

  testWidgets('captures Revision 02 screenshots for Home, Tools, Files, Crop, and Filter Editor', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(_harness(brightness: Brightness.dark, child: const LibraryPage()));
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/home_dark.png'));

    await tester.tap(find.byIcon(Icons.add_rounded));
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/create_sheet_dark.png'));

    // Dismiss sheet then tap Home More -> Tools
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/tools_dark.png'));

    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.text('My Files'));
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/files_dark.png'));

    await tester.pumpWidget(_harness(
      brightness: Brightness.light,
      child: const LibraryPage(key: ValueKey('home_light')),
    ));
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/home_light.png'));

    // Crop view
    final jpg = _samplePage();
    await tester.pumpWidget(_harness(
      brightness: Brightness.dark,
      child: CropPage(image: jpg, index: 1, total: 2),
    ));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/crop_dark.png'));

    // Editor Filter Tray
    await tester.pumpWidget(_harness(
      brightness: Brightness.dark,
      child: EditPage(initial: [jpg], startTool: 'enhance'),
    ));
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
      if (find.text('Original').evaluate().isNotEmpty) break;
    }
    await tester.pump(const Duration(milliseconds: 100));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/editor_filters_dark.png'));
  });
}
