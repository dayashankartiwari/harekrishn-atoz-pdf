import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:pdf_maker/design/printer_splash.dart';
import 'package:pdf_maker/doc_detect.dart';
import 'package:pdf_maker/imaging.dart';
import 'package:pdf_maker/ocr.dart' show OcrTelemetry;
import 'package:pdf_maker/pickers.dart' show PickedImportBatch;
import 'package:pdf_maker/screens/import_session.dart';
import 'package:pdf_maker/smart_prepare.dart';
import 'package:pdf_maker/smart_scan.dart' show autoEnhance;
import 'package:pdf_maker/vision/vision_config.dart';
import 'package:pdf_maker/vision/vision_engine.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Vision V5 fallback switch and quad safety validation', () {
    final im = img.Image(width: 240, height: 320);
    img.fill(im, color: img.ColorRgb8(245, 245, 248));
    img.fillRect(im, x1: 30, y1: 40, x2: 210, y2: 70, color: img.ColorRgb8(40, 80, 180));

    final v5Res = VisionEngine.enhanceSmart(im);
    expect(v5Res.usedV5, isTrue);
    expect(v5Res.value.width, 240);
    expect(v5Res.value.height, 320);

    VisionConfig.globalEnableV5 = false;
    try {
      final legRes = VisionEngine.enhanceSmart(im);
      expect(legRes.usedV5, isFalse);
      expect(legRes.fallbackReason, 'disabled');
    } finally {
      VisionConfig.globalEnableV5 = true;
    }

    // Valid rectangular quad accepted
    const goodQuad = Quad((0.08, 0.08), (0.92, 0.08), (0.92, 0.92), (0.08, 0.92));
    expect(VisionEngine.validateQuad(goodQuad).isSafe, isTrue);

    // Tiny quad rejected
    const tinyQuad = Quad((0.40, 0.40), (0.55, 0.40), (0.55, 0.55), (0.40, 0.55));
    expect(VisionEngine.validateQuad(tinyQuad).isSafe, isFalse);

    // Non-convex bow-tie quad rejected
    const badQuad = Quad((0.1, 0.1), (0.9, 0.9), (0.9, 0.1), (0.1, 0.9));
    expect(VisionEngine.validateQuad(badQuad).isSafe, isFalse);

    // Deskew guard refuses aggressive rotation on uncertain pages
    expect(VisionEngine.safeDeskewAngle(6.2, hasConfidentQuad: false), 0.0);
    expect(VisionEngine.safeDeskewAngle(-1.8, hasConfidentQuad: false), -1.8);
    expect(VisionEngine.safeDeskewAngle(6.2, hasConfidentQuad: true), 6.2);
  });

  test('PageFilter.original preserves exact source bytes', () async {
    final im = img.Image(width: 64, height: 64);
    img.fill(im, color: img.ColorRgb8(120, 150, 200));
    final bytes = Uint8List.fromList(img.encodeJpg(im, quality: 92));
    final out = await applyFilter(bytes, PageFilter.original);
    expect(identical(out, bytes), isTrue);
  });

  test('Content-safe binding trim protects illustrations near edge', () {
    final im = img.Image(width: 400, height: 400);
    img.fill(im, color: img.ColorRgb8(250, 250, 250));
    // Yellow/blue illustration close to right edge (simulating 05_complete_angled smiley)
    img.fillCircle(im, x: 365, y: 60, radius: 22, color: img.ColorRgb8(250, 200, 30));
    final decision = VisionEngine.checkBindingSafety(im, side: 'right', proposedTrimPx: 55);
    expect(decision.rejected, isTrue);
    expect(decision.acceptedTrimPx, 0);
    expect(decision.protectedHitsAtProposed, greaterThan(50));
  });

  test('Vision V5 benchmark and comparison on 5 Vision Lab real photos', () {
    final inputDir = Directory('/Volumes/MacProjects/Projects/Antigravity/ScanFam-Vision-Lab/input');
    if (!inputDir.existsSync()) {
      // ignore: avoid_print
      print('SKIP: Vision Lab input directory unavailable');
      return;
    }
    final outDir = Directory('docs/v2/vision-v5-comparisons')..createSync(recursive: true);
    const names = [
      '01_printed.jpeg',
      '02_perspective.jpeg',
      '03_shadow.jpeg',
      '04_complete_page.jpeg',
      '05_complete_angled.jpeg',
    ];

    for (final name in names) {
      final f = File('${inputDir.path}/$name');
      if (!f.existsSync()) continue;
      final orig = img.decodeImage(f.readAsBytesSync())!;

      // Downscale comparison strip thumbnail slightly for fast deterministic reporting
      final work = orig.width > 900 ? img.copyResize(orig, width: 900) : orig.clone();

      final swLeg = Stopwatch()..start();
      final leg = autoEnhance(work);
      swLeg.stop();

      final swV5 = Stopwatch()..start();
      final v5Res = VisionEngine.enhanceSmart(work);
      swV5.stop();
      expect(v5Res.usedV5, isTrue);

      final v5 = v5Res.value;
      // Compute mean luma and colour-content retention
      double meanLuma(img.Image im) {
        final px = im.getBytes(order: img.ChannelOrder.rgb);
        var s = 0.0;
        for (var i = 0; i < px.length; i += 3) {
          s += 0.299 * px[i] + 0.587 * px[i + 1] + 0.114 * px[i + 2];
        }
        return s / (im.width * im.height);
      }

      final bCheck = VisionEngine.checkBindingSafety(
        work,
        side: 'right',
        proposedTrimPx: (work.width * 0.09).round(),
      );

      // Build side-by-side comparison PNG (Original | Existing autoEnhance | Mobile V5)
      final tileW = 360;
      final tileH = (work.height * (tileW / work.width)).round();
      final tOrig = img.copyResize(work, width: tileW, height: tileH);
      final tLeg = img.copyResize(leg, width: tileW, height: tileH);
      final tV5 = img.copyResize(v5, width: tileW, height: tileH);
      final strip = img.Image(width: tileW * 3 + 16, height: tileH);
      img.fill(strip, color: img.ColorRgb8(24, 28, 36));
      img.compositeImage(strip, tOrig, dstX: 0, dstY: 0);
      img.compositeImage(strip, tLeg, dstX: tileW + 8, dstY: 0);
      img.compositeImage(strip, tV5, dstX: tileW * 2 + 16, dstY: 0);
      File('${outDir.path}/${name.replaceAll('.jpeg', '_compare.png')}')
          .writeAsBytesSync(img.encodePng(strip, level: 3));

      // ignore: avoid_print
      print(
        'V5_BENCH $name size=${work.width}x${work.height} '
        'legacyMs=${swLeg.elapsedMilliseconds} v5Ms=${swV5.elapsedMilliseconds} '
        'origLuma=${meanLuma(work).toStringAsFixed(1)} '
        'legLuma=${meanLuma(leg).toStringAsFixed(1)} '
        'v5Luma=${meanLuma(v5).toStringAsFixed(1)} '
        'rightTrimRejected=${bCheck.rejected} hits=${bCheck.protectedHitsAtProposed}',
      );
    }
  });

  testWidgets('ImportSessionPage handles picker cancellation and uses its own context', (tester) async {
    SharedPreferences.setMockInitialValues({});
    BuildContext? receivedCtx;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (ctx) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.push(
                ctx,
                MaterialPageRoute<void>(
                  builder: (_) => ImportSessionPage(
                    skipCrop: true,
                    loadBatchWithContext: (sessionCtx) async {
                      receivedCtx = sessionCtx;
                      return const PickedImportBatch(paths: [], isPdfPage: []);
                    },
                  ),
                ),
              ),
              child: const Text('Open Import'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open Import'));
    await tester.pumpAndSettle();
    expect(receivedCtx, isNotNull);
    // Cancel pops back cleanly to originating screen without crash
    expect(find.text('Open Import'), findsOneWidget);
  });

  testWidgets('ImportSessionPage shows recoverable error state on import exception', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      MaterialApp(
        home: ImportSessionPage(
          skipCrop: true,
          loadBatchWithContext: (_) async => throw StateError('corrupt_pdf_fixture'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('corrupt_pdf_fixture'), findsOneWidget);
  });

  test('V5.1: smartPrepare completes without invoking MLKit OCR', () async {
    OcrTelemetry.reset();
    final im = img.Image(width: 900, height: 1200);
    img.fill(im, color: img.ColorRgb8(245, 245, 248));
    for (var y = 120; y < 1000; y += 70) {
      img.fillRect(im, x1: 90, y1: y, x2: 780, y2: y + 8, color: img.ColorRgb8(45, 50, 60));
    }
    final jpg = Uint8List.fromList(img.encodeJpg(im, quality: 90));
    final sw = Stopwatch()..start();
    final (outBytes, info) = await smartPrepare(jpg);
    sw.stop();
    expect(outBytes.isNotEmpty, isTrue);
    expect(info.firstLine, isEmpty);
    expect(OcrTelemetry.invocationCount, 0);
    // ignore: avoid_print
    print('V5.1.1_SMART_PREPARE: ${sw.elapsedMilliseconds}ms (measured ocrCalls=${OcrTelemetry.invocationCount})');
  });

  testWidgets('V5.1: PrinterSplash does not flash solid white and iOS launch assets use ScanFam', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const MaterialApp(home: PrinterSplash()));
    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(scaffold.backgroundColor, isNot(Colors.white));
    expect(
      scaffold.backgroundColor == const Color(0xFF0A1330) ||
          scaffold.backgroundColor == const Color(0xFFFBF8F1),
      isTrue,
    );
    expect(File('ios/Runner/Assets.xcassets/ScanFamLaunchImage.imageset/LaunchImage@3x.png').existsSync(), isTrue);
    expect(File('ios/Runner/Assets.xcassets/ScanFamLaunchImage.imageset/LaunchImage-dark@3x.png').existsSync(), isTrue);
    final storyboard = File('ios/Runner/Base.lproj/LaunchScreen.storyboard').readAsStringSync();
    expect(storyboard, contains('ScanFamLaunchImage'));
    final colorset = File('ios/Runner/Assets.xcassets/SplashBackground.colorset/Contents.json').readAsStringSync();
    expect(colorset, contains('0.984')); // #FBF8F1 light ivory
    expect(colorset, contains('0.039')); // #0A1330 dark navy
  });
}
