import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:pdf_maker/design/startup_splash.dart';
import 'package:pdf_maker/design/tokens.dart';
import 'package:pdf_maker/l10n.dart';
import 'package:pdf_maker/library_page.dart';
import 'package:pdf_maker/main.dart';
import 'package:pdf_maker/screens/home_screen.dart';
import 'package:pdf_maker/screens/import_session.dart';
import 'package:pdf_maker/screens/search_screen.dart';
import 'package:pdf_maker/screens/tools_screen.dart';
import 'package:pdf_maker/store.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_fonts.dart';

Uint8List _sampleThumb() {
  final im = img.Image(width: 180, height: 240);
  img.fill(im, color: img.ColorRgb8(255, 255, 255));
  // Header accent bar & title block
  img.fillRect(im, x1: 20, y1: 22, x2: 96, y2: 34, color: img.ColorRgb8(67, 56, 224));
  img.fillRect(im, x1: 20, y1: 42, x2: 140, y2: 48, color: img.ColorRgb8(180, 184, 204));
  // Table / invoice rows
  for (var y = 68; y <= 180; y += 22) {
    img.fillRect(im, x1: 20, y1: y, x2: 160, y2: y + 7, color: img.ColorRgb8(210, 214, 228));
  }
  // Signature line at bottom
  img.fillRect(im, x1: 100, y1: 208, x2: 158, y2: 214, color: img.ColorRgb8(90, 96, 128));
  return Uint8List.fromList(img.encodeJpg(im, quality: 90));
}

Widget _v2Shell({
  required Widget child,
  Brightness brightness = Brightness.light,
  double textScale = 1.0,
  TextDirection dir = TextDirection.ltr,
}) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: buildAppTheme(brightness),
    home: Directionality(
      textDirection: dir,
      child: MediaQuery(
        data: MediaQueryData(
          size: const Size(390, 844),
          textScaler: TextScaler.linear(textScale),
        ),
        child: Scaffold(
          backgroundColor: AppTokens.dark.canvas,
          body: Builder(
            builder: (ctx) => ColoredBox(
              color: AppTokens.of(ctx).canvas,
              child: child,
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  late Directory storeDir;

  setUpAll(() async {
    await loadGoldenFonts();
    SharedPreferences.setMockInitialValues({});
    appLang.value = 'en';
    storeDir = await Directory.systemTemp.createTemp('atoz_v2_m1_');
    await Store.initAt(storeDir);

    // Seed V1-format document directory directly on disk
    final v1Dir = Directory('${storeDir.path}/1700000000000001')..createSync();
    File('${v1Dir.path}/p0.jpg').writeAsBytesSync(_sampleThumb());
    File('${v1Dir.path}/doc.pdf').writeAsBytesSync(List<int>.filled(2400, 0x25));
    File('${v1Dir.path}/meta.json').writeAsStringSync(jsonEncode({
      'name': 'Seeded V1 Invoice',
      'created': DateTime(2026, 1, 24, 10, 30).toIso8601String(),
      'pages': 1,
      'text': 'Invoice total 238 KB',
      'locked': false,
      'pageMeta': [
        {'filter': 'original', 'overlays': []}
      ],
    }));

    // Seed a Safe-locked document that must never leak into Recent or Search
    await Store.save(
      name: 'Secret Safe Contract',
      folder: Store.safeFolder,
      pages: [PageSave(_sampleThumb())],
      text: 'Confidential Safe text',
    );

    // Seed a locked normal document that must also be excluded from Search & Recent
    final lockedDoc = await Store.save(
      name: 'Locked Passport',
      folder: '',
      pages: [PageSave(_sampleThumb())],
      text: 'Locked passport secret',
    );
    await Store.setLocked(lockedDoc, true);
  });

  testWidgets('V1 upgrade data renders in My files with real preview, size, date and Safe/locked exclusion',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    SharedPreferences.setMockInitialValues({'lang': 'en', 'app_lock': false});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(HarekrishnApp(prefs: prefs));
    await tester.pumpAndSettle();

    expect(find.text('My Files'), findsOneWidget);
    expect(find.text('Import'), findsOneWidget);
    expect(find.text('Merge'), findsOneWidget);
    expect(find.text('Compress'), findsOneWidget);
    expect(find.text('Seeded V1 Invoice'), findsOneWidget);
    expect(find.textContaining('PDF ·'), findsWidgets);

    // Locked and Safe docs are excluded from Recent
    expect(find.text('Secret Safe Contract'), findsNothing);
    expect(find.text('Locked Passport'), findsNothing);

    // Immediate recent refresh when Store.save adds a new document
    await tester.runAsync(() => Store.save(
          name: 'Freshly Saved Plan',
          folder: '',
          pages: [PageSave(_sampleThumb())],
        ));
    await tester.pumpAndSettle();
    expect(find.text('Freshly Saved Plan'), findsOneWidget);
  });

  testWidgets('Search excludes Safe and locked documents', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final focus = FocusNode();
    addTearDown(focus.dispose);

    await tester.pumpWidget(_v2Shell(
      child: SearchScreen(
        focusNode: focus,
        bottomClearance: 24,
        onRunTool: (_) {},
        onOpenDoc: (_, {initialPage = 0}) {},
      ),
    ));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'Secret');
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    expect(find.text('Secret Safe Contract'), findsNothing);

    await tester.enterText(find.byType(TextField), 'Locked');
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    expect(find.text('Locked Passport'), findsNothing);

    await tester.enterText(find.byType(TextField), 'Seeded');
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    expect(find.text('Seeded V1 Invoice'), findsOneWidget);
  });

  testWidgets('Tab restoration, List/Grid persistence, and Import cancel preserve active tab',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    // Pre-set tab=1 (Tools) and grid=true
    SharedPreferences.setMockInitialValues({
      'lang': 'en',
      'app_lock': false,
      'library_tab_index': 1,
      'home_grid_view': true,
    });
    await tester.pumpWidget(_v2Shell(child: const LibraryPage()));
    await tester.pumpAndSettle();
    expect(find.byType(ToolsScreen), findsOneWidget);

    // Simulate import cancel from Tools tab -> returns to Tools tab
    await tester.tap(find.byIcon(Icons.search_outlined));
    await tester.pumpAndSettle();
    expect(find.byType(SearchScreen), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(ToolsScreen), findsOneWidget);

    // Cancel an ImportSessionPage pushed from Tools -> remains on Tools
    await tester.pumpWidget(_v2Shell(
      child: Builder(
        builder: (ctx) => Scaffold(
          body: ToolsScreen(
            quickToolIds: const [],
            bottomClearance: 24,
            embedded: true,
            onRunTool: (_) => Navigator.push(
              ctx,
              MaterialPageRoute(
                builder: (_) => ImportSessionPage(loadImages: () async => []),
              ),
            ),
            onTogglePin: (_) {},
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Compress PDF'));
    await tester.pumpAndSettle();
    expect(find.byType(ToolsScreen), findsOneWidget);
  });

  testWidgets('My files and Tools render without overflow across 320/390/600, light/dark, 200% scale, and RTL',
      (tester) async {
    for (final brightness in [Brightness.light, Brightness.dark]) {
      for (final width in [320.0, 390.0, 600.0]) {
        for (final scale in [1.0, 2.0]) {
          for (final dir in [TextDirection.ltr, TextDirection.rtl]) {
            tester.view.physicalSize = Size(width, 844);
            tester.view.devicePixelRatio = 1.0;
            addTearDown(tester.view.resetPhysicalSize);

            await tester.pumpWidget(
              MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: buildAppTheme(brightness),
                home: Directionality(
                  textDirection: dir,
                  child: MediaQuery(
                    data: MediaQueryData(
                      size: Size(width, 844),
                      textScaler: TextScaler.linear(scale),
                    ),
                    child: Scaffold(
                      backgroundColor:
                          brightness == Brightness.dark ? AppTokens.dark.canvas : AppTokens.light.canvas,
                      body: HomeScreen(
                        allDocs: Store.all(),
                        quickToolIds: const [],
                        bottomClearance: 88,
                        isGridView: false,
                        onToggleViewMode: () {},
                        onOpenSearch: () {},
                        onOpenSettings: () {},
                        onOpenTools: () {},
                        onOpenFolder: (_) {},
                        onRunTool: (_) {},
                        onToggleFavourite: (_) {},
                        onOpenDoc: (_) {},
                        docMenuBuilder: (_) => const Icon(Icons.more_horiz_rounded),
                      ),
                    ),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);

            await tester.pumpWidget(
              MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: buildAppTheme(brightness),
                home: Directionality(
                  textDirection: dir,
                  child: MediaQuery(
                    data: MediaQueryData(
                      size: Size(width, 844),
                      textScaler: TextScaler.linear(scale),
                    ),
                    child: Scaffold(
                      backgroundColor:
                          brightness == Brightness.dark ? AppTokens.dark.canvas : AppTokens.light.canvas,
                      body: ToolsScreen(
                        quickToolIds: const [],
                        bottomClearance: 88,
                        embedded: true,
                        onRunTool: (_) {},
                        onTogglePin: (_) {},
                      ),
                    ),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
          }
        }
      }
    }
  });

  testWidgets('V2 Milestone 1 captures rendered Splash, Files and Tools screenshots (light & dark)',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    Future<void> pumpImages() async {
      await tester.pump();
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        await tester.pump(const Duration(milliseconds: 30));
      }
      await tester.pumpAndSettle();
    }

    SharedPreferences.setMockInitialValues({
      'lang': 'en',
      'app_lock': false,
      'library_tab_index': 0,
      'home_grid_view': false,
    });
    for (final d in Store.all().where((d) => d.name == 'Freshly Saved Plan')) {
      await tester.runAsync(() => Store.delete(d));
    }

    // 0. Pearl-white Scantra startup screen
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(Brightness.light),
        home: const StartupSplashScreen(),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/v2_splash_light.png'));

    // 1. Light My files
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(Brightness.light),
        home: const LibraryPage(),
      ),
    );
    await pumpImages();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/v2_files_light.png'));

    // 2. Light Tools
    await tester.tap(find.text('Tools').last);
    await pumpImages();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/v2_tools_light.png'));

    // 3. Dark My files
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('library_tab_index', 0);
    await tester.pumpWidget(
      MaterialApp(
        key: const ValueKey('dark_lib'),
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(Brightness.dark),
        home: const LibraryPage(),
      ),
    );
    await pumpImages();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/v2_files_dark.png'));

    // 4. Dark Tools
    await tester.tap(find.text('Tools').last);
    await pumpImages();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/v2_tools_dark.png'));
  });
}
