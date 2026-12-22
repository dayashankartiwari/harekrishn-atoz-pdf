import 'dart:math' as math;
import 'dart:typed_data';

import 'illumination_processor.dart';
import 'vision_config.dart';

/// Vision V5 P0 stroke-safe faint blue/black text restoration and conservative
/// edge-aware sharpening.
///
/// Directly prevents moth-eaten breaks on faint printed text:
/// 1. Detects foreground via BOTH luminance drop and colour chroma elevation.
/// 2. Expands protection by 1 px so anti-aliased stroke edges are never erased.
/// 3. Restricts paper whitening strictly to `L > paperWhitenStart` AND outside
///    the protected foreground mask.
/// 4. Applies smooth proportional darkening (zero binary thresholding) and
///    gentle dark-ink gamma while preserving solid coloured fills & graphics.
void restoreInkAndPaperV5(
  Uint8List px,
  int w,
  int h, {
  VisionConfig config = VisionConfig.defaults,
}) {
  final n = w * h;
  final luma = Float32List(n);
  final chroma = Float32List(n);
  for (var i = 0, p = 0; i < n; i++, p += 3) {
    final r = px[p].toDouble();
    final g = px[p + 1].toDouble();
    final b = px[p + 2].toDouble();
    luma[i] = (0.299 * r + 0.587 * g + 0.114 * b) / 255.0;
    final maxC = math.max(r, math.max(g, b));
    final minC = math.min(r, math.min(g, b));
    chroma[i] = (maxC - minC) * 0.45; // scaled roughly to Lab chroma magnitude
  }

  final envRadius = math.max(8, math.min(w, h) ~/ 36);
  final bgL = boxBlurFloat(luma, w, h, envRadius);
  final bgC = boxBlurFloat(chroma, w, h, envRadius);

  final fgRaw = Float32List(n);
  final solidColor = Float32List(n);
  final lumaDropArr = Float32List(n);
  final lumaSpan = math.max(1e-3, config.fgLumaDropFull - config.fgLumaDropStart);
  final chromaSpan = math.max(1e-3, config.fgChromaElevFull - config.fgChromaElevStart);

  for (var i = 0; i < n; i++) {
    final l = luma[i];
    final c = chroma[i];
    final lDrop = ((bgL[i] - l) / math.max(bgL[i], 0.14)).clamp(0.0, 1.0);
    final cElev = (c - bgC[i] * 0.45).clamp(0.0, 80.0);
    lumaDropArr[i] = lDrop;

    final lFg = ((lDrop - config.fgLumaDropStart) / lumaSpan).clamp(0.0, 1.0);
    final cFg = ((cElev - config.fgChromaElevStart) / chromaSpan).clamp(0.0, 1.0);
    final sc = ((c - 9.0) / 14.0).clamp(0.0, 1.0);
    solidColor[i] = sc;
    fgRaw[i] = math.max(math.max(lFg, cFg), sc);
  }

  // 1-px morphological dilation (3x3 max) so anti-aliased stroke edges are fully protected.
  final fgProt = Float32List(n);
  for (var y = 0; y < h; y++) {
    final y0 = math.max(0, y - 1);
    final y1 = math.min(h - 1, y + 1);
    for (var x = 0; x < w; x++) {
      final x0 = math.max(0, x - 1);
      final x1 = math.min(w - 1, x + 1);
      var m = 0.0;
      for (var yy = y0; yy <= y1; yy++) {
        final row = yy * w;
        for (var xx = x0; xx <= x1; xx++) {
          final v = fgRaw[row + xx];
          if (v > m) m = v;
        }
      }
      fgProt[y * w + x] = m;
    }
  }

  final whiteSpan = math.max(0.01, config.paperWhitenEnd - config.paperWhitenStart);
  final outLuma = Float32List(n);
  for (var i = 0, p = 0; i < n; i++, p += 3) {
    final l = luma[i];
    final sc = solidColor[i];
    final fp = fgProt[i];
    final tW = ((l - config.paperWhitenStart) / whiteSpan).clamp(0.0, 1.0);
    final smoothW = tW * tW * (3.0 - 2.0 * tW);
    final whitenW = smoothW * (1.0 - fp) * config.paperWhitenStrength;

    // 1. Whiten high-confidence neutral paper only (strictly outside protected foreground).
    var lOut = l * (1.0 - whitenW) + 0.996 * whitenW;

    // 2. Smooth proportional darkening of faint blue/black strokes (no thresholding!).
    final neutralStroke = 1.0 - sc * 0.65;
    lOut = (lOut - config.faintStrokeBoost * lumaDropArr[i] * fp * neutralStroke)
        .clamp(0.0, 1.0);

    // 3. Gentle gamma exclusively on genuinely dark ink.
    final darkW = (1.0 - (l - 0.12) / 0.56).clamp(0.0, 1.0) * (1.0 - sc * 0.70);
    final lDark = math.pow(lOut, config.darkStrokeGamma).toDouble();
    lOut = lOut * (1.0 - darkW * config.darkStrokeBlend) +
        lDark * (darkW * config.darkStrokeBlend);
    outLuma[i] = lOut;

    // 4. Neutralise tint only on whitened paper; faithfully preserve/boost coloured ink.
    final chromaKeep = 1.0 - 0.90 * whitenW;
    final satBoost = 1.0 + (config.colorSatBoost - 1.0) * math.max(sc, fp * 0.55);
    final satFactor = chromaKeep * satBoost;

    final r = px[p].toDouble();
    final g = px[p + 1].toDouble();
    final b = px[p + 2].toDouble();
    final l255 = math.max(l * 255.0, 1.0);
    final targetL255 = lOut * 255.0;

    final nr = targetL255 + (r - l255) * satFactor;
    final ng = targetL255 + (g - l255) * satFactor;
    final nb = targetL255 + (b - l255) * satFactor;
    px[p] = nr.round().clamp(0, 255);
    px[p + 1] = ng.round().clamp(0, 255);
    px[p + 2] = nb.round().clamp(0, 255);
  }

  // 5. Conservative thresholded luminance sharpening (halo-free crisp small print).
  if (config.sharpenAmount > 0.0) {
    final blur = boxBlurFloat(outLuma, w, h, 1);
    final thresh = config.sharpenThreshold / 255.0;
    for (var i = 0, p = 0; i < n; i++, p += 3) {
      final diff = outLuma[i] - blur[i];
      if (diff.abs() >= thresh) {
        final delta = (config.sharpenAmount * diff * fgProt[i] * 255.0).round();
        px[p] = (px[p] + delta).clamp(0, 255);
        px[p + 1] = (px[p + 1] + delta).clamp(0, 255);
        px[p + 2] = (px[p + 2] + delta).clamp(0, 255);
      }
    }
  }
}
