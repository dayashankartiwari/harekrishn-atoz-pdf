import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:pdf_maker/design/tokens.dart';
import 'package:pdf_maker/l10n.dart';
import 'package:pdf_maker/library_page.dart';
import 'package:pdf_maker/store.dart';
import 'package:pdf_maker/tools/tool_guide.dart';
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

}
