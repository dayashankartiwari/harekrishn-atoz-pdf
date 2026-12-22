import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'vision_config.dart';

/// Result of Vision V5 content-safe spiral binding trim evaluation.
class BindingTrimDecision {
  const BindingTrimDecision({
    required this.acceptedTrimPx,
    required this.proposedTrimPx,
    required this.protectedHitsAtProposed,
    required this.rejected,
    required this.reason,
  });

  final int acceptedTrimPx;
  final int proposedTrimPx;
  final int protectedHitsAtProposed;
  final bool rejected;
  final String reason;
}

/// Evaluates whether removing [proposedTrimPx] from the `left` or `right` edge
/// would intersect any protected foreground content (text, handwriting, logos,
/// coloured illustrations, shapes) within a resolution-relative safety margin.
///
/// Mirrors `v5/src/binding_safe.py`: content preservation ALWAYS takes priority
/// over background/spiral-binding removal.
BindingTrimDecision evaluateContentSafeBindingTrim(
  img.Image im, {
  required String side,
  required int proposedTrimPx,
  VisionConfig config = VisionConfig.defaults,
}) {
  final w = im.width;
  final h = im.height;
  if (proposedTrimPx <= 0 || (side != 'left' && side != 'right')) {
    return const BindingTrimDecision(
      acceptedTrimPx: 0,
      proposedTrimPx: 0,
      protectedHitsAtProposed: 0,
      rejected: false,
      reason: 'no_trim_proposed',
    );
  }
  final maxTrim = (w * config.bindingMaxTrimWidthFrac).round();
  final clampedProp = proposedTrimPx.clamp(0, maxTrim);
  final marginPx = math.max(
    config.bindingSafetyMarginMinPx,
    (math.min(w, h) * config.bindingSafetyMarginRatio).round(),
  );
  final xStart = side == 'left' ? 0 : math.max(0, w - clampedProp - marginPx);
  final xEnd = side == 'left' ? math.min(w, clampedProp + marginPx) : w;

  final px = im.getBytes(order: img.ChannelOrder.rgb);
  // Estimate median paper luma inside central region.
  var sumL = 0.0;
  var cntL = 0;
  final stepY = math.max(1, h ~/ 64);
  final stepX = math.max(1, w ~/ 64);
  for (var y = h ~/ 6; y < (h * 5) ~/ 6; y += stepY) {
    for (var x = w ~/ 6; x < (w * 5) ~/ 6; x += stepX) {
      final i = (y * w + x) * 3;
      final r = px[i].toDouble();
      final g = px[i + 1].toDouble();
      final b = px[i + 2].toDouble();
      final l = 0.299 * r + 0.587 * g + 0.114 * b;
      final maxC = math.max(r, math.max(g, b));
      final minC = math.min(r, math.min(g, b));
      if (maxC - minC < 22 && l > 120) {
        sumL += l;
        cntL++;
      }
    }
  }
  final paperL = cntL > 10 ? sumL / cntL : 225.0;

  var protectedHits = 0;
  for (var y = 0; y < h; y++) {
    for (var x = xStart; x < xEnd; x++) {
      final i = (y * w + x) * 3;
      final r = px[i].toDouble();
      final g = px[i + 1].toDouble();
      final b = px[i + 2].toDouble();
      final l = 0.299 * r + 0.587 * g + 0.114 * b;
      final maxC = math.max(r, math.max(g, b));
      final minC = math.min(r, math.min(g, b));
      final chroma = maxC - minC;
      // Coloured illustration / logo / blue-green ink (high chroma)
      final isColored = chroma > 26.0;
      // Dark/faint ink stroke clearly below local paper background
      final relDrop = (paperL - l) / math.max(paperL, 30.0);
      final isInk = relDrop > 0.16 && l < 208.0;
      if (isColored || isInk) {
        protectedHits++;
      }
    }
  }

  // Strict zero-loss threshold (allow tiny sensor noise <= 0.15% of strip area).
  final stripArea = math.max(1, (xEnd - xStart) * h);
  final noiseAllowance = math.max(12, (stripArea * 0.0015).round());
  if (protectedHits > noiseAllowance) {
    return BindingTrimDecision(
      acceptedTrimPx: 0,
      proposedTrimPx: clampedProp,
      protectedHitsAtProposed: protectedHits,
      rejected: true,
      reason: 'rejected_protected_content_collision',
    );
  }
  return BindingTrimDecision(
    acceptedTrimPx: clampedProp,
    proposedTrimPx: clampedProp,
    protectedHitsAtProposed: protectedHits,
    rejected: false,
    reason: 'accepted_clear_margin',
  );
}

/// Conservative deskew angle guard addressing V5 report defect #2 (preventing
/// over-rotation on clipped/uncertain pages when no outer quad is confident).
double guardDeskewAngle(
  double candidateDeg, {
  required bool hasConfidentQuad,
  VisionConfig config = VisionConfig.defaults,
}) {
  if (candidateDeg.abs() < config.deskewMinAngleDeg) return 0.0;
  if (candidateDeg.abs() > config.deskewMaxAngleDeg) return 0.0;
  // On clipped/uncertain pages, refuse aggressive rotations > 4.5°.
  if (!hasConfidentQuad && candidateDeg.abs() > 4.5) return 0.0;
  return candidateDeg;
}

/// Crops [im] by safe trim pixels on [side], returning the original image
/// unchanged if [decision.acceptedTrimPx] is 0.
img.Image applySafeBindingTrim(img.Image im, String side, BindingTrimDecision decision) {
  final px = decision.acceptedTrimPx;
  if (px <= 0 || px >= im.width ~/ 3) return im;
  if (side == 'left') {
    return img.copyCrop(im, x: px, y: 0, width: im.width - px, height: im.height);
  }
  if (side == 'right') {
    return img.copyCrop(im, x: 0, y: 0, width: im.width - px, height: im.height);
  }
  return im;
}

/// Utility helper to avoid unused import warning on `Uint8List`.
Uint8List cloneRgbBytes(img.Image im) => Uint8List.fromList(im.getBytes(order: img.ChannelOrder.rgb));
