import 'dart:math' as math;

import '../doc_detect.dart';
import 'vision_config.dart';

/// Confidence-scored document boundary estimate.
class SafeQuadDetection {
  const SafeQuadDetection({
    required this.quad,
    required this.confidence,
    required this.isSafe,
    this.reason = 'ok',
  });

  final Quad quad;
  final double confidence;
  final bool isSafe;
  final String reason;
}

double _polygonArea(List<math.Point<double>> pts) {
  var sum = 0.0;
  for (var i = 0; i < pts.length; i++) {
    final a = pts[i];
    final b = pts[(i + 1) % pts.length];
    sum += a.x * b.y - b.x * a.y;
  }
  return 0.5 * sum.abs();
}

bool _isConvex(List<math.Point<double>> pts) {
  double? sign;
  for (var i = 0; i < 4; i++) {
    final a = pts[i];
    final b = pts[(i + 1) % 4];
    final c = pts[(i + 2) % 4];
    final cross = (b.x - a.x) * (c.y - b.y) - (b.y - a.y) * (c.x - b.x);
    if (cross.abs() < 1e-6) return false;
    final s = cross > 0 ? 1.0 : -1.0;
    if (sign == null) {
      sign = s;
    } else if (sign != s) {
      return false;
    }
  }
  return true;
}

/// Validates a detected [quad] against Vision V5 safety criteria (convexity,
/// minimum area fraction, aspect ratio bounds). Rejects unsafe crops by
/// returning [Quad.full] with `isSafe: false`.
SafeQuadDetection validateDocumentQuad(
  Quad? candidate, {
  VisionConfig config = VisionConfig.defaults,
}) {
  if (candidate == null || candidate.isFull) {
    return const SafeQuadDetection(
      quad: Quad.full,
      confidence: 0.0,
      isSafe: false,
      reason: 'no_quad_detected',
    );
  }
  final pts = [
    math.Point<double>(candidate.tl.$1, candidate.tl.$2),
    math.Point<double>(candidate.tr.$1, candidate.tr.$2),
    math.Point<double>(candidate.br.$1, candidate.br.$2),
    math.Point<double>(candidate.bl.$1, candidate.bl.$2),
  ];
  if (!_isConvex(pts)) {
    return const SafeQuadDetection(
      quad: Quad.full,
      confidence: 0.0,
      isSafe: false,
      reason: 'non_convex',
    );
  }
  final area = _polygonArea(pts);
  if (area < config.minQuadAreaFraction || area > 0.995) {
    return SafeQuadDetection(
      quad: Quad.full,
      confidence: area.clamp(0.0, 1.0),
      isSafe: false,
      reason: area < config.minQuadAreaFraction ? 'area_too_small' : 'full_frame',
    );
  }
  final topW = math.sqrt(
    math.pow(candidate.tr.$1 - candidate.tl.$1, 2) +
        math.pow(candidate.tr.$2 - candidate.tl.$2, 2),
  );
  final botW = math.sqrt(
    math.pow(candidate.br.$1 - candidate.bl.$1, 2) +
        math.pow(candidate.br.$2 - candidate.bl.$2, 2),
  );
  final leftH = math.sqrt(
    math.pow(candidate.bl.$1 - candidate.tl.$1, 2) +
        math.pow(candidate.bl.$2 - candidate.tl.$2, 2),
  );
  final rightH = math.sqrt(
    math.pow(candidate.br.$1 - candidate.tr.$1, 2) +
        math.pow(candidate.br.$2 - candidate.tr.$2, 2),
  );
  final avgW = 0.5 * (topW + botW);
  final avgH = 0.5 * (leftH + rightH);
  if (avgH < 1e-4) {
    return const SafeQuadDetection(
      quad: Quad.full,
      confidence: 0.0,
      isSafe: false,
      reason: 'degenerate_height',
    );
  }
  final ar = avgW / avgH;
  if (ar < config.minAspectRatio || ar > config.maxAspectRatio) {
    return SafeQuadDetection(
      quad: Quad.full,
      confidence: 0.35,
      isSafe: false,
      reason: 'aspect_out_of_range',
    );
  }
  // Confidence rewards clean rectangularity and strong coverage.
  final widthRatio = math.min(topW, botW) / math.max(topW, botW);
  final heightRatio = math.min(leftH, rightH) / math.max(leftH, rightH);
  final rectScore = 0.5 * (widthRatio + heightRatio);
  final conf = (0.55 * rectScore + 0.45 * math.min(1.0, area / 0.65))
      .clamp(0.0, 1.0);
  if (conf < config.minQuadConfidence) {
    return SafeQuadDetection(
      quad: Quad.full,
      confidence: conf,
      isSafe: false,
      reason: 'low_confidence',
    );
  }
  return SafeQuadDetection(
    quad: candidate,
    confidence: conf,
    isSafe: true,
    reason: 'accepted',
  );
}
