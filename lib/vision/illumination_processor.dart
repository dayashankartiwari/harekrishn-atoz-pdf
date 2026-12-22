import 'dart:math' as math;
import 'dart:typed_data';

import 'vision_config.dart';

/// Fast integral-image box blur on a normalized [Float32List] buffer.
Float32List boxBlurFloat(Float32List src, int w, int h, int radius) {
  final int r = radius.clamp(1, math.max(1, math.min(w, h) ~/ 2)).toInt();
  final stride = w + 1;
  final integral = Float64List((w + 1) * (h + 1));
  for (var y = 0; y < h; y++) {
    var rowSum = 0.0;
    final rowIn = y * w;
    final rowOut = (y + 1) * stride;
    final prevOut = y * stride;
    for (var x = 0; x < w; x++) {
      rowSum += src[rowIn + x];
      integral[rowOut + x + 1] = integral[prevOut + x + 1] + rowSum;
    }
  }
  final dst = Float32List(w * h);
  for (var y = 0; y < h; y++) {
    final int y0 = y - r < 0 ? 0 : y - r;
    final int y1 = y + r >= h ? h - 1 : y + r;
    for (var x = 0; x < w; x++) {
      final int x0 = x - r < 0 ? 0 : x - r;
      final int x1 = x + r >= w ? w - 1 : x + r;
      final area = (x1 - x0 + 1) * (y1 - y0 + 1);
      final sum = integral[(y1 + 1) * stride + (x1 + 1)] -
          integral[y0 * stride + (x1 + 1)] -
          integral[(y1 + 1) * stride + x0] +
          integral[y0 * stride + x0];
      dst[y * w + x] = (sum / area).toDouble();
    }
  }
  return dst;
}

/// Computes a smooth low-frequency illumination envelope per colour channel
/// from a downsampled 92nd-percentile paper estimate, reducing uneven shadows
/// while preserving colour fidelity and faint printed text.
void correctIlluminationAndWhiteBalance(
  Uint8List px,
  int w,
  int h, {
  VisionConfig config = VisionConfig.defaults,
}) {
  const block = 12;
  final sw = (w + block - 1) ~/ block;
  final sh = (h + block - 1) ~/ block;
  final bgR = Float32List(sw * sh);
  final bgG = Float32List(sw * sh);
  final bgB = Float32List(sw * sh);

  for (var by = 0; by < sh; by++) {
    final y0 = by * block;
    final y1 = math.min(h, y0 + block);
    for (var bx = 0; bx < sw; bx++) {
      final x0 = bx * block;
      final x1 = math.min(w, x0 + block);
      // Use max-luma neutral pixel inside block as local paper estimate.
      var bestL = -1.0;
      var bestR = 235.0;
      var bestG = 235.0;
      var bestB = 235.0;
      for (var y = y0; y < y1; y += 2) {
        for (var x = x0; x < x1; x += 2) {
          final i = (y * w + x) * 3;
          final r = px[i].toDouble();
          final g = px[i + 1].toDouble();
          final b = px[i + 2].toDouble();
          final l = 0.299 * r + 0.587 * g + 0.114 * b;
          if (l > bestL) {
            bestL = l;
            bestR = r;
            bestG = g;
            bestB = b;
          }
        }
      }
      final idx = by * sw + bx;
      bgR[idx] = math.max(bestR, 42.0);
      bgG[idx] = math.max(bestG, 42.0);
      bgB[idx] = math.max(bestB, 42.0);
    }
  }

  // Two-pass smooth envelope on the coarse grid (zero block edges, O(N) fast).
  final smoothR = boxBlurFloat(boxBlurFloat(bgR, sw, sh, 2), sw, sh, 2);
  final smoothG = boxBlurFloat(boxBlurFloat(bgG, sw, sh, 2), sw, sh, 2);
  final smoothB = boxBlurFloat(boxBlurFloat(bgB, sw, sh, 2), sw, sh, 2);

  // Conditional white balance anchored strictly on bright neutral paper blocks.
  var wbSumR = 0.0;
  var wbSumG = 0.0;
  var wbSumB = 0.0;
  var wbCnt = 0;
  for (var i = 0; i < smoothR.length; i++) {
    final r = smoothR[i];
    final g = smoothG[i];
    final b = smoothB[i];
    final l = 0.299 * r + 0.587 * g + 0.114 * b;
    final maxC = math.max(r, math.max(g, b));
    final minC = math.min(r, math.min(g, b));
    if (l > 135 && (maxC - minC) < 28) {
      wbSumR += r;
      wbSumG += g;
      wbSumB += b;
      wbCnt++;
    }
  }
  var scaleR = 1.0;
  var scaleG = 1.0;
  var scaleB = 1.0;
  if (wbCnt >= math.max(4, smoothR.length ~/ 12)) {
    final mr = wbSumR / wbCnt;
    final mg = wbSumG / wbCnt;
    final mb = wbSumB / wbCnt;
    final avg = (mr + mg + mb) / 3.0;
    scaleR = 1.0 +
        config.wbStrength *
            ((avg / math.max(mr, 1.0)).clamp(1.0 - config.wbMaxDelta, 1.0 + config.wbMaxDelta) - 1.0);
    scaleG = 1.0 +
        config.wbStrength *
            ((avg / math.max(mg, 1.0)).clamp(1.0 - config.wbMaxDelta, 1.0 + config.wbMaxDelta) - 1.0);
    scaleB = 1.0 +
        config.wbStrength *
            ((avg / math.max(mb, 1.0)).clamp(1.0 - config.wbMaxDelta, 1.0 + config.wbMaxDelta) - 1.0);
  }

  final target = config.targetPaperLuma * 255.0;
  for (var y = 0; y < h; y++) {
    final fy = (y + 0.5) / block - 0.5;
    final y0 = fy.floor().clamp(0, sh - 1);
    final y1 = (y0 + 1).clamp(0, sh - 1);
    final ty = (fy - y0).clamp(0.0, 1.0);
    for (var x = 0; x < w; x++) {
      final fx = (x + 0.5) / block - 0.5;
      final x0 = fx.floor().clamp(0, sw - 1);
      final x1 = (x0 + 1).clamp(0, sw - 1);
      final tx = (fx - x0).clamp(0.0, 1.0);
      final i00 = y0 * sw + x0;
      final i10 = y0 * sw + x1;
      final i01 = y1 * sw + x0;
      final i11 = y1 * sw + x1;

      final pr = (smoothR[i00] * (1 - tx) + smoothR[i10] * tx) * (1 - ty) +
          (smoothR[i01] * (1 - tx) + smoothR[i11] * tx) * ty;
      final pg = (smoothG[i00] * (1 - tx) + smoothG[i10] * tx) * (1 - ty) +
          (smoothG[i01] * (1 - tx) + smoothG[i11] * tx) * ty;
      final pb = (smoothB[i00] * (1 - tx) + smoothB[i10] * tx) * (1 - ty) +
          (smoothB[i01] * (1 - tx) + smoothB[i11] * tx) * ty;

      // Conservative per-channel shadow lift (clamped to prevent over-amplifying noise).
      final paperL = math.max(0.299 * pr + 0.587 * pg + 0.114 * pb, 48.0);
      final gain = (target / paperL).clamp(config.gainMin, config.gainMax);

      final i = (y * w + x) * 3;
      px[i] = (px[i] * gain * scaleR).round().clamp(0, 255);
      px[i + 1] = (px[i + 1] * gain * scaleG).round().clamp(0, 255);
      px[i + 2] = (px[i + 2] * gain * scaleB).round().clamp(0, 255);
    }
  }
}
