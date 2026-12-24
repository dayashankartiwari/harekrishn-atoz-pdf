import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdf_maker/design/startup_splash.dart';
import 'package:pdf_maker/l10n.dart';
import 'package:pdf_maker/library_page.dart';
import 'package:pdf_maker/main.dart' show buildAppTheme;
import 'package:pdf_maker/math_page.dart';
import 'package:pdf_maker/onboarding.dart' show welcomedKey;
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

  testWidgets('app starts on My Files', (tester) async {
    await start(tester);
    expect(find.byType(LibraryPage), findsOneWidget);
  });

  testWidgets('Tools screen shows every tool that is in the grid', (tester) async {
    await start(tester);
    await tester.tap(find.text(t('tools')).last);
    await tester.pumpAndSettle();
    // Convert tools are grouped into four tiles, so they are checked by the four group titles below.
    final missing = <String>[];
    for (final tool in allTools) {
      if (!tool.inToolsGrid || tool.category == ToolCategory.convert) continue;
      if (!await _scrollTo(tester, find.text(t(tool.titleKey)))) missing.add(tool.id);
    }
    expect(missing, isEmpty, reason: 'Tools missing from the Tools screen: $missing');
    for (final key in ['toPdf', 'toWord', 'toImage', 'toText']) {
      expect(await _scrollTo(tester, find.text(t(key))), isTrue, reason: key);
    }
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
