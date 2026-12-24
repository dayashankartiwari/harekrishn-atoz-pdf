import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdf_maker/design/floating_dock.dart';
import 'package:pdf_maker/design/printer_splash.dart';
import 'package:pdf_maker/design/tokens.dart';
import 'package:pdf_maker/store.dart';
import 'package:pdf_maker/ui.dart' show GlassBackground;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late Directory tmpRoot;

  setUpAll(() async {
    tmpRoot = await Directory.systemTemp.createTemp('scanfam_ui3_');
    Store.root = tmpRoot;
  });

  tearDownAll(() async {
    try {
      await tmpRoot.delete(recursive: true);
    } catch (_) {}
  });
  testWidgets('Correction 2: FloatingDock is 100% opaque in Light (#FFFFFF) & Dark (#141E3C) when Reduced Effects ON, and toggles immediately', (tester) async {
    for (final brightness in [Brightness.light, Brightness.dark]) {
      reducedEffects.value = true;
      await tester.pumpWidget(
        MaterialApp(
          key: ValueKey(brightness),
          theme: ThemeData(brightness: brightness),
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: FloatingDock(
                currentIndex: 3,
                onSelect: (_) {},
                homeLabel: 'Home',
                filesLabel: 'My Files',
                toolsLabel: 'Tools',
                settingsLabel: 'Settings',
                addLabel: 'Add',
                onAdd: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(BackdropFilter), findsNothing);
      final expectedColor = brightness == Brightness.dark
          ? const Color(0xFF141E3C)
          : const Color(0xFFFFFFFF);
      final containers = tester.widgetList<Container>(find.byType(Container));
      final matchesOpaque = containers.any((c) {
        final d = c.decoration;
        return d is BoxDecoration && d.color == expectedColor && d.color!.a == 1.0;
      });
      expect(
        matchesOpaque,
        isTrue,
        reason: 'Containers for $brightness: ${containers.map((c) => c.decoration).toList()}',
      );

      // Toggle OFF -> glass BackdropFilter returns immediately
      reducedEffects.value = false;
      await tester.pump();
      expect(find.byType(BackdropFilter), findsOneWidget);
    }
    reducedEffects.value = false;
  });

  testWidgets('Correction 3: PrinterSplash renders GlassBackground immediately and accepts onComplete', (tester) async {
    SharedPreferences.setMockInitialValues({'reduced_effects': true});
    var completed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: PrinterSplash(onComplete: () => completed = true),
      ),
    );
    expect(find.byType(GlassBackground), findsOneWidget);
    expect(completed, isFalse);
  });
}
