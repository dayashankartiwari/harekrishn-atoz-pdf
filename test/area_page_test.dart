import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pdf_maker/area_page.dart';
import 'package:pdf_maker/l10n.dart';

void main() {
  testWidgets('Area page: mark the sheet, tap three corners, get an area; two points give a length', (tester) async {
    tester.view.physicalSize = const Size(900, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final im = img.Image(width: 600, height: 450);
    img.fill(im, color: img.ColorRgb8(200, 200, 200));
    await tester.pumpWidget(MaterialApp(home: AreaPage(photo: img.encodePng(im))));
    await tester.runAsync(() => Future.delayed(const Duration(seconds: 1)));
    await tester.pump();
    await tester.tap(find.text(t('next')));
    await tester.pump();
    final box = tester.getRect(find.byKey(const Key('area_canvas')));
    String summary() => tester.widget<Text>(find.byKey(const Key('area_summary'))).data!;
    expect(summary(), t('areaTapCorners'));
    await tester.tapAt(box.topLeft + Offset(box.width * 0.1, box.height * 0.1));
    await tester.pump();
    await tester.tapAt(box.topLeft + Offset(box.width * 0.9, box.height * 0.1));
    await tester.pump();
    expect(summary(), anyOf(contains('cm'), contains(' m')), reason: 'two points give a length');
    await tester.tapAt(box.topLeft + Offset(box.width * 0.9, box.height * 0.9));
    await tester.pump();
    expect(summary(), anyOf(contains('cm²'), contains('m²')), reason: 'three points give an area');
    await tester.tap(find.byKey(const Key('area_undo')));
    await tester.pump();
    expect(summary(), anyOf(contains('cm'), contains(' m')));
  });
}
