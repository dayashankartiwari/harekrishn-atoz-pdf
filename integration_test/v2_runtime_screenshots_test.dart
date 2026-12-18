import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdf_maker/design/startup_splash.dart';
import 'package:pdf_maker/l10n.dart';
import 'package:pdf_maker/main.dart';
import 'package:pdf_maker/onboarding.dart' show appTheme;
import 'package:pdf_maker/store.dart';
import 'package:shared_preferences/shared_preferences.dart';

Uint8List _docThumb(String accentType) {
  final im = img.Image(width: 220, height: 300);
  img.fill(im, color: img.ColorRgb8(255, 255, 255));
  final barColor = accentType == 'invoice'
      ? img.ColorRgb8(67, 56, 224)
      : img.ColorRgb8(15, 118, 110);
  img.fillRect(im, x1: 24, y1: 26, x2: 120, y2: 40, color: barColor);
  img.fillRect(im, x1: 24, y1: 52, x2: 196, y2: 60, color: img.ColorRgb8(180, 184, 204));
  for (var y = 84; y <= 224; y += 26) {
    img.fillRect(im, x1: 24, y1: y, x2: 196, y2: y + 9, color: img.ColorRgb8(216, 220, 232));
  }
  img.fillRect(im, x1: 120, y1: 256, x2: 194, y2: 264, color: img.ColorRgb8(80, 86, 116));
  return Uint8List.fromList(img.encodeJpg(im, quality: 92));
}

Future<void> _saveShot(
  IntegrationTestWidgetsFlutterBinding binding,
  String name,
) async {
  await binding.convertFlutterSurfaceToImage();
  await binding.takeScreenshot(name);
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Capture all 8 V2 Milestone 1 runtime screenshots on iOS Simulator', (tester) async {
    await Store.init();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('library_tab_index', 0);
    await prefs.setBool('home_grid_view', false);
    await prefs.setBool('app_lock', false);
    appLang.value = 'en';

    // 1. Startup screen
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(Brightness.light),
        home: const StartupSplashScreen(),
      ),
    );
    await tester.pump();
    await Future<void>.delayed(const Duration(milliseconds: 250));
    await tester.pump(const Duration(milliseconds: 500));
    await _saveShot(binding, 'startup');

    // Clear existing docs for clean Empty state screenshot
    for (final d in Store.all()) {
      await Store.delete(d);
    }

    // 2. Empty state (My Files light)
    appTheme.value = ThemeMode.light;
    await tester.pumpWidget(HarekrishnApp(prefs: prefs));
    await tester.pumpAndSettle();
    await _saveShot(binding, 'empty_state');

    // Seed realistic sample PDFs
    await Store.save(
      name: 'Invoice',
      folder: '',
      pages: [PageSave(_docThumb('invoice'))],
    );
    await Store.save(
      name: 'Project plan',
      folder: '',
      pages: [PageSave(_docThumb('plan'))],
    );
    await Store.save(
      name: 'Receipt',
      folder: '',
      pages: [PageSave(_docThumb('invoice'))],
    );
    await Store.save(
      name: 'Agreement',
      folder: '',
      pages: [PageSave(_docThumb('plan'))],
    );
    await tester.pumpAndSettle();
    await Future<void>.delayed(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();

    // 3. My Files light
    await _saveShot(binding, 'my_files_light');

    // 4. Folders selector menu / view
    await tester.tap(find.text('Recent'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Folders').last);
    await tester.pumpAndSettle();
    await _saveShot(binding, 'folders');

    // Switch back to Recent
    await tester.tap(find.text('Folders').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Recent').last);
    await tester.pumpAndSettle();

    // 5. Tools light
    await tester.tap(find.text('Tools').last);
    await tester.pumpAndSettle();
    await _saveShot(binding, 'tools_light');

    // 6. Settings
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    await _saveShot(binding, 'settings');
    await tester.pageBack();
    await tester.pumpAndSettle();

    // 7. Tools dark
    appTheme.value = ThemeMode.dark;
    await tester.pumpAndSettle();
    await _saveShot(binding, 'tools_dark');

    // 8. My Files dark
    await tester.tap(find.text('Files').last);
    await tester.pumpAndSettle();
    await _saveShot(binding, 'my_files_dark');
  });
}
