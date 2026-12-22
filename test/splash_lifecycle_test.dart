import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdf_maker/design/printer_splash.dart';
import 'package:pdf_maker/design/scanfam_mark.dart';
import 'package:pdf_maker/ui.dart' show GlassBackground;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('PrinterSplash holds static ScanFam brand screen when Reduced Effects is enabled', (tester) async {
    SharedPreferences.setMockInitialValues({'reduced_effects': true});
    var completed = false;

    await tester.runAsync(() => MarkImages.load());
    await tester.pumpWidget(
      MaterialApp(
        home: PrinterSplash(onComplete: () => completed = true),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    // Must NOT skip branding in 1 frame; static brand screen stays visible.
    expect(find.byType(GlassBackground), findsOneWidget);
    expect(find.text('ScanFam'), findsOneWidget);
    expect(completed, isFalse);

    // After the 1200ms legible hold, completion fires exactly once.
    await tester.pump(const Duration(milliseconds: 1100));
    expect(completed, isTrue);
  });

  testWidgets('PrinterSplash plays full printer animation when Reduced Effects is disabled', (tester) async {
    SharedPreferences.setMockInitialValues({'reduced_effects': false});
    var completedCount = 0;

    await tester.runAsync(() => MarkImages.load());
    await tester.pumpWidget(
      MaterialApp(
        home: PrinterSplash(onComplete: () => completedCount++),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // Still animating at 1s and 3s
    await tester.pump(const Duration(milliseconds: 1000));
    expect(completedCount, 0);
    await tester.pump(const Duration(milliseconds: 2000));
    expect(completedCount, 0);

    // Completes after ~4.6s
    await tester.pump(const Duration(milliseconds: 1700));
    await tester.pump(const Duration(milliseconds: 100));
    expect(completedCount, 1);
  });
}
