import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint, kDebugMode;
import 'package:flutter/painting.dart' show Rect, decodeImageFromList;
import 'package:flutter/services.dart' show MethodChannel;
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:typed_data';

import 'imaging.dart';
import 'mask_match.dart';
import 'pdf_builder.dart';

/// Real runtime telemetry for MLKit OCR invocations (no hardcoded claims,
/// never logs private document contents).
class OcrTelemetry {
  OcrTelemetry._();

  static int invocationCount = 0;
  static int activeRecognizers = 0;
  static String? lastCaller;
  static String? lastOperation;
  static String? lastScript;
  static int? lastDurationMs;
  static bool? lastSucceeded;

  static void reset() {
    invocationCount = 0;
    activeRecognizers = 0;
    lastCaller = null;
    lastOperation = null;
    lastScript = null;
    lastDurationMs = null;
    lastSucceeded = null;
  }

  static Map<String, Object?> snapshot() => {
    'invocationCount': invocationCount,
    'activeRecognizers': activeRecognizers,
    'lastCaller': lastCaller,
    'lastOperation': lastOperation,
    'lastScript': lastScript,
    'lastDurationMs': lastDurationMs,
    'lastSucceeded': lastSucceeded,
  };
}

bool? _cachedNativeOcrAvailable;

/// Checks whether the bundled native MLKit text-recognition model resources
/// exist before calling `TextRecognizer`, preventing an unrecoverable native
/// `NSException`/`SIGABRT` under iOS SwiftPM (`google-mlkit-swiftpm 9.0.3`
/// ships a 6.4 KB stub framework without OCR detector resource bundles).
bool isNativeOcrAvailable() {
  final cached = _cachedNativeOcrAvailable;
  if (cached != null) return cached;
  if (!Platform.isIOS) {
    _cachedNativeOcrAvailable = true;
    return true;
  }
  try {
    final exeDir = File(Platform.resolvedExecutable).parent;
    final fwDir = Directory('${exeDir.path}/Frameworks/MLKitTextRecognition.framework');
    final hasBundle =
        fwDir.existsSync() &&
        fwDir.listSync().any(
          (e) =>
              e.path.endsWith('.bundle') ||
              e.path.toLowerCase().contains('resources'),
        );
    // Also check top-level app bundle for CocoaPods-style resource bundles.
    final hasAppBundle = exeDir.existsSync() &&
        exeDir.listSync().any((e) {
          final name = e.path.split('/').last.toLowerCase();
          return name.endsWith('.bundle') &&
              (name.contains('textdetector') || name.contains('latinocr') || name.contains('mlkittextrecognition'));
        });
    _cachedNativeOcrAvailable = hasBundle || hasAppBundle;
  } catch (_) {
    _cachedNativeOcrAvailable = false;
  }
  return _cachedNativeOcrAvailable!;
}

Future<void> _ocrLock = Future<void>.value();

const _visionOcrChannel = MethodChannel('com.scanfam.vision_ocr');

/// True when either bundled MLKit OCR model resources exist OR we are on iOS
/// where the built-in offline Apple Vision (`VNRecognizeTextRequest`) channel
/// provides full on-device text recognition without SwiftPM resource crashes.
bool isOcrBackendAvailable() => Platform.isIOS || isNativeOcrAvailable();

Future<Map<String, dynamic>> _invokeAppleVision(String filePath, OcrScript script) async {
  final raw = await _visionOcrChannel.invokeMethod<dynamic>('recognizeText', {
    'path': filePath,
    'script': script.name,
  });
  if (raw is! Map) {
    throw StateError('Invalid response from Apple Vision OCR');
  }
  return Map<String, dynamic>.from(raw);
}

Future<T> _withOcrLock<T>({
  required String caller,
  required String operation,
  required OcrScript script,
  required Future<T> Function() action,
}) {
  final prev = _ocrLock;
  final completer = Completer<void>();
  _ocrLock = completer.future;
  return prev.then((_) async {
    if (!isOcrBackendAvailable()) {
      throw UnsupportedError('On-device OCR backend is unavailable.');
    }
    final sw = Stopwatch()..start();
    OcrTelemetry.invocationCount++;
    OcrTelemetry.activeRecognizers++;
    OcrTelemetry.lastCaller = caller;
    OcrTelemetry.lastOperation = operation;
    OcrTelemetry.lastScript = script.name;
    var ok = false;
    try {
      final res = await action();
      ok = true;
      return res;
    } finally {
      sw.stop();
      OcrTelemetry.activeRecognizers--;
      OcrTelemetry.lastDurationMs = sw.elapsedMilliseconds;
      OcrTelemetry.lastSucceeded = ok;
      final backend = (Platform.isIOS && !isNativeOcrAvailable()) ? 'apple_vision' : 'mlkit';
      if (kDebugMode) {
        debugPrint(
          '[OCR] backend=$backend caller=$caller op=$operation script=${script.name} '
          'count=${OcrTelemetry.invocationCount} ms=${sw.elapsedMilliseconds} ok=$ok',
        );
      }
      completer.complete();
    }
  });
}

/// Writing systems the text reader can be set to. Latin covers English.
enum OcrScript {
  latin('English and other Latin', TextRecognitionScript.latin),
  devanagari('Hindi, Marathi (Devanagari)', TextRecognitionScript.devanagiri),
  chinese('Chinese', TextRecognitionScript.chinese),
  japanese('Japanese', TextRecognitionScript.japanese),
  korean('Korean', TextRecognitionScript.korean);

  const OcrScript(this.label, this.mlkit);

  final String label;
  final TextRecognitionScript mlkit;
}

const _scriptKey = 'ocr_script';

Future<OcrScript> loadOcrScript() async {
  final name = (await SharedPreferences.getInstance()).getString(_scriptKey);
  return OcrScript.values.firstWhere((s) => s.name == name, orElse: () => OcrScript.latin);
}

Future<void> saveOcrScript(OcrScript s) async =>
    (await SharedPreferences.getInstance()).setString(_scriptKey, s.name);

/// Reads image width & height from JPEG/PNG headers without decoding the full bitmap.
Future<(int, int)> readImageDimensions(Uint8List bytes) async {
  // PNG: 8-byte signature + IHDR chunk (width at 16..19, height at 20..23)
  if (bytes.length >= 24 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47) {
    final bd = ByteData.sublistView(bytes);
    return (bd.getUint32(16), bd.getUint32(20));
  }
  // JPEG: scan SOF0..SOF3 / SOF5..SOF7 / SOF9..SOF11 / SOF13..SOF15 markers
  if (bytes.length >= 4 && bytes[0] == 0xFF && bytes[1] == 0xD8) {
    var i = 2;
    while (i + 8 < bytes.length) {
      if (bytes[i] != 0xFF) {
        i++;
        continue;
      }
      while (i < bytes.length && bytes[i] == 0xFF) {
        i++;
      }
      if (i >= bytes.length) break;
      final marker = bytes[i++];
      if (marker == 0xD9 || marker == 0xDA) break; // EOI or SOS
      if (marker == 0x00 || marker == 0x01 || (marker >= 0xD0 && marker <= 0xD7)) {
        continue;
      }
      if (i + 1 >= bytes.length) break;
      final len = (bytes[i] << 8) | bytes[i + 1];
      if (len < 2 || i + len > bytes.length) break;
      final isSof = (marker >= 0xC0 && marker <= 0xC3) ||
          (marker >= 0xC5 && marker <= 0xC7) ||
          (marker >= 0xC9 && marker <= 0xCB) ||
          (marker >= 0xCD && marker <= 0xCF);
      if (isSof && len >= 7) {
        final h = (bytes[i + 3] << 8) | bytes[i + 4];
        final w = (bytes[i + 5] << 8) | bytes[i + 6];
        if (w > 0 && h > 0) return (w, h);
      }
      i += len;
    }
  }
  // Fallback for other formats
  final im = await decodeImageFromList(bytes);
  final dims = (im.width, im.height);
  im.dispose();
  return dims;
}

const _ocrMaxWorkingSide = 2200;

/// Reads text from each page image on the device sequentially.
/// Uses lightweight header reads for dimensions and bounds ML Kit input size
/// while mapping coordinates back to the full rendered page dimensions.
Future<List<OcrPage>> recognizePages(
  List<Uint8List> pages,
  OcrScript script, {
  void Function(int current, int total)? onProgress,
  bool Function()? isCancelled,
  String caller = 'recognizePages',
}) async {
  return _withOcrLock<List<OcrPage>>(
    caller: caller,
    operation: 'recognizePages(${pages.length})',
    script: script,
    action: () async {
      final useAppleVision = Platform.isIOS && !isNativeOcrAvailable();
      final recognizer = useAppleVision ? null : TextRecognizer(script: script.mlkit);
      final tmp = await getTemporaryDirectory();
      final stamp = DateTime.now().microsecondsSinceEpoch;
      final out = <OcrPage>[];
      try {
        for (var i = 0; i < pages.length; i++) {
          if (isCancelled?.call() == true) throw StateError('Cancelled');
          onProgress?.call(i + 1, pages.length);

          final origBytes = pages[i];
          final (origW, origH) = await readImageDimensions(origBytes);
          final maxSide = origW > origH ? origW : origH;

          Uint8List workBytes = origBytes;
          var workW = origW;
          var workH = origH;
          if (maxSide > _ocrMaxWorkingSide) {
            workBytes = await makePreview(origBytes, _ocrMaxWorkingSide);
            (workW, workH) = await readImageDimensions(workBytes);
          }

          final scaleX = workW > 0 ? origW / workW : 1.0;
          final scaleY = workH > 0 ? origH / workH : 1.0;

          final file = File('${tmp.path}/ocr_${stamp}_$i.jpg');
          try {
            await file.writeAsBytes(workBytes, flush: true);
            if (useAppleVision) {
              final res = await _invokeAppleVision(file.path, script);
              final rawLines = (res['lines'] as List?) ?? const [];
              final lines = <(String, Rect)>[
                for (final item in rawLines)
                  if (item is Map)
                    (
                      (item['text'] ?? '').toString(),
                      Rect.fromLTRB(
                        ((item['left'] as num?)?.toDouble() ?? 0) * scaleX,
                        ((item['top'] as num?)?.toDouble() ?? 0) * scaleY,
                        ((item['right'] as num?)?.toDouble() ?? 0) * scaleX,
                        ((item['bottom'] as num?)?.toDouble() ?? 0) * scaleY,
                      ),
                    ),
              ];
              out.add(OcrPage(origW, origH, lines));
            } else {
              final result = await recognizer!.processImage(InputImage.fromFilePath(file.path));
              final lines = <(String, Rect)>[
                for (final b in result.blocks)
                  for (final l in b.lines)
                    (
                      l.text,
                      Rect.fromLTRB(
                        l.boundingBox.left * scaleX,
                        l.boundingBox.top * scaleY,
                        l.boundingBox.right * scaleX,
                        l.boundingBox.bottom * scaleY,
                      ),
                    ),
              ];
              out.add(OcrPage(origW, origH, lines));
            }
          } finally {
            if (file.existsSync()) {
              try {
                await file.delete();
              } catch (_) {}
            }
          }
        }
      } finally {
        await recognizer?.close();
      }
      return out;
    },
  );
}

/// Lines of words with their boxes in pixels, plus the image size. Used to find fields to mask.
Future<(int, int, List<TextLineOfWords>)> recognizeWordLines(
  Uint8List jpg,
  OcrScript script, {
  String caller = 'recognizeWordLines',
}) async {
  return _withOcrLock<(int, int, List<TextLineOfWords>)>(
    caller: caller,
    operation: 'recognizeWordLines',
    script: script,
    action: () async {
      final useAppleVision = Platform.isIOS && !isNativeOcrAvailable();
      final recognizer = useAppleVision ? null : TextRecognizer(script: script.mlkit);
      final tmp = await getTemporaryDirectory();
      final stamp = DateTime.now().microsecondsSinceEpoch;
      final file = File('${tmp.path}/words_$stamp.jpg');
      try {
        final (w, h) = await readImageDimensions(jpg);
        await file.writeAsBytes(jpg, flush: true);
        if (useAppleVision) {
          final res = await _invokeAppleVision(file.path, script);
          final rawLines = (res['lines'] as List?) ?? const [];
          final lines = <TextLineOfWords>[
            for (final item in rawLines)
              if (item is Map)
                TextLineOfWords([
                  for (final wm in ((item['words'] as List?) ?? const []))
                    if (wm is Map)
                      Word(
                        (wm['text'] ?? '').toString(),
                        Box(
                          (wm['left'] as num?)?.toDouble() ?? 0,
                          (wm['top'] as num?)?.toDouble() ?? 0,
                          (wm['right'] as num?)?.toDouble() ?? 0,
                          (wm['bottom'] as num?)?.toDouble() ?? 0,
                        ),
                      ),
                ]),
          ];
          return (w, h, lines);
        }
        final result = await recognizer!.processImage(InputImage.fromFilePath(file.path));
        final lines = <TextLineOfWords>[
          for (final b in result.blocks)
            for (final l in b.lines)
              TextLineOfWords([
                for (final e in l.elements)
                  Word(
                    e.text,
                    Box(
                      e.boundingBox.left,
                      e.boundingBox.top,
                      e.boundingBox.right,
                      e.boundingBox.bottom,
                    ),
                  )
              ])
        ];
        return (w, h, lines);
      } finally {
        await recognizer?.close();
        if (file.existsSync()) {
          try {
            await file.delete();
          } catch (_) {}
        }
      }
    },
  );
}
