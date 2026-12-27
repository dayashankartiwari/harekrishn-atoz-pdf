import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf_maker/text_box.dart';

void main() {
  _sheetTests();
  testWidgets('a text box is drawn as a picture', (tester) async {
    await tester.runAsync(() async {
      final plain = await renderTextBox(const TextBoxSpec(text: 'Paid in full'));
      expect(plain.width, greaterThan(50));
      expect(plain.height, greaterThan(20));
      expect(plain.png.isNotEmpty, isTrue);
    });
  });

  testWidgets('size, padding and rotation change the picture', (tester) async {
    await tester.runAsync(() async {
      const base = TextBoxSpec(text: 'Paid in full');
      final small = await renderTextBox(base);
      final big = await renderTextBox(base.copyWith(size: 48));
      expect(big.width, greaterThan(small.width));
      final padded = await renderTextBox(base.copyWith(padding: 30));
      expect(padded.height, greaterThan(small.height));
      final turned = await renderTextBox(base.copyWith(rotation: 90));
      expect(turned.height, greaterThan(turned.width * 0.5));
      expect((turned.height - small.width).abs(), lessThan(8));
    });
  });

  testWidgets('every border, a fill, a shadow and a highlight draw without error', (tester) async {
    await tester.runAsync(() async {
      for (final b in TextBoxBorder.values) {
        final r = await renderTextBox(
          TextBoxSpec(
            text: 'Line one\nLine two',
            border: b,
            fill: Colors.yellow,
            highlight: Colors.green,
            shadow: true,
            opacity: 0.6,
            underline: true,
            strike: true,
            italic: true,
            bold: true,
            align: TextAlign.right,
          ),
        );
        expect(r.png.isNotEmpty, isTrue, reason: '$b');
      }
    });
  });

  test('clearing the fill and the highlight works', () {
    const s = TextBoxSpec(fill: Colors.red, highlight: Colors.blue);
    expect(s.copyWith(clearFill: true).fill, isNull);
    expect(s.copyWith(clearHighlight: true).highlight, isNull);
    expect(s.copyWith(size: 30).fill, Colors.red);
  });
}

void _sheetTests() {
  Future<void> open(WidgetTester tester, {bool document = false}) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) => TextButton(onPressed: () => showTextBoxEditor(c, document: document), child: const Text('go')),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
  }

  testWidgets('editor: tabs and style buttons answer at once', (tester) async {
    await open(tester);
    await tester.enterText(find.byType(TextField), 'hello');
    await tester.tap(find.text('Style'));
    await tester.pump();
    await tester.tap(find.text('Serif'));
    await tester.pump();
    await tester.tap(find.text('B'));
    await tester.pump();
    await tester.tap(find.text('Colour'));
    await tester.pump();
    expect(find.text('Box'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('editor: document mode has no Box or Place tab', (tester) async {
    await open(tester, document: true);
    expect(find.text('Box'), findsNothing);
    expect(find.text('Place'), findsNothing);
    expect(find.text('Style'), findsOneWidget);
  });
}
