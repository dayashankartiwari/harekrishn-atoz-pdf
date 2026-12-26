import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdf_maker/design/n_widgets.dart';
import 'package:pdf_maker/design/scanfam_action_tile.dart';
import 'package:pdf_maker/design/tokens.dart';
import 'package:pdf_maker/screens/home_screen.dart';
import 'package:pdf_maker/screens/tools_screen.dart';
import 'package:pdf_maker/store.dart';
import 'package:pdf_maker/tools/tool_registry.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late Directory tmpRoot;

  setUpAll(() async {
    tmpRoot = await Directory.systemTemp.createTemp('scanfam_optc_test_');
    Store.root = tmpRoot;
  });

  tearDownAll(() async {
    try {
      await tmpRoot.delete(recursive: true);
    } catch (_) {}
  });

  testWidgets('Home shortcuts match active mode (4x2, 3x2 Option C rollback, or legacy) and invoke callbacks', (tester) async {
    SharedPreferences.setMockInitialValues({});
    var camTapped = false;
    var galTapped = false;
    var filesTapped = false;
    final runTools = <String>[];

    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final width in [320.0, 360.0, 390.0, 430.0, 600.0]) {
      for (final scale in [1.0, 1.4]) {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1.0;
        await tester.pumpWidget(
          MaterialApp(
            key: ValueKey('home_${width}_$scale'),
            theme: ThemeData(brightness: Brightness.light),
            home: MediaQuery(
              data: MediaQueryData(size: Size(width, 900), textScaler: TextScaler.linear(scale)),
              child: Scaffold(
                body: HomeScreen(
                  allDocs: const [],
                  quickToolIds: const [],
                  bottomClearance: 100,
                  isGridView: false,
                  onToggleViewMode: () {},
                  onOpenSearch: () {},
                  onOpenTools: () {},
                  onOpenFolder: (_) {},
                  onCamera: () => camTapped = true,
                  onGallery: () => galTapped = true,
                  onFiles: () => filesTapped = true,
                  onRunTool: (t) => runTools.add(t.id),
                  onToggleFavourite: (_) {},
                  onOpenDoc: (_) {},
                  docMenuBuilder: (_) => const SizedBox.shrink(),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        if (kScanFamOptionC && kScanFamHome4x2) {
          final actionTiles = find.byType(ScanFamActionTile);
          expect(actionTiles, findsNWidgets(8));
          final firstGlass = tester.widget<NGlass>(
            find.descendant(of: actionTiles.first, matching: find.byType(NGlass)),
          );
          final firstIcon = tester.widget<NIconTile>(
            find.descendant(of: actionTiles.first, matching: find.byType(NIconTile)),
          );
          expect(firstGlass.radius, 16);
          if (scale == 1.0) expect(firstGlass.height, 90);

          final r0 = tester.getRect(actionTiles.at(0));
          final r1 = tester.getRect(actionTiles.at(1));
          final r3 = tester.getRect(actionTiles.at(3));
          final r4 = tester.getRect(actionTiles.at(4));
          final expectedHGap = (width - pageHorizontalMargin(width) * 2) >= 380 ? 12.0 : 10.0;
          expect(r1.left - r0.right, closeTo(expectedHGap, 0.5));
          expect(r4.top - r0.bottom, closeTo(12.0, 0.5));
          expect(r0.width, lessThanOrEqualTo(88.5));
          if (r0.width >= 74.0) {
            expect(firstIcon.size, 46);
          } else {
            expect(firstIcon.size, 40);
          }
          // Grid centered horizontally (equal outer margins)
          expect(r0.left, closeTo(width - r3.right, 1.0));
          if (scale == 1.0) {
            // ignore: avoid_print
            print(
              'HOME_4X2 width=$width tile=${r0.width.toStringAsFixed(1)}x${r0.height.toStringAsFixed(1)} '
              'icon=${firstIcon.size} hGap=${(r1.left - r0.right).toStringAsFixed(1)} '
              'vGap=${(r4.top - r0.bottom).toStringAsFixed(1)} '
              'margins=${r0.left.toStringAsFixed(1)}/${(width - r3.right).toStringAsFixed(1)}',
            );
          }
        } else if (kScanFamOptionC && !kScanFamHome4x2) {
          final actionTiles = find.byType(ScanFamActionTile);
          expect(actionTiles, findsNWidgets(6));
          final firstGlass = tester.widget<NGlass>(
            find.descendant(of: actionTiles.first, matching: find.byType(NGlass)),
          );
          final firstIcon = tester.widget<NIconTile>(
            find.descendant(of: actionTiles.first, matching: find.byType(NIconTile)),
          );
          expect(firstIcon.size, 46);
          expect(firstGlass.radius, 16);
          if (scale == 1.0) expect(firstGlass.height, 94);
          final r0 = tester.getRect(actionTiles.at(0));
          final r1 = tester.getRect(actionTiles.at(1));
          final r2 = tester.getRect(actionTiles.at(2));
          expect(r1.left - r0.right, closeTo(14.0, 0.5));
          if (width >= 360.0) expect(r0.width, closeTo(88.0, 0.5));
          expect(r0.left, closeTo(width - r2.right, 1.0));
        } else {
          final grid = tester.widget<GridView>(find.byType(GridView));
          final delegate = grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
          expect(delegate.crossAxisCount, 3);
          expect(delegate.crossAxisSpacing, 10);
          expect(delegate.mainAxisSpacing, 8);
          expect(find.byType(ScanFamActionTile), findsNothing);
        }
      }
    }

    // Verify all callbacks (including Split and Compress in 4x2 mode) at 390 dp
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1.0;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(brightness: Brightness.light),
        home: MediaQuery(
          data: const MediaQueryData(size: Size(390, 900)),
          child: Scaffold(
            body: HomeScreen(
              allDocs: const [],
              quickToolIds: const [],
              bottomClearance: 100,
              isGridView: false,
              onToggleViewMode: () {},
              onOpenSearch: () {},
              onOpenTools: () {},
              onOpenFolder: (_) {},
              onCamera: () => camTapped = true,
              onGallery: () => galTapped = true,
              onFiles: () => filesTapped = true,
              onRunTool: (t) => runTools.add(t.id),
              onToggleFavourite: (_) {},
              onOpenDoc: (_) {},
              docMenuBuilder: (_) => const SizedBox.shrink(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Camera'));
    await tester.tap(find.text('Files'));
    final galFinder = find.text('Gallery').evaluate().isNotEmpty ? find.text('Gallery') : find.text('Photos');
    await tester.tap(galFinder);
    await tester.tap(find.text('Sign'));
    await tester.tap(find.text('Merge'));
    await tester.tap(find.text('Text'));
    expect(camTapped, isTrue);
    expect(galTapped, isTrue);
    expect(filesTapped, isTrue);
    expect(runTools, containsAll(['sign_pdf', 'merge_pdfs', 'add_text']));
    if (kScanFamOptionC && kScanFamHome4x2) {
      await tester.tap(find.text('Split'));
      await tester.tap(find.text('Compress'));
      expect(runTools, containsAll(['split_pdf', 'compress_pdf']));
    }
  });

  testWidgets('Tools renders all 6 registry sections across widths, themes, RTL, large text & reduced effects', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final expectedCount = allTools.where((t) => t.inToolsGrid && t.category != ToolCategory.convert).length + 6;

    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final (width, scale, brightness, dir, opaque) in [
      (320.0, 1.0, Brightness.light, TextDirection.ltr, false),
      (360.0, 1.0, Brightness.light, TextDirection.ltr, false),
      (390.0, 1.0, Brightness.light, TextDirection.ltr, false),
      (430.0, 1.0, Brightness.dark, TextDirection.ltr, false),
      (600.0, 1.0, Brightness.light, TextDirection.ltr, true),
      (390.0, 1.5, Brightness.light, TextDirection.ltr, false),
      (390.0, 1.0, Brightness.light, TextDirection.rtl, false),
    ]) {
      tester.view.physicalSize = Size(width, 2200);
      tester.view.devicePixelRatio = 1.0;
      reducedEffects.value = opaque;
      await tester.pumpWidget(
        MaterialApp(
          key: ValueKey('tools_${width}_${scale}_${brightness.name}_${dir.name}_$opaque'),
          theme: ThemeData(brightness: brightness),
          home: Directionality(
            textDirection: dir,
            child: MediaQuery(
              data: MediaQueryData(size: Size(width, 1600), textScaler: TextScaler.linear(scale)),
              child: Scaffold(
                body: ToolsScreen(
                  quickToolIds: const ['merge_pdfs'],
                  bottomClearance: 100,
                  embedded: true,
                  onRunTool: (_) {},
                  onConvert: (_) {},
                  onTogglePin: (_) {},
                  onOpenSearch: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      if (kScanFamOptionC) {
        final actionTiles = find.byType(ScanFamActionTile);
        expect(actionTiles, findsNWidgets(expectedCount));
        final firstGlass = tester.widget<NGlass>(
          find.descendant(of: actionTiles.first, matching: find.byType(NGlass)),
        );
        final firstIcon = tester.widget<NIconTile>(
          find.descendant(of: actionTiles.first, matching: find.byType(NIconTile)),
        );
        expect(firstGlass.radius, 16);
        expect(firstIcon.size, 36);
        if (scale == 1.0) expect(firstGlass.height, 86);
      } else {
        expect(find.byType(ScanFamActionTile), findsNothing);
      }
    }
    reducedEffects.value = false;
  });

  testWidgets('Tools tap and long-press actions work', (tester) async {
    SharedPreferences.setMockInitialValues({});
    ToolSpec? tapped;
    ToolSpec? pinned;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(brightness: Brightness.light),
        home: MediaQuery(
          data: const MediaQueryData(size: Size(390, 1600)),
          child: Scaffold(
            body: ToolsScreen(
              quickToolIds: const [],
              bottomClearance: 100,
              embedded: true,
              onRunTool: (t) => tapped = t,
              onConvert: (_) {},
              onTogglePin: (t) => pinned = t,
              onOpenSearch: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final target = find.text('ID card');
    await tester.tap(target);
    await tester.pump();
    expect(tapped?.id, 'id_card');

    await tester.longPress(target);
    await tester.pumpAndSettle();
    final pinRow = find.text('Pin to Home');
    if (pinRow.evaluate().isNotEmpty) {
      await tester.tap(pinRow);
      await tester.pumpAndSettle();
      expect(pinned?.id, 'id_card');
    }
  });

  testWidgets('Each Convert tile reports its own key', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final keys = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(brightness: Brightness.light),
        home: MediaQuery(
          data: const MediaQueryData(size: Size(390, 1600)),
          child: Scaffold(
            body: ToolsScreen(
              quickToolIds: const [],
              bottomClearance: 100,
              embedded: true,
              onRunTool: (_) {},
              onConvert: keys.add,
              onTogglePin: (_) {},
              onOpenSearch: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final label in ['To PDF', 'To Word', 'To Image', 'To Text']) {
      await tester.tap(find.text(label));
      await tester.pump();
    }
    expect(keys, ['to_pdf', 'to_word', 'to_image', 'to_text']);
  });
}
