import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import 'design/empty_state.dart';
import 'design/tokens.dart';
import 'doc_detect.dart';
import 'l10n.dart';
import 'design/platform_icons.dart';

/// Camera that keeps taking photos until Done (or [maxShots] reached).
/// Full quality, nothing is resized. Returns the file paths of the photos taken.
class CameraPage extends StatefulWidget {
  const CameraPage({super.key, this.maxShots});

  final int? maxShots;

  @override
  State<CameraPage> createState() => _CameraPageState();
}

class _CameraPageState extends State<CameraPage> with WidgetsBindingObserver {
  CameraController? _c;
  final List<String> _shots = [];
  String? _error;
  bool _busy = false;
  FlashMode _flash = FlashMode.off;
  bool _autoCapture = false;
  bool _streamBusy = false;
  DateTime _lastDetectAt = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastCaptureAt = DateTime.fromMillisecondsSinceEpoch(0);
  Quad? _liveQuad;
  Quad? _prevQuad;
  int _stableFrames = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  Future<void> _start() async {
    try {
      final cams = await availableCameras();
      if (cams.isEmpty) throw StateError('No camera found on this phone');
      final back = cams.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cams.first,
      );
      final c = CameraController(
        back,
        ResolutionPreset.max,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );
      await c.initialize();
      await c.setFlashMode(_flash);
      if (!mounted) {
        await c.dispose();
        return;
      }
      setState(() => _c = c);
      if (_autoCapture) _startStreamIfSupported(c);
    } on CameraException catch (e) {
      setState(
        () => _error = e.code == 'CameraAccessDenied'
            ? 'Camera permission is off. Allow it in Settings, or choose Import below.'
            : 'Camera unavailable (${e.code}). Choose Import below.',
      );
    } catch (e) {
      setState(() => _error = '$e');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    final c = _c;
    if (c == null || !c.value.isInitialized) return;
    if (s == AppLifecycleState.inactive) {
      c.dispose();
      setState(() => _c = null);
    } else if (s == AppLifecycleState.resumed) {
      _start();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _c?.dispose();
    super.dispose();
  }

  Future<void> _shoot() async {
    final c = _c;
    if (c == null || _busy) return;
    if (DateTime.now().difference(_lastCaptureAt).inMilliseconds < 600) return;
    setState(() => _busy = true);
    try {
      await _stopStreamIfSupported(c);
      final f = await c.takePicture();
      _lastCaptureAt = DateTime.now();
      _stableFrames = 0;
      _prevQuad = null;
      HapticFeedback.lightImpact();
      _shots.add(f.path);
      if (widget.maxShots != null && _shots.length >= widget.maxShots!) {
        if (mounted) Navigator.pop(context, _shots);
        return;
      }
      if (mounted) setState(() {});
      if (_autoCapture && mounted) _startStreamIfSupported(c);
    } on CameraException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not take the photo: ${e.code}')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _startStreamIfSupported(CameraController c) async {
    if (!c.value.isInitialized || c.value.isStreamingImages) return;
    try {
      await c.startImageStream(_onCameraFrame);
    } catch (_) {}
  }

  Future<void> _stopStreamIfSupported(CameraController c) async {
    if (!c.value.isInitialized || !c.value.isStreamingImages) return;
    try {
      await c.stopImageStream();
    } catch (_) {}
  }

  void _onCameraFrame(CameraImage frame) {
    if (!_autoCapture || _busy || _streamBusy) return;
    final now = DateTime.now();
    if (now.difference(_lastDetectAt).inMilliseconds < 350) return;
    if (frame.planes.isEmpty) return;
    _lastDetectAt = now;
    _streamBusy = true;
    try {
      final plane = frame.planes.first;
      final step = math.max(1, math.max(frame.width, frame.height) ~/ 160);
      final dw = math.max(16, frame.width ~/ step);
      final dh = math.max(16, frame.height ~/ step);
      final gray = img.Image(width: dw, height: dh);
      final bytes = plane.bytes;
      final stride = plane.bytesPerRow;
      for (var y = 0; y < dh; y++) {
        final rowOff = (y * step) * stride;
        for (var x = 0; x < dw; x++) {
          final idx = rowOff + (x * step);
          final luma = idx < bytes.length ? bytes[idx] : 128;
          gray.setPixelRgb(x, y, luma, luma, luma);
        }
      }
      final q = detectDocument(gray);
      if (!mounted) return;
      if (q != null && _prevQuad != null && _quadClose(q, _prevQuad!)) {
        _stableFrames++;
      } else {
        _stableFrames = q != null ? 1 : 0;
      }
      _prevQuad = q;
      setState(() => _liveQuad = q);
      if (_stableFrames >= 2 &&
          DateTime.now().difference(_lastCaptureAt).inMilliseconds >= 1800) {
        _shoot();
      }
    } catch (_) {
    } finally {
      _streamBusy = false;
    }
  }

  static bool _quadClose(Quad a, Quad b) {
    final pa = a.points;
    final pb = b.points;
    for (var i = 0; i < 4; i++) {
      final dx = pa[i].$1 - pb[i].$1;
      final dy = pa[i].$2 - pb[i].$2;
      if (dx * dx + dy * dy > 0.035 * 0.035) return false;
    }
    return true;
  }

  Future<void> _toggleAutoCapture() async {
    final next = !_autoCapture;
    setState(() {
      _autoCapture = next;
      _liveQuad = null;
      _stableFrames = 0;
    });
    final c = _c;
    if (c == null) return;
    if (next) {
      await _startStreamIfSupported(c);
    } else {
      await _stopStreamIfSupported(c);
    }
  }

  Future<void> _focusAt(TapUpDetails details, BoxConstraints box) async {
    final c = _c;
    if (c == null || !c.value.isInitialized) return;
    final nx = (details.localPosition.dx / box.maxWidth).clamp(0.0, 1.0);
    final ny = (details.localPosition.dy / box.maxHeight).clamp(0.0, 1.0);
    try {
      await c.setFocusPoint(Offset(nx, ny));
      await c.setExposurePoint(Offset(nx, ny));
    } catch (_) {}
  }

  Future<void> _toggleFlash() async {
    final next = _flash == FlashMode.off
        ? FlashMode.auto
        : (_flash == FlashMode.auto ? FlashMode.torch : FlashMode.off);
    await _c?.setFlashMode(next);
    setState(() => _flash = next);
  }

  Future<void> _pickPhotosFallback() async {
    final files = await ImagePicker().pickMultiImage();
    if (!mounted || files.isEmpty) return;
    Navigator.pop(context, [for (final f in files) f.path]);
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    final tk = AppTokens.of(context);
    return PopScope(
      canPop: false,
      // Back is the same as Done: keep what was taken.
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _shots);
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpace.s24),
                    child: EmptyState(
                      icon: Icons.no_photography_outlined,
                      title: t('camera'),
                      subtitle: _error!,
                      primaryLabel: t('importAction'),
                      onPrimary: _pickPhotosFallback,
                      secondaryLabel: t('close'),
                      onSecondary: () => Navigator.pop(context, _shots),
                    ),
                  ),
                )
              : c == null || !c.value.isInitialized
              ? const Center(child: CircularProgressIndicator())
              : Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpace.s8,
                        vertical: AppSpace.s4,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          IconButton(
                            color: Colors.white,
                            tooltip: t('close'),
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () => Navigator.pop(context, _shots),
                          ),
                          ActionChip(
                            backgroundColor: _autoCapture
                                ? tk.primary
                                : Colors.white.withValues(alpha: 0.14),
                            side: BorderSide.none,
                            label: Text(
                              _autoCapture ? 'Auto' : 'Manual',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                              ),
                            ),
                            onPressed: _toggleAutoCapture,
                          ),
                          IconButton(
                            color: Colors.white,
                            tooltip: t('flash'),
                            icon: Icon(
                              _flash == FlashMode.off
                                  ? Icons.flash_off_rounded
                                  : _flash == FlashMode.auto
                                  ? Icons.flash_auto_rounded
                                  : Icons.flash_on_rounded,
                            ),
                            onPressed: _toggleFlash,
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (_, box) => GestureDetector(
                          onTapUp: (d) => _focusAt(d, box),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              Center(child: CameraPreview(c)),
                              IgnorePointer(
                                child: _liveQuad != null
                                    ? CustomPaint(
                                        painter: _LiveQuadPainter(
                                          _liveQuad!,
                                          tk.capture,
                                        ),
                                      )
                                    : Padding(
                                        padding: const EdgeInsets.all(
                                          AppSpace.s24,
                                        ),
                                        child: Container(
                                          decoration: BoxDecoration(
                                            borderRadius: BorderRadius.circular(
                                              16,
                                            ),
                                            border: Border.all(
                                              color: tk.capture.withValues(
                                                alpha: 0.45,
                                              ),
                                              width: 1.5,
                                            ),
                                          ),
                                        ),
                                      ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Container(
                      color: Colors.black,
                      padding: const EdgeInsets.symmetric(
                        vertical: 12,
                        horizontal: 16,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_shots.isNotEmpty)
                            SizedBox(
                              height: 56,
                              child: ListView(
                                scrollDirection: Axis.horizontal,
                                children: [
                                  for (final p in _shots)
                                    Padding(
                                      padding: const EdgeInsets.only(right: 6),
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(6),
                                        child: Image.file(
                                          File(p),
                                          width: 44,
                                          height: 56,
                                          fit: BoxFit.cover,
                                          cacheWidth: 120,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              IconButton(
                                color: Colors.white,
                                tooltip: t('photos'),
                                icon: Icon(photosIcon),
                                onPressed: _pickPhotosFallback,
                              ),
                              GestureDetector(
                                onTap: _shoot,
                                child: Container(
                                  width: 72,
                                  height: 72,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: _busy ? Colors.grey : Colors.white,
                                    border: Border.all(
                                      color: Colors.white54,
                                      width: 4,
                                    ),
                                  ),
                                ),
                              ),
                              FilledButton(
                                onPressed: () => Navigator.pop(context, _shots),
                                child: Text(
                                  _shots.isEmpty
                                      ? t('close')
                                      : '${t('done')} (${_shots.length})',
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _LiveQuadPainter extends CustomPainter {
  const _LiveQuadPainter(this.quad, this.color);

  final Quad quad;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final pts = quad.points;
    final path = Path()
      ..moveTo(pts[0].$1 * size.width, pts[0].$2 * size.height)
      ..lineTo(pts[1].$1 * size.width, pts[1].$2 * size.height)
      ..lineTo(pts[2].$1 * size.width, pts[2].$2 * size.height)
      ..lineTo(pts[3].$1 * size.width, pts[3].$2 * size.height)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..color = color.withValues(alpha: 0.14)
        ..style = PaintingStyle.fill,
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
  }

  @override
  bool shouldRepaint(_LiveQuadPainter old) =>
      old.quad != quad || old.color != color;
}
