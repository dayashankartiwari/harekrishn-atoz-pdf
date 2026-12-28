import 'dart:async';
import 'dart:ui' show ImageFilter;
import 'dart:typed_data';
import 'dart:io';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:photo_manager/photo_manager.dart';

import 'design/empty_state.dart';
import 'design/tokens.dart';
import 'ar_measure_page.dart';
import 'ar_support.dart';
import 'area_page.dart';
import 'count_objects.dart';
import 'count_page.dart';
import 'doc_detect.dart';
import 'how_it_works.dart';
import 'qr_result.dart';
import 'signature_result.dart';
import 'signatures.dart';
import 'package:google_mlkit_barcode_scanning/google_mlkit_barcode_scanning.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'l10n.dart';

/// Camera that keeps taking photos until Done (or [maxShots] reached).
/// Full quality, nothing is resized. Returns the file paths of the photos taken.
/// What the camera is taking a picture of. Document and receipt make pages, ID card and passport
/// make one card page, signature saves the ink, QR opens the code reader.
enum CameraMode { qr, document, idCard, passport, signature, receipt, area, count }

/// "Scan the back too?" for an ID card. True scans the back, false keeps the front only.
Future<bool?> askCardBackSide(BuildContext context) => showDialog<bool>(
  context: context,
  builder: (ctx) => AlertDialog(
    title: Text(t('backSide')),
    content: Text(t('scanBackQ')),
    actions: [
      TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(t('frontOnly'))),
      FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(t('scanBack'))),
    ],
  ),
);

/// Reads the phone's camera list ahead of time, so opening the camera does not wait for it.
abstract final class CameraWarmup {
  static Future<List<CameraDescription>>? _cams;

  static Future<List<CameraDescription>> cameras() {
    final f = _cams ??= availableCameras();
    f.catchError((Object _) {
      if (identical(_cams, f)) _cams = null;
      return <CameraDescription>[];
    });
    return f;
  }

  /// Called when the app starts.
  static void start() => unawaited(cameras().then((_) {}, onError: (Object e) => debugPrint('[camera] warm-up: $e')));
}

class CameraPage extends StatefulWidget {
  const CameraPage({
    super.key,
    this.maxShots,
    this.showModes = false,
    this.onMode,
    this.lockedMode,
    this.initialMode,
    this.onFinish,
  });

  final int? maxShots;

  /// Shows the mode row (QR code, Document, ID card, Passport, Signature, Receipt).
  final bool showModes;

  /// Called with the chosen mode just before the photos are returned.
  final ValueChanged<CameraMode>? onMode;

  /// Opens the camera already in one mode (QR code) and shows no mode row.
  final CameraMode? lockedMode;

  /// The mode that is selected when the camera opens. The mode row still shows, so it can be changed.
  final CameraMode? initialMode;

  /// Runs when the tick is pressed (or a card is complete), with the camera still open underneath, so Back
  /// from the next screens returns to the camera. Without it the camera closes and returns the photo paths.
  final Future<void> Function(List<String> paths, CameraMode mode)? onFinish;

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
  final Map<CameraMode, GlobalKey> _modeKeys = {for (final m in CameraMode.values) m: GlobalKey()};

  /// Keeps the picked mode in the middle of the mode bar, so the bar never jumps back to its start.
  bool _modeDragging = false;

  /// Scrolling the mode bar with a finger: when it stops, the mode in the centre becomes the selected mode.
  /// All the way to the left or right picks the first or last mode.
  bool _onModeScroll(ScrollNotification n) {
    if (n is ScrollStartNotification && n.dragDetails != null) {
      _modeDragging = true;
    } else if (n is ScrollEndNotification && _modeDragging) {
      _modeDragging = false;
      final m = n.metrics;
      CameraMode? pick;
      if (m.pixels <= m.minScrollExtent + 1) {
        pick = _shownModes.first;
      } else if (m.pixels >= m.maxScrollExtent - 1) {
        pick = _shownModes.last;
      } else {
        final box = n.context?.findRenderObject();
        if (box is RenderBox) {
          final mid = box.localToGlobal(box.size.center(Offset.zero)).dx;
          var best = double.infinity;
          for (final mode in _shownModes) {
            final r = _modeKeys[mode]?.currentContext?.findRenderObject();
            if (r is! RenderBox || !r.attached) continue;
            final d = (r.localToGlobal(r.size.center(Offset.zero)).dx - mid)
                .abs();
            if (d < best) {
              best = d;
              pick = mode;
            }
          }
        }
      }
      if (pick != null && pick != _mode) _setMode(pick);
    }
    return false;
  }

  void _centerMode() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _modeKeys[_mode]?.currentContext;
      if (ctx != null && ctx.mounted) {
        Scrollable.ensureVisible(ctx, alignment: 0.5, duration: const Duration(milliseconds: 200));
      }
    });
  }
  bool _grid = false;
  double _zoom = 1, _minZoom = 1, _maxZoom = 1, _pinchBase = 1;
  int _res = 2; // 0 low, 1 medium, 2 high
  static const _presets = [ResolutionPreset.high, ResolutionPreset.veryHigh, ResolutionPreset.max];
  bool _streamBusy = false;
  // Count mode: dots found on the live picture, as fractions of the picture (0 to 1).
  List<Offset> _liveDots = const [];
  int _countKindIndex = 0;
  bool _countDark = true;
  bool _kindOpen = false;
  bool _countBusy = false;
  DateTime _lastDetectAt = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastCaptureAt = DateTime.fromMillisecondsSinceEpoch(0);
  Quad? _liveQuad;
  Rect? _sigBox; // Signature mode, Auto: the signature found in the live picture (fractions of the picture)
  Quad? _prevQuad;
  int _stableFrames = 0;
  bool _appActive = true;
  bool _starting = false;
  bool _photoAsked = false;
  bool _restartAgain = false;
  Future<void>? _closing;
  bool _codeShowing = false;
  bool _finishing = false;
  bool _expectBack = false;
  bool _bothSides = false;
  int? _count;
  Timer? _countTimer;
  Uint8List? _lastPhoto;
  late final BarcodeScanner _barcodes = BarcodeScanner();

  /// Area and Count stay in the code but are hidden from the mode bar for now (to be reworked later).
  static const _hiddenModes = {CameraMode.area, CameraMode.count};
  static final _shownModes = [
    for (final m in CameraMode.values)
      if (!_hiddenModes.contains(m)) m,
  ];

  bool get _isQr => _mode == CameraMode.qr;

  /// ID card and passport take one card at a time. It also applies when the camera is locked to ID card.
  bool get _cardMode =>
      (widget.showModes || widget.lockedMode == CameraMode.idCard) &&
      (_mode == CameraMode.idCard || _mode == CameraMode.passport);

  @override
  void initState() {
    super.initState();
    _mode = widget.lockedMode ?? widget.initialMode ?? CameraMode.document;
    if (_isQr) _autoCapture = true;
    WidgetsBinding.instance.addObserver(this);
    _centerMode();
    _start();
  }

  /// The newest picture in the Gallery (Photos on iPhone), shown on the button that opens it.
  /// Without access to the photos the button shows a plain gallery icon.
  Future<void> _loadLastPhoto({bool ask = false}) async {
    try {
      // At start the phone is only asked what it already knows. The question to the user comes from a tap on the button.
      var perm = await PhotoManager.getPermissionState(requestOption: const PermissionRequestOption());
      if (!perm.hasAccess && ask) perm = await PhotoManager.requestPermissionExtend();
      if (!perm.hasAccess) return;
      // Newest first, by creation date, so the button shows the latest picture and not the oldest one.
      final albums = await PhotoManager.getAssetPathList(
        type: RequestType.image,
        onlyAll: true,
        filterOption: FilterOptionGroup(orders: const [OrderOption()]),
      );
      if (albums.isEmpty) return;
      final latest = await albums.first.getAssetListRange(start: 0, end: 1);
      if (latest.isEmpty) return;
      final bytes = await latest.first.thumbnailDataWithSize(const ThumbnailSize(160, 160));
      if (mounted && bytes != null) setState(() => _lastPhoto = bytes);
    } catch (e) {
      debugPrint('[camera] last photo: $e');
    }
  }

  /// The gallery button: the first tap asks for access to the photos (if not asked before), then opens the picker.
  Future<void> _openGallery() async {
    await _loadLastPhoto(ask: true);
    if (!mounted) return;
    await _pickPhotosFallback();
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
      final cams = await CameraWarmup.cameras();
      if (cams.isEmpty) throw StateError('No camera found on this phone');
      final back = cams.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cams.first,
      );
      final c = CameraController(
        back,
        _presets[_res],
        enableAudio: false,
        // The live pictures (QR, page and signature finding) need the raw frame format of each phone.
        // Photos taken with the shutter are always JPEG.
        imageFormatGroup: Platform.isAndroid ? ImageFormatGroup.nv21 : ImageFormatGroup.bgra8888,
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
      // The Photos question comes only after the camera is open. Asked together, Android drops the camera one.
      if (!_photoAsked) {
        _photoAsked = true;
        unawaited(_loadLastPhoto());
      }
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
      if (_c == null && _error == null && !_finishing) _start();
    } else {
      // inactive, hidden or paused: lock key, app switch, call. Close the camera and wait for it.
      _appActive = false;
      _stop();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _countTimer?.cancel();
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
      final png = await signatureFromPhoto(bytes, keepInkColour);
      if (!mounted) return;
      if (png == null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('sigNoInk'))));
        return;
      }
      final kept = await showSignatureResult(context, png);
      if (kept && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('sigSavedMsg')), persist: false, duration: const Duration(seconds: 2)));
      }
      return;
    }
    if (_mode == CameraMode.count || _mode == CameraMode.area) {
      final png = await Navigator.push<Uint8List>(
        context,
        MaterialPageRoute(builder: (_) => _mode == CameraMode.area ? AreaPage(photo: bytes) : CountPage(photo: bytes, kindKey: countKinds[_countKindIndex].key, dark: _countDark)),
      );
      if (png == null || !mounted) return;
      final f = File('${(await getTemporaryDirectory()).path}/count_${DateTime.now().microsecondsSinceEpoch}.png');
      await f.writeAsBytes(png);
      _shots.add(f.path);
      if (mounted) setState(() {});
      return;
    }
  }

  Future<void> _setMode(CameraMode m) async {
    if (m == _mode) return;
    _cancelCount();
    final wasQr = _isQr;
    setState(() {
      _mode = m;
      _liveQuad = null;
      _sigBox = null;
      _stableFrames = 0;
      // QR codes are read at once as they appear; the other modes wait for the shutter.
      if (m == CameraMode.qr) _autoCapture = true;
      if (wasQr && m != CameraMode.qr) _autoCapture = false;
    });
    _centerMode();
    // QR reading uses another frame format, so the camera is opened again.
    if (wasQr != _isQr) {
      await _stop();
      await _start();
    }
    // Count mode reads the live picture to show the dots.
    final c = _c;
    if (c != null) {
      if (m == CameraMode.count) {
        await _stopStreamIfSupported(c);
        if (mounted && _mode == CameraMode.count) await _startStreamIfSupported(c);
      } else if (_liveDots.isNotEmpty || c.value.isStreamingImages) {
        if (mounted) setState(() => _liveDots = const []);
        if (!_autoCapture || m == CameraMode.qr) {
          await _stopStreamIfSupported(c);
        } else {
          await _stopStreamIfSupported(c);
          if (mounted) await _startStreamIfSupported(c);
        }
      }
    }
  }

  String _modeLabel(CameraMode m) => switch (m) {
        CameraMode.qr => t('modeQr'),
        CameraMode.document => t('modeDocument'),
        CameraMode.idCard => t('modeIdCard'),
        CameraMode.passport => t('modePassport'),
        CameraMode.signature => t('modeSignature'),
        CameraMode.receipt => t('modeReceipt'),
        CameraMode.area => t('modeArea'),
        CameraMode.count => t('modeCount'),
      };

  /// Area on phones with Apple AR or Google AR: the AR screen takes over the camera, then the camera comes back.
  Future<void> _measureWithAr() async {
    setState(() => _busy = true);
    await _stop();
    if (!mounted) return;
    final png = await Navigator.push<Uint8List>(context, MaterialPageRoute(builder: (_) => const ArMeasurePage()));
    if (png != null && mounted) {
      final f = File('${(await getTemporaryDirectory()).path}/area_${DateTime.now().microsecondsSinceEpoch}.png');
      await f.writeAsBytes(png);
      _shots.add(f.path);
    }
    _lastCaptureAt = DateTime.now();
    if (!mounted) return;
    setState(() => _busy = false);
    await _start();
  }

  Future<void> _shoot() async {
    final c = _c;
    if (c == null || _busy) return;
    if (DateTime.now().difference(_lastCaptureAt).inMilliseconds < 600) return;
    if (_mode == CameraMode.area && await ArSupport.available()) {
      await _measureWithAr();
      return;
    }
    // Feedback at the moment of the tap, before the slow part starts.
    HapticFeedback.lightImpact();
    setState(() => _busy = true);
    final timer = Stopwatch()..start();
    try {
      await _stopStreamIfSupported(c);
      final stopMs = timer.elapsedMilliseconds;
      final f = await c.takePicture();
      debugPrint('[camera] stop stream ${stopMs}ms, takePicture ${timer.elapsedMilliseconds - stopMs}ms, ${_presets[_res]}');
      _lastCaptureAt = DateTime.now();
      _stableFrames = 0;
      _prevQuad = null;
      if (!_isQr && _mode != CameraMode.document && _liveQuad == null) await _cropToBox(f.path);
      if (_isQr) {
        await _showCodeFrom(f.path);
        if (_autoCapture && mounted) _startStreamIfSupported(c);
        return;
      }
      if (widget.showModes && (_mode == CameraMode.signature || _mode == CameraMode.count || _mode == CameraMode.area)) {
        await _useSpecial(f.path);
        if (mounted && (_mode == CameraMode.count || _autoCapture))
          _startStreamIfSupported(c);
        if (mounted) setState(() => _busy = false);
        return;
      }
      _shots.add(f.path);
      debugPrint('[camera] photo ready after ${timer.elapsedMilliseconds}ms');
      if (_cardMode) {
        await _cardStep();
        return;
      }
      if (widget.maxShots != null && _shots.length >= widget.maxShots!) {
        await _finish();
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

  /// ID card: asks once about the back side, then waits for the back picture. A passport works the same way with its address page.
  Future<void> _cardStep() async {
    if (_shots.length >= 2) {
      await _finish();
      return;
    }
    if (_bothSides) {
      setState(() => _expectBack = true);
    } else {
      await _finish();
    }
  }

  /// One side or both sides (ID card), Photo Page or Photo + Address (passport), in the row with the zoom and quality buttons.
  Widget _sidesChoice() {
    return _GlassPill(
      blue: true,
      radius: 19,
      padding: const EdgeInsets.all(3),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        for (final both in [false, true])
          GestureDetector(
            key: Key(both ? 'cam_both_sides' : 'cam_one_side'),
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => _bothSides = both),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
              decoration: BoxDecoration(
                color: _bothSides == both ? const Color(0xBF78A0FF) : Colors.transparent,
                borderRadius: BorderRadius.circular(16),
                border: _bothSides == both ? Border.all(color: const Color(0xB3FFFFFF)) : null,
              ),
              child: Text(
                _mode == CameraMode.passport ? (both ? t('passBothPages') : t('passOnePage')) : (both ? t('camBothSides') : t('camOneSide')),
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.white),
              ),
            ),
          ),
      ]),
    );
  }

  /// X and the Back button. With [CameraPage.onFinish] the camera closes and the photos are dropped, because
  /// only the tick continues to the next screens. Without it they behave like the tick, as before.
  void _close() {
    if (widget.onFinish != null) {
      Navigator.pop(context, <String>[]);
    } else {
      unawaited(_finish());
    }
  }

  /// The tick. With [CameraPage.onFinish] the next screens open on top of the camera, so Back
  /// from them returns here. Without it the camera closes and returns the photo paths.
  Future<void> _finish() async {
    if (_finishing) return;
    final next = widget.onFinish;
    if (next == null || _shots.isEmpty) {
      widget.onMode?.call(_mode);
      Navigator.pop(context, _shots);
      return;
    }
    _finishing = true;
    try {
      // The camera is closed while the next screens are open, and opened again when Back lands here.
      await _stop();
      await next(List.of(_shots), _mode);
    } finally {
      _finishing = false;
    }
    if (!mounted) return;
    unawaited(_start());
    // A card starts again from its front when Back lands here.
    if (_mode == CameraMode.idCard || _mode == CameraMode.passport) {
      setState(() {
        _shots.clear();
        _expectBack = false;
      });
    }
  }

  Future<void> _startStreamIfSupported(CameraController c) async {
    if (!c.value.isInitialized || c.value.isStreamingImages) return;
    try {
      await c.startImageStream(_isQr ? _onQrFrame : (_mode == CameraMode.count ? _onCountFrame : _onCameraFrame));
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

  /// Count mode: finds the objects in the live picture about twice a second and shows a dot on each.
  void _onCountFrame(CameraImage frame) {
    if (_mode != CameraMode.count || _busy || _countBusy || frame.planes.isEmpty) return;
    final now = DateTime.now();
    if (now.difference(_lastDetectAt).inMilliseconds < 600) return;
    _lastDetectAt = now;
    final c = _c;
    if (c == null) return;
    _countBusy = true;
    final kind = countKinds[_countKindIndex];
    try {
      final bgra = frame.format.group == ImageFormatGroup.bgra8888;
      final plane = frame.planes.first;
      final step = math.max(1, math.max(frame.width, frame.height) ~/ 220);
      final dw = frame.width ~/ step, dh = frame.height ~/ step;
      final gray = img.Image(width: dw, height: dh);
      final bytes = plane.bytes;
      final stride = plane.bytesPerRow;
      for (var y = 0; y < dh; y++) {
        final row = y * step * stride;
        for (var x = 0; x < dw; x++) {
          final i = row + x * step * (bgra ? 4 : 1);
          final luma = bgra
              ? (i + 2 < bytes.length ? ((bytes[i] * 29 + bytes[i + 1] * 150 + bytes[i + 2] * 77) >> 8) : 128)
              : (i < bytes.length ? bytes[i] : 128);
          gray.setPixelRgb(x, y, luma, luma, luma);
        }
      }
      final turn = c.description.sensorOrientation;
      compute(_countLive, (gray, _countDark, kind.sens, kind.splitAt, kind.smallest)).then((spots) {
        if (!mounted || _mode != CameraMode.count) return;
        // The frame comes in the sensor's direction; turn each point to the upright picture.
        Offset up(CountSpot p) => switch (turn) {
          90 => Offset(1 - p.y, p.x),
          180 => Offset(1 - p.x, 1 - p.y),
          270 => Offset(p.y, 1 - p.x),
          _ => Offset(p.x, p.y),
        };
        setState(() => _liveDots = [for (final s in spots) up(s)]);
      }).whenComplete(() => _countBusy = false);
    } catch (_) {
      _countBusy = false;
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
      final bgra = frame.format.group == ImageFormatGroup.bgra8888;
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
          final idx = rowOff + (x * step) * (bgra ? 4 : 1);
          final luma = bgra
              ? (idx + 2 < bytes.length
                    ? ((bytes[idx] * 29 +
                              bytes[idx + 1] * 150 +
                              bytes[idx + 2] * 77) >>
                          8)
                    : 128)
              : (idx < bytes.length ? bytes[idx] : 128);
          gray.setPixelRgb(x, y, luma, luma, luma);
        }
      }
      if (_mode == CameraMode.signature) {
        _onSignatureFrame(gray);
        return;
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
      if (q == null) {
        _cancelCount();
      } else if (_stableFrames >= 2 &&
          _count == null &&
          DateTime.now().difference(_lastCaptureAt).inMilliseconds >= 1800) {
        _startCount();
      }
    } catch (_) {
    } finally {
      _streamBusy = false;
    }
  }

  /// Signature mode in Auto: finds the signature in the live picture, shows a box on it, and captures when it is steady.
  void _onSignatureFrame(img.Image gray) {
    final found = findSignatureLive(gray);
    if (!mounted) return;
    Rect? box;
    if (found != null) {
      final (l, t0, r, b) = found;
      final area = (r - l) * (b - t0);
      // Too small is a speck, too big is the whole screen and not a signature.
      if (area >= 0.015 && area <= 0.7) {
        // The frame comes in the sensor's direction; turn the box to the upright picture.
        final turn = _c?.description.sensorOrientation ?? 90;
        box = switch (turn) {
          90 => Rect.fromLTRB(1 - b, l, 1 - t0, r),
          180 => Rect.fromLTRB(1 - r, 1 - b, 1 - l, 1 - t0),
          270 => Rect.fromLTRB(t0, 1 - r, b, 1 - l),
          _ => Rect.fromLTRB(l, t0, r, b),
        };
      }
    }
    final prev = _sigBox;
    if (box != null &&
        prev != null &&
        (box.center - prev.center).distance < 0.06 &&
        ((box.width - prev.width).abs() < 0.08)) {
      _stableFrames++;
    } else {
      _stableFrames = box != null ? 1 : 0;
    }
    setState(() => _sigBox = box);
    if (box == null) {
      _cancelCount();
    } else if (_stableFrames >= 2 &&
        _count == null &&
        DateTime.now().difference(_lastCaptureAt).inMilliseconds >= 1800) {
      _startCount();
    }
  }

  /// Auto mode: the page is steady, so 3, 2, 1 shows in the shutter and the photo is taken at 0.
  void _startCount() {
    _countTimer?.cancel();
    setState(() => _count = 3);
    _countTimer = Timer.periodic(const Duration(seconds: 1), (tm) {
      if (!mounted ||
          !_autoCapture ||
          (_liveQuad == null && _sigBox == null) ||
          _busy) {
        _cancelCount();
        return;
      }
      final next = (_count ?? 1) - 1;
      if (next <= 0) {
        tm.cancel();
        setState(() => _count = null);
        _shoot();
      } else {
        HapticFeedback.selectionClick();
        setState(() => _count = next);
      }
    });
  }

  void _cancelCount() {
    _countTimer?.cancel();
    _countTimer = null;
    if (_count != null && mounted) setState(() => _count = null);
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
    _cancelCount();
    final next = !_autoCapture;
    setState(() {
      _autoCapture = next;
      _liveQuad = null;
      _sigBox = null;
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
    final picked = [for (final f in files) f.path];
    if (widget.onFinish == null) {
      Navigator.pop(context, picked);
      return;
    }
    _shots.addAll(picked);
    if (_cardMode) {
      await _cardStep();
      return;
    }
    await _finish();
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    final tk = AppTokens.of(context);
    final live = c != null && c.value.isInitialized;
    final pad = MediaQuery.paddingOf(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    // White controls over the camera picture, app colours until the picture is there.
    final fg = live ? Colors.white : tk.textPrimary;
    final accent = live ? const Color(0xFF8FB0FF) : tk.primary;
    final shadows = live ? const [Shadow(color: Color(0x99000000), blurRadius: 4)] : null;
    final cardMode = _cardMode;
    return PopScope(
      canPop: false,
      // Back is the same as Done: keep what was taken.
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Scaffold(
        backgroundColor: tk.canvas,
        body: Stack(
          fit: StackFit.expand,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: tk.canvas,
                gradient: dark
                    ? null
                    : const LinearGradient(
                        begin: Alignment(-0.3, -1),
                        end: Alignment(0.3, 1),
                        colors: [Color(0xFFEAF7F2), Color(0xFFEDF3FF), Color(0xFFFFF4EC)],
                        stops: [0, 0.55, 1],
                      ),
              ),
            ),
            if (_error != null)
              SafeArea(
                child: Center(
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
                ),
              )
            else ...[
              if (live) ..._previewLayers(c, pad),
              if (live) ...[
                IgnorePointer(
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: Container(
                      height: pad.top + 120,
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0x66000000), Color(0x00000000)],
                        ),
                      ),
                    ),
                  ),
                ),
                IgnorePointer(
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: Container(
                      height: pad.bottom + 240,
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0x00000000), Color(0x80000000)],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
              Positioned(
                left: 20,
                right: 20,
                top: pad.top + 10,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _FloatIcon(key: const Key('cam_close'), icon: Icons.close_rounded, color: fg, shadows: shadows, tooltip: t('close'), onTap: _close),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _toggleAutoCapture,
                      child: _GlassChip(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Text(
                              _autoCapture ? t('modeAuto') : t('modeManual'),
                              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: fg, shadows: shadows),
                            ),
                            const SizedBox(width: 6),
                            Icon(Icons.swap_horiz_rounded, size: 20, color: fg, shadows: shadows),
                          ]),
                        ),
                      ),
                    ),
                    _FloatIcon(
                      icon: _flash == FlashMode.off
                          ? Icons.flash_off_rounded
                          : _flash == FlashMode.auto
                          ? Icons.flash_auto_rounded
                          : Icons.flash_on_rounded,
                      color: fg,
                      shadows: shadows,
                      tooltip: t('flash'),
                      onTap: _toggleFlash,
                    ),
                    _FloatIcon(
                      icon: _grid ? Icons.grid_on_rounded : Icons.grid_off_rounded,
                      color: fg,
                      shadows: shadows,
                      tooltip: t('gridLines'),
                      onTap: () => setState(() => _grid = !_grid),
                    ),
                    if (_expectBack)
                      const SizedBox(width: 46, height: 46)
                    else
                      _FloatIcon(
                        key: const Key('cam_how'),
                        icon: Icons.play_circle_outline_rounded,
                        color: fg,
                        shadows: shadows,
                        tooltip: t('howItWorks'),
                        onTap: _showHow,
                      ),
                  ],
                ),
              ),
              Positioned(
                top: pad.top + 62,
                left: 0,
                right: 0,
                child: IgnorePointer(
                  child: Center(
                    child: _GlassPill(
                      blue: true,
                      radius: 15,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                      child: Text(
                        _hint,
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Colors.white, shadows: [Shadow(color: Color(0x66000000), blurRadius: 4)]),
                      ),
                    ),
                  ),
                ),
              ),
              if (_mode == CameraMode.count && !_expectBack && _liveDots.isNotEmpty)
                Positioned(
                  top: pad.top + 100,
                  left: 22,
                  child: IgnorePointer(
                    child: Text(
                      '${_liveDots.length}',
                      key: const Key('cam_count_total'),
                      style: TextStyle(fontSize: 56, fontWeight: FontWeight.w800, color: Colors.white, shadows: shadows),
                    ),
                  ),
                ),
              if (_mode == CameraMode.count)
                Positioned(
                  bottom: pad.bottom + 250,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_kindOpen)
                          Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            width: 190,
                            decoration: BoxDecoration(color: const Color(0xDD14161C), borderRadius: BorderRadius.circular(14)),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                for (var i = 0; i < countKinds.length; i++)
                                  GestureDetector(
                                    key: Key('cam_kind_${countKinds[i].key}'),
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () => setState(() {
                                      _countKindIndex = i;
                                      _countDark = countKinds[i].dark;
                                      _kindOpen = false;
                                      _liveDots = const [];
                                    }),
                                    child: SizedBox(
                                      height: 32,
                                      child: Center(
                                        child: Text(
                                          t(countKinds[i].key),
                                          style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w700,
                                            color: i == _countKindIndex ? const Color(0xFF6FB0FF) : Colors.white,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            GestureDetector(
                              key: const Key('cam_count_kind'),
                              behavior: HitTestBehavior.opaque,
                              onTap: () => setState(() => _kindOpen = !_kindOpen),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                                decoration: BoxDecoration(color: const Color(0x99000000), borderRadius: BorderRadius.circular(15)),
                                child: Text(
                                  t(countKinds[_countKindIndex].key),
                                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Colors.white),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            GestureDetector(
                              key: const Key('cam_count_dark'),
                              behavior: HitTestBehavior.opaque,
                              onTap: () => setState(() {
                                _countDark = !_countDark;
                                _liveDots = const [];
                              }),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                                decoration: BoxDecoration(color: const Color(0x99000000), borderRadius: BorderRadius.circular(15)),
                                child: Text(
                                  t(_countDark ? 'countOtherDark' : 'countOtherLight'),
                                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Colors.white),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              Positioned(
                left: 0,
                right: 0,
                bottom: pad.bottom + 30,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.showModes) ...[
                      SizedBox(
                        height: 40,
                        child: NotificationListener<ScrollNotification>(
                          onNotification: _onModeScroll,
                          child: ListView(
                            key: const PageStorageKey('cam_modes'),
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            children: [
                              for (final m in _shownModes)
                                _ModeLabel(
                                  key: _modeKeys[m],
                                  label: _modeLabel(m).toUpperCase(),
                                  selected: _mode == m,
                                  color: fg,
                                  accent: accent,
                                  shadows: shadows,
                                  onTap: () => _setMode(m),
                                ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          GestureDetector(
                            onTap: _cycleZoom,
                            child: _GlassPill(
                              radius: 18,
                              width: 36,
                              height: 36,
                              child: Text(_zoomLabel(), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Colors.white, shadows: [Shadow(color: Color(0x66000000), blurRadius: 4)])),
                            ),
                          ),
                          if (cardMode && !_expectBack && _shots.isEmpty) _sidesChoice(),
                          PopupMenuButton<int>(
                            tooltip: t('resolutionWord'),
                            initialValue: _res,
                            onSelected: _changeRes,
                            itemBuilder: (_) => [
                              PopupMenuItem(value: 2, child: Text(t('resHigh'))),
                              PopupMenuItem(value: 1, child: Text(t('resMedium'))),
                              PopupMenuItem(value: 0, child: Text(t('resLow'))),
                            ],
                            child: _GlassPill(
                              radius: 12,
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                              child: Text(
                                [t('resLow'), t('resMedium'), t('resHigh')][_res],
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Colors.white, shadows: [Shadow(color: Color(0x66000000), blurRadius: 4)]),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 30),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Tooltip(
                            message: t('photos'),
                            child: GestureDetector(
                              onTap: _openGallery,
                              child: Container(
                                width: 48,
                                height: 48,
                                clipBehavior: Clip.antiAlias,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: fg, width: 2),
                                ),
                                child: _lastPhoto != null
                                    ? Image.memory(_lastPhoto!, width: 48, height: 48, fit: BoxFit.cover)
                                    : Icon(Icons.photo_library_outlined, color: fg, size: 24),
                              ),
                            ),
                          ),
                          GestureDetector(
                            key: const Key('cam_shutter'),
                            onTap: () {
                              _cancelCount();
                              _shoot();
                            },
                            child: Container(
                              width: 84,
                              height: 84,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: const Color(0x59FFFFFF),
                                border: Border.all(color: live ? const Color(0xB3FFFFFF) : Colors.white, width: live ? 1 : 3),
                              ),
                              child: Container(
                                width: 64,
                                height: 64,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: _busy ? Colors.grey : (live ? Colors.white : null),
                                  gradient: (!_busy && !live)
                                      ? const LinearGradient(colors: [Color(0xFF6E96FF), Color(0xFF916EFF)])
                                      : null,
                                  boxShadow: const [BoxShadow(color: Color(0x4D000000), blurRadius: 20, offset: Offset(0, 8))],
                                ),
                                alignment: Alignment.center,
                                child: _count == null
                                    ? null
                                    : Text('$_count', style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800, color: Color(0xFF1B2A4E))),
                              ),
                            ),
                          ),
                          GestureDetector(
                            key: const Key('cam_done'),
                            onTap: () => unawaited(_finish()),
                            child: Tooltip(
                              message: t('done'),
                              child: _shots.isEmpty
                                  ? Container(
                                      width: 44,
                                      height: 44,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: fg, width: 2)),
                                      child: Icon(Icons.check_rounded, color: fg, size: 24),
                                    )
                                  : SizedBox(
                                      width: 66,
                                      height: 56,
                                      child: Stack(
                                        clipBehavior: Clip.none,
                                        children: [
                                          Positioned(
                                            left: 0,
                                            top: 2,
                                            child: Container(
                                              key: const Key('cam_shot_0'),
                                              width: 46,
                                              height: 48,
                                              clipBehavior: Clip.antiAlias,
                                              decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xB3FFFFFF), width: 1.5)),
                                              child: Image.file(File(_shots.last), fit: BoxFit.cover, cacheWidth: 120),
                                            ),
                                          ),
                                          Positioned(
                                            left: -7,
                                            top: -4,
                                            child: Container(
                                              width: 22,
                                              height: 22,
                                              alignment: Alignment.center,
                                              decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF3D6BFF)),
                                              child: Text('${_shots.length}', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
                                            ),
                                          ),
                                          Positioned(
                                            right: 0,
                                            top: 16,
                                            child: Icon(Icons.chevron_right_rounded, color: fg, size: 22),
                                          ),
                                        ],
                                      ),
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Width over height of the guide box for each mode. A document has no fixed shape.
  double? get _boxAspect => switch (_mode) {
        CameraMode.idCard => 1.586,
        CameraMode.passport => 0.704,
        CameraMode.receipt => 0.42,
        CameraMode.signature => 2.6,
        CameraMode.count => null,
        CameraMode.area => null,
        CameraMode.qr => 1.0,
        CameraMode.document => null,
      };

  /// Every screen with a guide box frosts everything outside it. In Document Auto the box becomes the page outline once a
  /// page is found, and the frost goes away so the page edges stay sharp. Area and Count are hidden.
  bool get _frostsOutsideBox => switch (_mode) {
        CameraMode.area || CameraMode.count => false,
        CameraMode.signature => !_autoCapture,
        CameraMode.document => _liveQuad == null,
        _ => true,
      };

  Size _layerSize = Size.zero;
  EdgeInsets _layerPad = EdgeInsets.zero;

  /// The guide box on the screen, in the same space as the camera picture layer.
  Rect? _boxRect() {
    if (_layerSize.isEmpty) return null;
    final avail = Rect.fromLTRB(44, 120 + _layerPad.top, _layerSize.width - 44, _layerSize.height - 170 - _layerPad.bottom);
    final a = _boxAspect;
    if (a == null) return avail;
    var w = avail.width, h = w / a;
    if (h > avail.height) {
      h = avail.height;
      w = h * a;
    }
    return Rect.fromCenter(center: avail.center, width: w, height: h);
  }

  /// Cuts the photo down to what is inside the guide box, so the box is what is saved. The photo fills the
  /// screen with BoxFit.cover, so the box is mapped back through the same scale.
  Future<void> _cropToBox(String path) async {
    final box = _boxRect();
    if (box == null || _layerSize.isEmpty) return;
    final bytes = await File(path).readAsBytes();
    final out = await compute(_cropBytes, (bytes, box.left, box.top, box.right, box.bottom, _layerSize.width, _layerSize.height));
    if (out != null) await File(path).writeAsBytes(out, flush: true);
  }

  Widget _modeBox(EdgeInsets pad) {
    final a = _boxAspect;
    final box = Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(a == null ? 18 : 14),
        border: Border.all(color: const Color(0xFF7CA3FF).withValues(alpha: 0.7), width: 3),
      ),
    );
    final area = EdgeInsets.fromLTRB(44, 120 + pad.top, 44, 170 + pad.bottom);
    if (a == null) return Padding(padding: area, child: box);
    return Padding(
      padding: area,
      child: Center(child: AspectRatio(aspectRatio: a, child: box)),
    );
  }

  void _showHow() => showHowItWorks(context, _mode);

  String get _hint {
    if (_isQr) return t('camHintQr');
    return switch (_mode) {
      CameraMode.document => _liveQuad == null ? t('camHintDoc') : (_count != null ? t('camHold') : t('camFound')),
      CameraMode.idCard => _expectBack ? t('cardBack') : t('cardFront'),
      CameraMode.passport =>
        _expectBack ? t('passBackHint') : t('camHintPassport'),
      CameraMode.receipt => t('camHintReceipt'),
      CameraMode.signature =>
        !_autoCapture
            ? t('camHintSignature')
            : (_sigBox == null
                  ? t('sigAim')
                  : (_count != null ? t('camHold') : t('sigFound'))),
      CameraMode.count => t('camHintCount'),
      CameraMode.area => t('camHintArea'),
      CameraMode.qr => t('camHintQr'),
    };
  }

  /// The camera picture fills the whole screen. The live document outline and the fixed box sit on top of it.
  List<Widget> _previewLayers(CameraController c, EdgeInsets pad) {
    final size = c.value.previewSize!;
    final portrait = MediaQuery.orientationOf(context) == Orientation.portrait;
    final w = portrait ? size.height : size.width;
    final h = portrait ? size.width : size.height;
    return [
      Positioned.fill(
        key: const Key('cam_live'),
        child: LayoutBuilder(
          builder: (_, box) {
            _layerSize = box.biggest;
            _layerPad = pad;
            return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) => _focusAt(d, box),
            onScaleStart: (_) => _pinchBase = _zoom,
            onScaleUpdate: (d) {
              if (d.pointerCount >= 2) _setZoom(_pinchBase * d.scale);
            },
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 250),
              builder: (_, v, child) => Opacity(opacity: v, child: child),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ClipRect(
                    child: FittedBox(
                      fit: BoxFit.cover,
                      child: SizedBox(
                        width: w,
                        height: h,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            CameraPreview(c),
                            if (_mode == CameraMode.count) IgnorePointer(child: CustomPaint(painter: _LiveDotsPainter(_liveDots))),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (_frostsOutsideBox && _boxRect() != null)
                    IgnorePointer(child: _FrostOutside(hole: _boxRect()!, radius: _boxAspect == null ? 18 : 14, blur: !reducedEffects.value)),
                  if (_grid) const IgnorePointer(child: CustomPaint(painter: _GridPainter())),
                  IgnorePointer(
                    child: _mode == CameraMode.signature && _autoCapture
                        ? (_sigBox != null ? CustomPaint(painter: _SigBoxPainter(_sigBox!)) : const SizedBox.shrink())
                        : _liveQuad != null
                            ? CustomPaint(painter: _LiveQuadPainter(_liveQuad!, const Color(0xFF7CA3FF)))
                            : _modeBox(pad),
                  ),
                ],
              ),
            ),
          );
          },
        ),
      ),
    ];
  }
}

Uint8List? _cropBytes((Uint8List, double, double, double, double, double, double) a) {
  final src = img.decodeImage(a.$1);
  if (src == null) return null;
  final im = img.bakeOrientation(src);
  final lw = a.$6, lh = a.$7;
  final s = math.max(lw / im.width, lh / im.height);
  final ox = (im.width * s - lw) / 2, oy = (im.height * s - lh) / 2;
  final x0 = ((a.$2 + ox) / s).round().clamp(0, im.width - 1);
  final y0 = ((a.$3 + oy) / s).round().clamp(0, im.height - 1);
  final x1 = ((a.$4 + ox) / s).round().clamp(x0 + 1, im.width);
  final y1 = ((a.$5 + oy) / s).round().clamp(y0 + 1, im.height);
  final c = img.copyCrop(im, x: x0, y: y0, width: x1 - x0, height: y1 - y0);
  return Uint8List.fromList(img.encodeJpg(c, quality: 92));
}

List<CountSpot> _countLive((img.Image, bool, double, double, double) a) =>
    countObjects(a.$1, dark: a.$2, sensitivity: a.$3, splitAt: a.$4, smallest: a.$5);

/// Dots on the live picture, one on each counted object.
class _LiveDotsPainter extends CustomPainter {
  const _LiveDotsPainter(this.dots);

  final List<Offset> dots;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width * 0.012;
    final fill = Paint()..color = const Color(0xFFE0453A);
    final ring = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.35;
    for (final d in dots) {
      final o = Offset(d.dx * size.width, d.dy * size.height);
      canvas.drawCircle(o, r, fill);
      canvas.drawCircle(o, r, ring);
    }
  }

  @override
  bool shouldRepaint(_LiveDotsPainter old) => old.dots != dots;
}

/// A plain icon that floats on the camera picture.
class _FloatIcon extends StatelessWidget {
  const _FloatIcon({super.key, required this.icon, required this.color, required this.onTap, this.shadows, this.tooltip});

  final IconData icon;
  final Color color;
  final List<Shadow>? shadows;
  final String? tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip ?? '',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: _GlassChip(circle: true, child: Icon(icon, size: 24, color: color, shadows: shadows)),
      ),
    );
  }
}

/// Frosted-glass chip behind the camera's top icons. Turns the blur off when Reduced effects is on.
/// The glass chip of Flash and Grid, for the hint line, the zoom and quality buttons: blur, light fill, thin white edge.
class _GlassPill extends StatelessWidget {
  const _GlassPill({required this.child, required this.radius, this.width, this.height, this.padding, this.blue = false});

  final Widget child;
  final double radius;
  final double? width, height;
  final EdgeInsetsGeometry? padding;
  final bool blue;

  @override
  Widget build(BuildContext context) {
    final box = Container(
      width: width,
      height: height,
      padding: padding,
      alignment: width != null || height != null ? Alignment.center : null,
      decoration: BoxDecoration(
        color: blue ? const Color(0x802A55D6) : const Color(0x2EFFFFFF),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: blue ? const Color(0x99FFFFFF) : const Color(0x73FFFFFF)),
      ),
      child: child,
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: reducedEffects.value ? box : BackdropFilter(filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14), child: box),
    );
  }
}

class _GlassChip extends StatelessWidget {
  const _GlassChip({required this.child, this.circle = false});

  final Widget child;
  final bool circle;

  @override
  Widget build(BuildContext context) {
    final box = Container(
      width: circle ? 46 : null,
      height: 46,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: const Color(0x2EFFFFFF),
        borderRadius: BorderRadius.circular(23),
        border: Border.all(color: const Color(0x73FFFFFF)),
      ),
      child: child,
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(23),
      child: reducedEffects.value ? box : BackdropFilter(filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14), child: box),
    );
  }
}

/// A mode name as plain text. The chosen one is in the accent colour with a dot under it.
class _ModeLabel extends StatelessWidget {
  const _ModeLabel({
    super.key,
    required this.label,
    required this.selected,
    required this.color,
    required this.accent,
    required this.onTap,
    this.shadows,
  });

  final String label;
  final bool selected;
  final Color color;
  final Color accent;
  final List<Shadow>? shadows;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.5,
                color: selected ? accent : color,
                shadows: shadows,
              ),
            ),
            const SizedBox(height: 4),
            Container(
              width: 5,
              height: 5,
              decoration: BoxDecoration(shape: BoxShape.circle, color: selected ? accent : Colors.transparent),
            ),
          ],
        ),
      ),
    );
  }
}

/// Blur with a light blue tint everywhere outside the guide box. Without the blur (reduced effects) only the tint is drawn.
class _FrostOutside extends StatelessWidget {
  const _FrostOutside({required this.hole, required this.radius, required this.blur});

  final Rect hole;
  final double radius;
  final bool blur;

  @override
  Widget build(BuildContext context) {
    final tint = ColoredBox(color: Color(blur ? 0x382A55D6 : 0x662A55D6), child: const SizedBox.expand());
    return ClipPath(
      clipper: _OutsideClipper(hole, radius),
      child: blur ? BackdropFilter(filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10), child: tint) : tint,
    );
  }
}

class _OutsideClipper extends CustomClipper<Path> {
  const _OutsideClipper(this.hole, this.radius);

  final Rect hole;
  final double radius;

  @override
  Path getClip(Size size) => Path()
    ..fillType = PathFillType.evenOdd
    ..addRect(Offset.zero & size)
    ..addRRect(RRect.fromRectAndRadius(hole, Radius.circular(radius)));

  @override
  bool shouldReclip(_OutsideClipper old) => old.hole != hole || old.radius != radius;
}

/// The green box on the signature found in Auto mode.
class _SigBoxPainter extends CustomPainter {
  const _SigBoxPainter(this.box);

  final Rect box;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Rect.fromLTRB(
      box.left * size.width,
      box.top * size.height,
      box.right * size.width,
      box.bottom * size.height,
    ).inflate(6);
    canvas.drawRRect(
      RRect.fromRectAndRadius(r, const Radius.circular(8)),
      Paint()
        ..color = const Color(0xFF35D07F)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
  }

  @override
  bool shouldRepaint(_SigBoxPainter old) => old.box != box;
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
