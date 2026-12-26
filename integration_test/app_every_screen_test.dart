import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdf_maker/camera_page.dart';
import 'package:pdf_maker/count_page.dart';
import 'package:pdf_maker/imaging.dart' show PageFilter;
import 'package:pdf_maker/design/startup_splash.dart';
import 'package:pdf_maker/edit_page.dart';
import 'package:pdf_maker/l10n.dart';
import 'package:pdf_maker/library_page.dart';
import 'package:pdf_maker/main.dart' show buildAppTheme;
import 'package:pdf_maker/math_page.dart';
import 'package:pdf_maker/onboarding.dart' show welcomedKey;
import 'package:pdf_maker/screens/import_session.dart';
import 'package:pdf_maker/store.dart';
import 'package:pdf_maker/tools/tool_registry.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Runs on an Android emulator or an iPhone simulator (see .github/workflows/test.yml).
/// It checks the screens that need no camera and no file chooser. The rest is in docs/TEST-CHECKLIST.md.
/// The lists build only what is on screen, so scroll until the item shows (or give up).
Future<bool> _scrollTo(WidgetTester tester, Finder item) async {
  if (item.evaluate().isNotEmpty) return true;
  final list = find.byType(Scrollable).hitTestable().first;
  for (final dy in [-300.0, 300.0]) {
    for (var i = 0; i < 40 && item.evaluate().isEmpty; i++) {
      await tester.drag(list, Offset(0, dy));
      await tester.pumpAndSettle();
    }
    if (item.evaluate().isNotEmpty) return true;
  }
  return false;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> start(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({welcomedKey: true, 'app_lock': false});
    appLang.value = 'en';
    await tester.pumpWidget(const StartupHost());
    // A slow emulator can still be on the splash screen after a few seconds, so wait for My Files.
    for (var i = 0; i < 120 && find.byType(LibraryPage).evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    await tester.pumpAndSettle(const Duration(seconds: 3));
  }

  /// Pumps until [item] is on screen. Fails loudly when it never shows.
  Future<void> waitForGone(WidgetTester tester, Finder item, String what, {int seconds = 90}) async {
    for (var i = 0; i < seconds * 4; i++) {
      await tester.pump(const Duration(milliseconds: 250));
      if (item.evaluate().isEmpty) return;
    }
    fail('Timed out waiting for $what');
  }

  Future<void> waitFor(WidgetTester tester, Finder item, String what, {int seconds = 90}) async {
    for (var i = 0; i < seconds * 2 && item.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(item, findsWidgets, reason: 'Never showed: $what');
  }

  /// Opens the camera from the Home Camera tile and waits until the live picture is there.
  Future<void> openLiveCamera(WidgetTester tester) async {
    await tester.tap(find.text(t('camera')).first);
    await tester.pump(const Duration(milliseconds: 500));
    await waitFor(tester, find.byKey(const Key('cam_live')), 'the live camera picture');
  }

  /// Presses the phone's Back button.
  Future<void> pressBack(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 600));
  }

  testWidgets('welcome tour: Continue through every slide, Get started opens Home', (tester) async {
    SharedPreferences.setMockInitialValues({'app_lock': false});
    appLang.value = 'en';
    await tester.pumpWidget(const StartupHost());
    await waitFor(tester, find.text(t('tourContinue')), 'the first tour slide');
    // Left alone, the tour moves to the next slide by itself.
    expect(find.text(t('tourG2T')), findsNothing);
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text(t('tourG2T')), findsWidgets);
    for (var i = 0; i < 4; i++) {
      await tester.tap(find.text(t('tourContinue')));
      await tester.pump(const Duration(milliseconds: 900));
    }
    await waitFor(tester, find.text(t('tourStart')), 'the last tour slide');
    await tester.tap(find.text(t('tourStart')));
    await tester.pump(const Duration(milliseconds: 500));
    await waitFor(tester, find.byType(LibraryPage), 'Home after the tour');
  });

  testWidgets('app starts on My Files', (tester) async {
    await start(tester);
    expect(find.byType(LibraryPage), findsOneWidget);
  });

  testWidgets('Tools screen shows every tool that is in the grid', (tester) async {
    await start(tester);
    await tester.tap(find.text(t('tools')).last);
    await tester.pumpAndSettle();
    // Convert tools are grouped into six tiles, so they are checked by the four group titles below.
    final missing = <String>[];
    for (final tool in allTools) {
      if (!tool.inToolsGrid || tool.category == ToolCategory.convert) continue;
      if (!await _scrollTo(tester, find.text(t(tool.titleKey)))) missing.add(tool.id);
    }
    expect(missing, isEmpty, reason: 'Tools missing from the Tools screen: $missing');
    for (final key in ['toPdf', 'toWord', 'toImage', 'toText', 'toExcel', 'toPpt']) {
      expect(await _scrollTo(tester, find.text(t(key))), isTrue, reason: key);
    }
  });

  testWidgets('camera: X closes the camera and does not open the editor', (tester) async {
    await start(tester);
    await openLiveCamera(tester);
    await tester.tap(find.byKey(const Key('cam_close')));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(find.byType(CameraPage), findsNothing);
    expect(find.byType(ImportSessionPage), findsNothing);
    expect(find.byType(LibraryPage), findsOneWidget);
  });

  testWidgets('camera: Back button closes the camera', (tester) async {
    await start(tester);
    await openLiveCamera(tester);
    await pressBack(tester);
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(find.byType(CameraPage), findsNothing);
    expect(find.byType(ImportSessionPage), findsNothing);
  });

  testWidgets('camera: tick opens the editor, Back returns to the camera, X leaves', (tester) async {
    await start(tester);
    await openLiveCamera(tester);
    await tester.tap(find.byKey(const Key('cam_shutter')));
    await waitFor(tester, find.byKey(const Key('cam_shot_0')), 'the photo in the strip');
    await tester.tap(find.byKey(const Key('cam_done')));
    await waitFor(tester, find.byType(ImportSessionPage), 'the crop screen');
    await pressBack(tester);
    await waitFor(tester, find.byKey(const Key('cam_shutter')), 'the camera after Back');
    expect(find.byType(ImportSessionPage), findsNothing);
    expect(find.byKey(const Key('cam_shot_0')), findsOneWidget, reason: 'the photo should be kept');
    await waitFor(tester, find.byKey(const Key('cam_live')), 'the live picture again');
    await tester.tap(find.byKey(const Key('cam_close')));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(find.byType(CameraPage), findsNothing);
    expect(find.byType(ImportSessionPage), findsNothing);
    expect(find.byType(LibraryPage), findsOneWidget);
  });

  testWidgets('ID card: Front only goes to the editor and Back returns to the camera', (tester) async {
    await start(tester);
    await tester.tap(find.text(t('tools')).last);
    await tester.pumpAndSettle();
    final idTitle = t(allTools.firstWhere((x) => x.id == 'id_card').titleKey);
    expect(await _scrollTo(tester, find.text(idTitle)), isTrue);
    await tester.tap(find.text(idTitle).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text(t('camera')).last);
    await tester.pump(const Duration(milliseconds: 500));
    await waitFor(tester, find.byKey(const Key('cam_live')), 'the live camera picture');
    expect(find.text(t('modeQr').toUpperCase()), findsNothing, reason: 'the ID card camera has no mode row');
    await tester.tap(find.byKey(const Key('cam_shutter')));
    await waitFor(tester, find.byType(EditPage), 'the editor (One side is the default)');
    await pressBack(tester);
    await waitFor(tester, find.byKey(const Key('cam_shutter')), 'the camera after Back');
    // Both sides: the first shot asks for the back, the second goes to the editor.
    await tester.tap(find.byKey(const Key('cam_both_sides')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('cam_shutter')));
    await waitFor(tester, find.text(t('cardBack')), 'the back of the card');
    await tester.pump(const Duration(seconds: 2));
    await tester.tap(find.byKey(const Key('cam_shutter')));
    await waitFor(tester, find.byType(EditPage), 'the editor after both sides');
  });


  testWidgets('Edit page: Refine, Size and Smart open and work, Delete asks first', (tester) async {
    final photo = img.Image(width: 500, height: 400);
    img.fill(photo, color: img.ColorRgb8(235, 235, 235));
    for (var y = 60; y < 340; y += 40) {
      img.fillRect(photo, x1: 60, y1: y, x2: 440, y2: y + 8, color: img.ColorRgb8(30, 30, 30));
    }
    final jpg = Uint8List.fromList(img.encodeJpg(photo));
    final page = PreparedEditorPage(id: 'p0', base: jpg, preview: jpg, shown: jpg, aspect: 400 / 500, filter: PageFilter.original);
    final page2 = PreparedEditorPage(id: 'p1', base: jpg, preview: jpg, shown: jpg, aspect: 400 / 500, filter: PageFilter.original);
    await tester.pumpWidget(MaterialApp(theme: buildAppTheme(Brightness.light), home: EditPage(preloaded: [page, page2])));
    await tester.pumpAndSettle();
    // Size: Square runs and the busy spinner goes away.
    await tester.tap(find.text(t('pageSize')).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(t('sizeSquare')));
    await tester.pump(const Duration(seconds: 1));
    await waitForGone(tester, find.byType(CircularProgressIndicator), 'Size to finish');
    // Refine: Sharpen, then Revert.
    await tester.tap(find.text(t('refine')).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(t('refSharpen')));
    await tester.pump(const Duration(seconds: 1));
    await waitForGone(tester, find.byType(CircularProgressIndicator), 'Sharpen to finish');
    await tester.tap(find.text(t('refine')).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(t('refRevert')));
    await tester.pump(const Duration(seconds: 1));
    await waitForGone(tester, find.byType(CircularProgressIndicator), 'Revert to finish');
    // Smart lists the four tools.
    await tester.tap(find.text(t('smart')).last);
    await tester.pumpAndSettle();
    for (final k in ['smartTranslate', 'smartSummary', 'smartRead', 'smartName']) {
      expect(find.text(t(k)), findsOneWidget, reason: k);
    }
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    // Delete asks first and Cancel keeps the page.
    await tester.tap(find.text(t('delete')).last);
    await tester.pumpAndSettle();
    expect(find.text(t('deletePage')), findsWidgets);
    await tester.tap(find.text(t('cancel')));
    await tester.pumpAndSettle();
    expect(find.byType(EditPage), findsOneWidget);
  });

  testWidgets('Count page counts discs in a photo', (tester) async {
    final im = img.Image(width: 600, height: 450);
    img.fill(im, color: img.ColorRgb8(215, 215, 215));
    for (var j = 0; j < 3; j++) {
      for (var i = 0; i < 4; i++) {
        img.fillCircle(im, x: 80 + i * 130, y: 80 + j * 130, radius: 20, color: img.ColorRgb8(60, 60, 60));
      }
    }
    await tester.pumpWidget(MaterialApp(theme: buildAppTheme(Brightness.light), home: CountPage(photo: Uint8List.fromList(img.encodePng(im)))));
    await waitFor(tester, find.byKey(const Key('count_total')), 'the total');
    await tester.pump(const Duration(seconds: 3));
    final n = int.parse(tester.widget<Text>(find.byKey(const Key('count_total'))).data!);
    expect(n, inInclusiveRange(11, 13));
  });


  testWidgets('Document menu: quick actions and groups open', (tester) async {
    await start(tester);
    final photo = img.Image(width: 300, height: 400);
    img.fill(photo, color: img.ColorRgb8(240, 240, 240));
    final doc = await tester.runAsync(
      () => Store.save(name: 'Menu test', folder: '', pages: [PageSave(Uint8List.fromList(img.encodeJpg(photo)))]),
    );
    await tester.tap(find.text(t('myFiles')).last);
    await tester.pumpAndSettle();
    final menu = find.byKey(Key('doc_menu_${doc!.id}'));
    for (var i = 0; i < 40 && menu.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    await tester.tap(menu);
    await tester.pumpAndSettle();
    for (final key in ['doc_quick_share', 'doc_quick_convert', 'doc_quick_smaller']) {
      expect(find.byKey(Key(key)), findsOneWidget, reason: key);
    }
    expect(find.text(t('docSplit')), findsOneWidget);
    expect(find.text(t('docPages')), findsOneWidget);
    await tester.tap(find.byKey(const Key('doc_quick_convert')));
    await tester.pumpAndSettle();
    expect(find.text('PowerPoint'), findsOneWidget);
    expect(find.text('Excel'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    await tester.runAsync(() => Store.delete(doc));
  });

  testWidgets('Settings screen opens and shows the version', (tester) async {
    await start(tester);
    await tester.tap(find.text(t('settings')).last);
    await tester.pumpAndSettle();
    expect(await _scrollTo(tester, find.textContaining('v1.2.')), isTrue);
  });

  testWidgets('Math solver gives the right answers', (tester) async {
    final cases = {'12 x 4 + 3': '51', '2x + 3 = 11': '4', '(2+3)*4': '20'};
    for (final c in cases.entries) {
      await tester.pumpWidget(MaterialApp(theme: buildAppTheme(Brightness.light), home: const MathPage()));
      await tester.enterText(find.byType(TextField), c.key);
      await tester.tap(find.text(t('solve')));
      await tester.pumpAndSettle();
      expect(find.textContaining(c.value), findsWidgets, reason: c.key);
    }
  });

  testWidgets('every language has a translation for the main labels', (tester) async {
    for (final code in langs.keys) {
      appLang.value = code;
      for (final key in ['tools', 'settings', 'myFiles', 'camera', 'solve', 'fromText']) {
        expect(t(key), isNotEmpty, reason: '$code $key');
        expect(t(key), isNot(key), reason: 'missing key $key in $code');
      }
    }
    appLang.value = 'en';
  });
}
