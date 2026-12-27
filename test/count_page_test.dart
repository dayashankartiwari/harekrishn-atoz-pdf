import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pdf_maker/count_page.dart';

void main() {
  testWidgets('Count page counts the objects and a tap adds and removes a mark', (tester) async {
    tester.view.physicalSize = const Size(900, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final im = img.Image(width: 600, height: 450);
    img.fill(im, color: img.ColorRgb8(215, 215, 215));
    for (var j = 0; j < 3; j++) {
      for (var i = 0; i < 4; i++) {
        img.fillCircle(im, x: 80 + i * 130, y: 80 + j * 130, radius: 20, color: img.ColorRgb8(60, 60, 60));
      }
    }
    final png = img.encodePng(im);
    await tester.pumpWidget(MaterialApp(home: CountPage(photo: png)));
    await tester.runAsync(() => Future.delayed(const Duration(seconds: 3)));
    await tester.pump();
    String total() => (tester.widget<Text>(find.byKey(const Key('count_total')))).data!;
    expect(int.parse(total()), inInclusiveRange(11, 13), reason: 'drew 12');
    final before = int.parse(total());
    // Add or remove mode: a tap on an empty corner adds a mark.
    await tester.tap(find.byKey(const Key('count_tool_edit')));
    await tester.pump();
    final box = tester.getRect(find.byKey(const Key('count_canvas')));
    await tester.tapAt(box.topLeft + const Offset(6, 6));
    await tester.pump();
    expect(int.parse(total()), before + 1);
    await tester.tapAt(box.topLeft + const Offset(6, 6));
    await tester.pump();
    expect(int.parse(total()), before);
    // Every kind runs and keeps the counting working.
    for (final k in ['kindCoins', 'kindPills']) {
      await tester.tap(find.byKey(Key('count_$k')));
      await tester.runAsync(() => Future.delayed(const Duration(seconds: 2)));
      await tester.pump();
      expect(int.parse(total()), greaterThan(0), reason: k);
    }
  });
}
