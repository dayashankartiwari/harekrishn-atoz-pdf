/// Configuration for ScanFam's internal Vision V5 processing engine.
///
/// Mirrors the tuned, content-safe thresholds from Vision Lab V5 with zero
/// filename-specific rules and zero public UI exposure.
class VisionConfig {
  const VisionConfig({
    this.enableV5Engine = true,
    this.minQuadConfidence = 0.55,
    this.minQuadAreaFraction = 0.22,
    this.minAspectRatio = 0.42,
    this.maxAspectRatio = 2.35,
    this.deskewMinAngleDeg = 0.25,
    this.deskewMaxAngleDeg = 10.0,
    this.paperChromaThreshold = 15.0,
    this.targetPaperLuma = 0.965,
    this.gainMin = 0.72,
    this.gainMax = 4.2,
    this.wbStrength = 0.80,
    this.wbMaxDelta = 0.18,
    this.fgLumaDropStart = 0.032,
    this.fgLumaDropFull = 0.115,
    this.fgChromaElevStart = 3.5,
    this.fgChromaElevFull = 12.0,
    this.paperWhitenStart = 0.84,
    this.paperWhitenEnd = 0.945,
    this.paperWhitenStrength = 0.88,
    this.faintStrokeBoost = 0.52,
    this.darkStrokeGamma = 1.16,
    this.darkStrokeBlend = 0.55,
    this.colorSatBoost = 1.20,
    this.sharpenAmount = 0.28,
    this.sharpenThreshold = 2.5,
    this.bindingSafetyMarginRatio = 0.012,
    this.bindingSafetyMarginMinPx = 6,
    this.bindingMaxTrimWidthFrac = 0.16,
  });

  /// Internal rollback switch. When false, the engine falls back immediately
  /// to the pre-V5 ScanFam implementation with zero UI changes.
  static bool globalEnableV5 = true;

  static const VisionConfig defaults = VisionConfig();

  final bool enableV5Engine;
  final double minQuadConfidence;
  final double minQuadAreaFraction;
  final double minAspectRatio;
  final double maxAspectRatio;
  final double deskewMinAngleDeg;
  final double deskewMaxAngleDeg;

  final double paperChromaThreshold;
  final double targetPaperLuma;
  final double gainMin;
  final double gainMax;
  final double wbStrength;
  final double wbMaxDelta;

  final double fgLumaDropStart;
  final double fgLumaDropFull;
  final double fgChromaElevStart;
  final double fgChromaElevFull;
  final double paperWhitenStart;
  final double paperWhitenEnd;
  final double paperWhitenStrength;
  final double faintStrokeBoost;
  final double darkStrokeGamma;
  final double darkStrokeBlend;
  final double colorSatBoost;
  final double sharpenAmount;
  final double sharpenThreshold;

  final double bindingSafetyMarginRatio;
  final int bindingSafetyMarginMinPx;
  final double bindingMaxTrimWidthFrac;
}
