import 'dart:io';

import 'package:pdf_maker/design/tokens.dart';
import 'package:pdf_maker/l10n.dart';
import 'package:pdf_maker/screens/save_pdf_sheet.dart';
import 'package:pdf_maker/store.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _appShell(Widget home) {
  return MaterialApp(
    theme: ThemeData.dark().copyWith(extensions: const [AppTokens.dark]),
    home: home,
  );
}

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    appLang.value = 'en';
    final tmp = await Directory.systemTemp.createTemp('atoz_rev05_1_');
    await Store.initAt(tmp);
  });

  testWidgets(
    'Rev 05.1 SavePdfSheet keeps keyboard closed by default and dismisses focus when changing PDF options',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        _appShell(
          Builder(
            builder: (ctx) => Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () => showSavePdfSheet(
                    ctx,
                    initialName: 'TestDoc',
                    pageCount: 2,
                  ),
                  child: const Text('OpenSave'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('OpenSave'));
      await tester.pumpAndSettle();

      bool textFieldFocused() => tester
          .widgetList<EditableText>(find.byType(EditableText))
          .any((e) => e.focusNode.hasFocus);

      // Keyboard closed by default (no focus on EditableText)
      expect(textFieldFocused(), isFalse);

      // Tap name field to focus it
      await tester.tap(find.byType(TextField).first);
      await tester.pump();
      expect(textFieldFocused(), isTrue);

      // Expand PDF options -> dismisses keyboard
      await tester.tap(find.text('PDF options'));
      await tester.pumpAndSettle();
      expect(textFieldFocused(), isFalse);

      // Focus name again, then tap A4 -> dismisses keyboard
      await tester.tap(find.byType(TextField).first);
      await tester.pump();
      expect(textFieldFocused(), isTrue);
      await tester.tap(find.text('A4'));
      await tester.pump();
      expect(textFieldFocused(), isFalse);

      // Tap Small chip -> stays unfocused
      await tester.tap(find.text('Small'));
      await tester.pump();
      expect(textFieldFocused(), isFalse);

      // Tap Custom -> shows numeric keyboard field & presets
      await tester.tap(find.text('Custom'));
      await tester.pumpAndSettle();
      expect(find.text('200 KB'), findsOneWidget);
    },
  );

}
