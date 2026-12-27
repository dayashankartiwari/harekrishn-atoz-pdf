import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdf_maker/ink_page.dart';
import 'package:pdf_maker/l10n.dart';

void main() {
  testWidgets('a short touch and a short stroke are both kept, not lost to the drag distance', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: InkPage()));
    final undo = find.ancestor(of: find.text(t('undo')), matching: find.bySubtype<OutlinedButton>());
    expect(tester.widget<OutlinedButton>(undo).onPressed, isNull);

    // A tap (the dot of an i, a full stop).
    final pad = find.byWidgetPredicate((w) => w is CustomPaint && w.painter.runtimeType.toString() == '_InkPainter');
    await tester.tapAt(tester.getCenter(pad));
    await tester.pump();
    expect(tester.widget<OutlinedButton>(undo).onPressed, isNotNull);

    // Undo removes it again.
    await tester.tap(undo);
    await tester.pump();
    expect(tester.widget<OutlinedButton>(undo).onPressed, isNull);

    // A stroke shorter than the drag distance still counts.
    final g = await tester.startGesture(tester.getCenter(pad));
    await g.moveBy(const Offset(8, 8));
    await g.up();
    await tester.pump();
    expect(tester.widget<OutlinedButton>(undo).onPressed, isNotNull);
    // Nothing left to read, so the automatic reading (which needs the phone's reader) does not start.
    await tester.tap(undo);
    await tester.pump(const Duration(seconds: 2));
  });
}
