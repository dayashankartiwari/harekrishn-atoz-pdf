import 'dart:typed_data';

import 'package:image/image.dart' as img;

import '../doc_detect.dart';
import '../smart_scan.dart' show autoEnhance;
import 'document_detector.dart';
import 'geometry_processor.dart';
import 'illumination_processor.dart';
import 'ink_preservation.dart';
import 'vision_config.dart';
import 'vision_fallback.dart';

/// Unified internal entry point for ScanFam's Vision V5 restoration engine.
///
/// Pure Dart, fully offline, zero Python/network/paid API dependency, with
/// automatic fallback to the existing ScanFam engine on any failure or when
/// [VisionConfig.globalEnableV5] is disabled.
class VisionEngine {
  VisionEngine._();

  /// Enhances [im] using V5 illumination correction, conditional white balance,
  /// stroke-safe faint blue/black ink preservation, and halo-free sharpening.
  static VisionResult<img.Image> enhanceSmart(
    img.Image im, {
    VisionConfig config = VisionConfig.defaults,
  }) {
    final enabled = config.enableV5Engine && VisionConfig.globalEnableV5;
    return runWithVisionFallback<img.Image>(
      enabled: enabled,
      v5Action: () {
        if (im.width < 16 || im.height < 16) {
          throw StateError('image_too_small');
        }
        final px = Uint8List.fromList(im.getBytes(order: img.ChannelOrder.rgb));
        correctIlluminationAndWhiteBalance(px, im.width, im.height, config: config);
        restoreInkAndPaperV5(px, im.width, im.height, config: config);
        return img.Image.fromBytes(
          width: im.width,
          height: im.height,
          bytes: px.buffer,
          numChannels: 3,
        );
      },
      legacyAction: () => autoEnhance(im),
    );
  }

  /// Validates a detected boundary quad using V5 geometry safety rules.
  static SafeQuadDetection validateQuad(
    Quad? candidate, {
    VisionConfig config = VisionConfig.defaults,
  }) {
    if (!(config.enableV5Engine && VisionConfig.globalEnableV5)) {
      if (candidate == null || candidate.isFull) {
        return const SafeQuadDetection(
          quad: Quad.full,
          confidence: 0.0,
          isSafe: false,
          reason: 'legacy_no_quad',
        );
      }
      return SafeQuadDetection(
        quad: candidate,
        confidence: 1.0,
        isSafe: true,
        reason: 'legacy_passthrough',
      );
    }
    return validateDocumentQuad(candidate, config: config);
  }

  /// Applies a content-safe spiral-binding trim check before removing edge pixels.
  static BindingTrimDecision checkBindingSafety(
    img.Image im, {
    required String side,
    required int proposedTrimPx,
    VisionConfig config = VisionConfig.defaults,
  }) {
    return evaluateContentSafeBindingTrim(
      im,
      side: side,
      proposedTrimPx: proposedTrimPx,
      config: config,
    );
  }

  /// Guards deskew rotation angle against over-rotation on uncertain pages.
  static double safeDeskewAngle(
    double candidateDeg, {
    required bool hasConfidentQuad,
    VisionConfig config = VisionConfig.defaults,
  }) {
    return guardDeskewAngle(
      candidateDeg,
      hasConfidentQuad: hasConfidentQuad,
      config: config,
    );
  }
}
