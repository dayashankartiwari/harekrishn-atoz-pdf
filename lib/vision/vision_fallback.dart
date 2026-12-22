/// Structured result wrapper allowing Vision V5 stages to report fallback
/// decisions cleanly without ever throwing into the UI layer.
class VisionResult<T> {
  const VisionResult({
    required this.value,
    required this.usedV5,
    this.fallbackReason,
    this.elapsedMs = 0,
  });

  final T value;
  final bool usedV5;
  final String? fallbackReason;
  final int elapsedMs;
}

/// Runs [v5Action] safely, falling back to [legacyAction] on any exception.
VisionResult<T> runWithVisionFallback<T>({
  required bool enabled,
  required T Function() v5Action,
  required T Function() legacyAction,
}) {
  final sw = Stopwatch()..start();
  if (!enabled) {
    final v = legacyAction();
    sw.stop();
    return VisionResult(
      value: v,
      usedV5: false,
      fallbackReason: 'disabled',
      elapsedMs: sw.elapsedMilliseconds,
    );
  }
  try {
    final v = v5Action();
    sw.stop();
    return VisionResult(
      value: v,
      usedV5: true,
      elapsedMs: sw.elapsedMilliseconds,
    );
  } catch (e) {
    final v = legacyAction();
    sw.stop();
    return VisionResult(
      value: v,
      usedV5: false,
      fallbackReason: e.toString(),
      elapsedMs: sw.elapsedMilliseconds,
    );
  }
}
