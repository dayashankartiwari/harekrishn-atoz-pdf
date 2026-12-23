import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import 'design/empty_state.dart';
import 'design/n_sheet.dart';
import 'design/n_widgets.dart';
import 'design/tokens.dart';
import 'doc_detect.dart';
import 'math_page.dart';
import 'qr_result.dart';
import 'signatures.dart';
import 'package:google_mlkit_barcode_scanning/google_mlkit_barcode_scanning.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'l10n.dart';
import 'design/platform_icons.dart';

/// Camera that keeps taking photos until Done (or [maxShots] reached).
/// Full quality, nothing is resized. Returns the file paths of the photos taken.
/// What the camera is taking a picture of. Document and receipt make pages, ID card and passport
/// make one card page, signature saves the ink, math solves the sum, QR opens the code reader.
enum CameraMode { qr, document, idCard, passport, signature, receipt, math }

class CameraPage extends StatefulWidget {
  const CameraPage({super.key, this.maxShots, this.showModes = false, this.onMode, this.lockedMode});

  final int? maxShots;

  /// Shows the mode row (QR code, Document, ID card, Passport, Signature, Receipt, Math).
  final bool showModes;

  /// Called with the chosen mode just before the photos are returned.
  final ValueChanged<CameraMode>? onMode;

  /// Opens the camera already in one mode (QR code or Math) and shows no mode row.
  final CameraMode? lockedMode;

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
  CameraMode _mode = CameraMode.document;
  bool _grid = false;
  double _zoom = 1, _minZoom = 1, _maxZoom = 1, _pinchBase = 1;
  int _res = 2; // 0 low, 1 medium, 2 high
  static const _presets = [ResolutionPreset.high, ResolutionPreset.veryHigh, ResolutionPreset.max];
  bool _streamBusy = false;
  DateTime _lastDetectAt = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastCaptureAt = DateTime.fromMillisecondsSinceEpoch(0);
  Quad? _liveQuad;
  Quad? _prevQuad;
  int _stableFrames = 0;
  bool _appActive = true;
  bool _starting = false;
  bool _restartAgain = false;
  Future<void>? _closing;
  bool _codeShowing = false;
  late final BarcodeScanner _barcodes = BarcodeScanner();

  bool get _isQr => _mode == CameraMode.qr;

  @override
  void initState() {
    super.initState();
    _mode = widget.lockedMode ?? CameraMode.document;
    if (_isQr) _autoCapture = true;
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  /// Opens the camera. Only one start runs at a time, and a start that finishes after the app went to
  /// the background closes its camera again, so locking the phone never leaves a stuck spinner.
  Future<void> _start() async {
    if (_starting) {
      _restartAgain = true;
      return;
    }
    _starting = true;
    try {
      do {
        _restartAgain = false;
        await _startOnce();
      } while (_restartAgain && mounted && _appActive);
    } finally {
      _starting = false;
    }
  }

  /// Closes the camera and waits until it is really closed.
  Future<void> _stop() async {
    final old = _c;
    _c = null;
    if (mounted) setState(() {});
    if (old != null) {
      _closing = old.dispose();
      await _closing;
    }
  }

  Future<void> _startOnce() async {
    if (!_appActive || !mounted) return;
    try {
      await _closing;
      _closing = null;
      final prev = _c;
      if (prev != null) {
        _c = null;
        await prev.dispose();
      }
      final cams = await availableCameras();
      if (cams.isEmpty) throw StateError('No camera found on this phone');
      final back = cams.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cams.first,
      );
      final c = CameraController(
        back,
        _presets[_res],
        enableAudio: false,
        // QR reading needs the raw frame format of each phone, photos stay JPEG.
        imageFormatGroup: _isQr
            ? (Platform.isAndroid ? ImageFormatGroup.nv21 : ImageFormatGroup.bgra8888)
            : ImageFormatGroup.jpeg,
      );
      await c.initialize();
      if (!mounted || !_appActive) {
        await c.dispose();
        return;
      }
      await c.setFlashMode(_flash);
      _minZoom = await c.getMinZoomLevel();
      _maxZoom = math.min(await c.getMaxZoomLevel(), 8);
      _zoom = _zoom.clamp(_minZoom, _maxZoom).toDouble();
      await c.setZoomLevel(_zoom);
      if (!mounted || !_appActive) {
        await c.dispose();
        return;
      }
      setState(() {
        _c = c;
        _error = null;
      });
      if (_autoCapture) _startStreamIfSupported(c);
    } on CameraException catch (e) {
      if (!mounted) return;
      setState(
        () => _error = e.code == 'CameraAccessDenied'
            ? 'Camera permission is off. Allow it in Settings, or choose Import below.'
            : 'Camera unavailable (${e.code}). Choose Import below.',
      );
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _appActive = true;
      if (_c == null && _error == null) _start();
    } else {
      // inactive, hidden or paused: lock key, app switch, call. Close the camera and wait for it.
      _appActive = false;
      _stop();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _c?.dispose();
    _barcodes.close();
    super.dispose();
  }

  Future<void> _setZoom(double z) async {
    final c = _c;
    if (c == null) return;
    final v = z.clamp(_minZoom, _maxZoom).toDouble();
    setState(() => _zoom = v);
    try {
      await c.setZoomLevel(v);
    } catch (_) {}
  }

  /// Tap on the 1x pill: 1x, 2x, 3x, then back (0.5x first when the lens can do it).
  void _cycleZoom() {
    final stops = [if (_minZoom <= 0.55) 0.5, 1.0, 2.0, 3.0].where((s) => s >= _minZoom && s <= _maxZoom).toList();
    if (stops.isEmpty) return;
    final next = stops.firstWhere((s) => s > _zoom + 0.05, orElse: () => stops.first);
    _setZoom(next);
  }

  Future<void> _changeRes(int r) async {
    if (r == _res) return;
    _res = r;
    await _stop();
    await _start();
  }

  String _zoomLabel() => _zoom == _zoom.roundToDouble() ? '${_zoom.round()}x' : '${_zoom.toStringAsFixed(1)}x';

  Future<void> _useSpecial(String path) async {
    final bytes = await File(path).readAsBytes();
    if (_mode == CameraMode.signature) {
      final png = await signatureFromPhoto(bytes, 0x111111);
      if (!mounted) return;
      if (png == null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('sigNoInk'))));
        return;
      }
      await SignatureLibrary.save(png);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('sigFromCamera'))));
      return;
    }
    final r = TextRecognizer();
    try {
      final res = await r.processImage(InputImage.fromFilePath(path));
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => MathPage(initialText: res.text.replaceAll('\n', ' ').trim())),
      );
    } finally {
      await r.close();
    }
  }

  Future<void> _setMode(CameraMode m) async {
    if (m == _mode) return;
    final wasQr = _isQr;
    setState(() {
      _mode = m;
      _liveQuad = null;
      _stableFrames = 0;
      // QR codes are read at once as they appear; the other modes wait for the shutter.
      if (m == CameraMode.qr) _autoCapture = true;
      if (wasQr && m != CameraMode.qr) _autoCapture = false;
    });
    // QR reading uses another frame format, so the camera is opened again.
    if (wasQr != _isQr) {
      await _stop();
      await _start();
    }
  }

  String _modeLabel(CameraMode m) => switch (m) {
        CameraMode.qr => t('modeQr'),
        CameraMode.document => t('modeDocument'),
        CameraMode.idCard => t('modeIdCard'),
        CameraMode.passport => t('modePassport'),
        CameraMode.signature => t('modeSignature'),
        CameraMode.receipt => t('modeReceipt'),
        CameraMode.math => t('modeMath'),
      };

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
      if (_isQr) {
        await _showCodeFrom(f.path);
        if (_autoCapture && mounted) _startStreamIfSupported(c);
        return;
      }
      if (widget.lockedMode == CameraMode.math) {
        // The Math solver reads the picture itself.
        _shots.add(f.path);
        if (mounted) Navigator.pop(context, _shots);
        return;
      }
      if (widget.showModes && (_mode == CameraMode.signature || _mode == CameraMode.math)) {
        await _useSpecial(f.path);
        if (mounted) setState(() => _busy = false);
        return;
      }
      _shots.add(f.path);
      final oneShot = widget.showModes && (_mode == CameraMode.idCard || _mode == CameraMode.passport);
      if (oneShot || (widget.maxShots != null && _shots.length >= widget.maxShots!)) {
        widget.onMode?.call(_mode);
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
      await c.startImageStream(_isQr ? _onQrFrame : _onCameraFrame);
    } catch (_) {}
  }

  Future<void> _stopStreamIfSupported(CameraController c) async {
    if (!c.value.isInitialized || !c.value.isStreamingImages) return;
    try {
      await c.stopImageStream();
    } catch (_) {}
  }

  /// Shows the code found in a picture, or says none was found.
  Future<void> _showCodeFrom(String path) async {
    if (_codeShowing) return;
    _codeShowing = true;
    try {
      final v = await readCodeFromPicture(path);
      if (!mounted) return;
      if (v == null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('No QR code or barcode in view')));
      } else {
        await showCodeResult(context, v);
      }
    } finally {
      _codeShowing = false;
    }
  }

  static const _turns = {
    DeviceOrientation.portraitUp: 0,
    DeviceOrientation.landscapeLeft: 90,
    DeviceOrientation.portraitDown: 180,
    DeviceOrientation.landscapeRight: 270,
  };

  InputImage? _qrInput(CameraImage frame, CameraController c) {
    final sensor = c.description.sensorOrientation;
    InputImageRotation? rotation;
    if (Platform.isIOS) {
      rotation = InputImageRotationValue.fromRawValue(sensor);
    } else {
      final turn = _turns[c.value.deviceOrientation];
      if (turn == null) return null;
      rotation = InputImageRotationValue.fromRawValue((sensor - turn + 360) % 360);
    }
    final format = InputImageFormatValue.fromRawValue(frame.format.raw);
    if (rotation == null || format == null || frame.planes.length != 1) return null;
    if (Platform.isAndroid && format != InputImageFormat.nv21) return null;
    if (Platform.isIOS && format != InputImageFormat.bgra8888) return null;
    final plane = frame.planes.first;
    return InputImage.fromBytes(
      bytes: plane.bytes,
      metadata: InputImageMetadata(
        size: Size(frame.width.toDouble(), frame.height.toDouble()),
        rotation: rotation,
        format: format,
        bytesPerRow: plane.bytesPerRow,
      ),
    );
  }

  /// QR Auto: reads the live frames and shows the code as soon as one is found.
  Future<void> _onQrFrame(CameraImage frame) async {
    if (!_autoCapture || _busy || _streamBusy || _codeShowing) return;
    final now = DateTime.now();
    if (now.difference(_lastDetectAt).inMilliseconds < 400) return;
    final c = _c;
    if (c == null) return;
    _lastDetectAt = now;
    _streamBusy = true;
    try {
      final input = _qrInput(frame, c);
      if (input == null) return;
      final found = await _barcodes.processImage(input);
      final v = found.map((b) => b.rawValue).whereType<String>().firstOrNull;
      if (v == null || !mounted || _codeShowing) return;
      _codeShowing = true;
      HapticFeedback.lightImpact();
      try {
        await showCodeResult(context, v);
      } finally {
        _codeShowing = false;
      }
    } catch (_) {
    } finally {
      _streamBusy = false;
    }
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
    if (_isQr) {
      final f = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (f != null) await _showCodeFrom(f.path);
      return;
    }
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
        backgroundColor: const Color(0xFF262A33),
        body: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment(-0.5, -1),
              end: Alignment(0.5, 1),
              colors: [Color(0xFF4A4F5C), Color(0xFF262A33)],
            ),
          ),
          child: SafeArea(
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
                : Stack(
                    fit: StackFit.expand,
                    children: [
                      LayoutBuilder(
                        builder: (_, box) => GestureDetector(
                          onTapUp: (d) => _focusAt(d, box),
                          onScaleStart: (_) => _pinchBase = _zoom,
                          onScaleUpdate: (d) {
                            if (d.pointerCount >= 2) _setZoom(_pinchBase * d.scale);
                          },
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              Center(child: CameraPreview(c)),
                              if (_grid) const IgnorePointer(child: CustomPaint(painter: _GridPainter())),
                              IgnorePointer(
                                child: _liveQuad != null
                                    ? CustomPaint(painter: _LiveQuadPainter(_liveQuad!, const Color(0xFF7CA3FF)))
                                    : Padding(
                                        padding: const EdgeInsets.fromLTRB(44, 120, 44, 170),
                                        child: Container(
                                          decoration: BoxDecoration(
                                            borderRadius: BorderRadius.circular(18),
                                            border: Border.all(
                                              color: const Color(0xFF7CA3FF).withValues(alpha: 0.5),
                                              width: 3,
                                            ),
                                          ),
                                        ),
                                      ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      Positioned(
                        left: 20,
                        right: 20,
                        top: 10,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            NChipButton(
                              icon: Icons.close_rounded,
                              size: 46,
                              radius: 17,
                              tooltip: t('close'),
                              onTap: () => Navigator.pop(context, _shots),
                            ),
                            const Spacer(),
                            GestureDetector(
                              onTap: _toggleAutoCapture,
                              child: NGlass(
                                radius: 20,
                                height: 46,
                                padding: const EdgeInsets.symmetric(horizontal: 14),
                                child: Row(mainAxisSize: MainAxisSize.min, children: [
                                  Text(
                                    _autoCapture ? t('modeAuto') : t('modeManual'),
                                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: tk.textPrimary),
                                  ),
                                  const SizedBox(width: 6),
                                  Icon(Icons.swap_horiz_rounded, size: 20, color: tk.textPrimary),
                                ]),
                              ),
                            ),
                            const SizedBox(width: 8),
                            NChipButton(
                              icon: _flash == FlashMode.off
                                  ? Icons.flash_off_rounded
                                  : _flash == FlashMode.auto
                                  ? Icons.flash_auto_rounded
                                  : Icons.flash_on_rounded,
                              size: 46,
                              radius: 17,
                              tooltip: t('flash'),
                              onTap: _toggleFlash,
                            ),
                            const SizedBox(width: 8),
                            NChipButton(
                              icon: _grid ? Icons.grid_on_rounded : Icons.grid_4x4_rounded,
                              size: 46,
                              radius: 17,
                              tooltip: t('gridLines'),
                              onTap: () => setState(() => _grid = !_grid),
                            ),
                          ],
                        ),
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 30,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_shots.isNotEmpty)
                              SizedBox(
                                height: 56,
                                child: ListView(
                                  scrollDirection: Axis.horizontal,
                                  shrinkWrap: true,
                                  padding: const EdgeInsets.symmetric(horizontal: 20),
                                  children: [
                                    for (final p in _shots)
                                      Padding(
                                        padding: const EdgeInsets.only(right: 6),
                                        child: ClipRRect(
                                          borderRadius: BorderRadius.circular(11),
                                          child: Image.file(File(p), width: 44, height: 56, fit: BoxFit.cover, cacheWidth: 120),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            if (_shots.isNotEmpty) const SizedBox(height: 14),
                            if (widget.showModes) ...[
                              SizedBox(
                                height: 36,
                                child: ListView(
                                  scrollDirection: Axis.horizontal,
                                  padding: const EdgeInsets.symmetric(horizontal: 16),
                                  children: [
                                    for (final m in CameraMode.values)
                                      Padding(
                                        padding: const EdgeInsets.only(right: 8),
                                        child: _ModeChip(label: _modeLabel(m), selected: _mode == m, onTap: () => _setMode(m)),
                                      ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 10),
                            ],
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 20),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  GestureDetector(
                                    onTap: _cycleZoom,
                                    child: Container(
                                      width: 56,
                                      height: 36,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: const Color(0xB3141E3C),
                                        borderRadius: BorderRadius.circular(18),
                                        border: Border.all(color: const Color(0x33FFFFFF)),
                                      ),
                                      child: Text(_zoomLabel(), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Colors.white)),
                                    ),
                                  ),
                                  PopupMenuButton<int>(
                                    tooltip: t('resolutionWord'),
                                    initialValue: _res,
                                    onSelected: _changeRes,
                                    itemBuilder: (_) => [
                                      PopupMenuItem(value: 2, child: Text(t('resHigh'))),
                                      PopupMenuItem(value: 1, child: Text(t('resMedium'))),
                                      PopupMenuItem(value: 0, child: Text(t('resLow'))),
                                    ],
                                    child: Container(
                                      height: 36,
                                      padding: const EdgeInsets.symmetric(horizontal: 16),
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: const Color(0xB3141E3C),
                                        borderRadius: BorderRadius.circular(18),
                                        border: Border.all(color: const Color(0x33FFFFFF)),
                                      ),
                                      child: Text(
                                        [t('resLow'), t('resMedium'), t('resHigh')][_res],
                                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Colors.white),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 22),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 40),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  NChipButton(
                                    icon: photosIcon,
                                    size: 46,
                                    radius: 17,
                                    tooltip: t('photos'),
                                    onTap: _pickPhotosFallback,
                                  ),
                                  GestureDetector(
                                    onTap: _shoot,
                                    child: Container(
                                      width: 84,
                                      height: 84,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: const Color(0x59FFFFFF),
                                        border: Border.all(color: const Color(0xB3FFFFFF)),
                                      ),
                                      child: Container(
                                        width: 64,
                                        height: 64,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: _busy ? Colors.grey : Colors.white,
                                          boxShadow: const [BoxShadow(color: Color(0x4D000000), blurRadius: 20, offset: Offset(0, 8))],
                                        ),
                                      ),
                                    ),
                                  ),
                                  NChipButton(
                                    icon: Icons.check_rounded,
                                    size: 46,
                                    radius: 17,
                                    tooltip: t('done'),
                                    onTap: () {
                                      widget.onMode?.call(_mode);
                                      Navigator.pop(context, _shots);
                                    },
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class _ModeChip extends StatelessWidget {
  const _ModeChip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bg = selected
        ? (dark ? const Color(0xFFEAF0FF) : const Color(0xFF1B2A4E))
        : (dark ? const Color(0x99141E3C) : const Color(0xB8FFFFFF));
    final fg = selected
        ? (dark ? const Color(0xFF0F1A35) : Colors.white)
        : (dark ? const Color(0xFFEAF0FF) : const Color(0xFF1B2A4E));
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(18)),
        child: Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: fg)),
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

/// Rule-of-thirds lines over the preview.
class _GridPainter extends CustomPainter {
  const _GridPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = const Color(0x99FFFFFF)
      ..strokeWidth = 1;
    for (var i = 1; i < 3; i++) {
      canvas.drawLine(Offset(size.width * i / 3, 0), Offset(size.width * i / 3, size.height), p);
      canvas.drawLine(Offset(0, size.height * i / 3), Offset(size.width, size.height * i / 3), p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}
