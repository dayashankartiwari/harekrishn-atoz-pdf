# Vision V5 Mobile Integration Report

## Design & Scope Decisions
- **Zero new native dependencies / ~0 MB APK bloat:** Per Vision Lab V5 findings (`V5-Model-and-Quality-Report.md`), `DocRes` (183 MB), `ShadowFormer` (natural-scene weights), and `BEDSR-Net` (unresolved rights) were **not** bundled. No Python/PyTorch runtime was added.
- **Zero UI changes:** No new buttons, filter names, settings, screens, or onboarding were introduced. `PageFilter.original` remains untouched and returns exact source bytes.
- **Pure-Dart isolated module (`lib/vision/`):**
  - `vision_config.dart` — Tuned V5 thresholds + internal rollback flag `VisionConfig.globalEnableV5` (default `true`).
  - `vision_fallback.dart` — `VisionResult<T>` & `runWithVisionFallback` wrapping V5 with automatic fallback to legacy `autoEnhance`.
  - `document_detector.dart` — `validateDocumentQuad` checking convexity, area fraction, aspect ratio, and confidence.
  - `geometry_processor.dart` — Content-safe spiral binding trim (`evaluateContentSafeBindingTrim`, `applySafeBindingTrim`) + conservative `guardDeskewAngle` (refusing >4.5° rotation on uncertain/clipped pages).
  - `illumination_processor.dart` — O(N) integral-image box blur + smooth multi-scale paper envelope illumination correction + conditional white balance anchored on neutral paper.
  - `ink_preservation.dart` — V5 P0 stroke-safe faint blue/black text restoration: dual luma+chroma foreground detection, 1-px morphological dilation protecting anti-aliased edges, whitening strictly restricted to `L > 0.84` outside `fgProtect`, smooth proportional darkening (zero thresholding), dark-ink gamma preserving solid colour fills, and conservative thresholded luminance sharpening.
  - `vision_engine.dart` — Unified facade wired into `PageFilter.smart` (`lib/imaging.dart`) and `smartPrepare` deskew guard (`lib/smart_prepare.dart`).

## Intentionally Retained from Existing ScanFam Engine
- `PageFilter.original`, `magic`, `grayscale`, `blackWhite`, and `clean` (including the brother branch's pale-text improvements).
- Legacy `autoEnhance` kept as automatic internal fallback when `VisionConfig.globalEnableV5 == false` or on processing failure.
- Existing `detectDocument`, `cropToQuad`, camera, crop UI, review, editor, and save workflows.
