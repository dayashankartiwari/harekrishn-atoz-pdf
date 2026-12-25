import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../crop_page.dart';
import '../doc_detect.dart';
import '../edit_page.dart';
import '../imaging.dart';
import '../l10n.dart';
import '../ocr.dart' show OcrTelemetry;
import '../onboarding.dart' show freshLook;
import '../pickers.dart' show PickedImportBatch;
import '../smart_prepare.dart';
import '../smart_scan.dart';
import '../store.dart';
import '../design/tokens.dart';
import 'multi_page_review.dart';

int _nextDraftPageId = 0;

/// Holds a pre-rendered page with reversible crop/rotation/filter metadata
/// for instant display in [EditPage] and [MultiPageReviewScreen].
class PreparedEditorPage {
  PreparedEditorPage({
    String? id,
    this.title,
    this.sourcePath,
    required this.base,
    required this.preview,
    required this.shown,
    required this.aspect,
    required this.filter,
    this.cropQuad,
    this.brightness = 0.0,
    this.contrast = 1.0,
    this.turns = 0,
    this.revision = 0,
    List<PageOverlay>? overlays,
  }) : id = id ?? 'draft_${++_nextDraftPageId}',
       overlays = overlays != null ? [...overlays] : <PageOverlay>[];

  final String id;
  final String? title;
  final String? sourcePath;
  final Uint8List base; // raw bytes (or empty if lazy from sourcePath)
  final Uint8List preview;
  final Uint8List shown;
  final double aspect;
  final PageFilter filter;
  final Quad? cropQuad;
  final double brightness;
  final double contrast;
  final int turns;
  final int revision;
  final List<PageOverlay> overlays;

  Future<Uint8List> loadFullSourceBytes() async {
    if (base.isNotEmpty) return base;
    if (sourcePath != null) return File(sourcePath!).readAsBytes();
    return preview;
  }

  PreparedEditorPage copy() => PreparedEditorPage(
    id: id,
    title: title,
    sourcePath: sourcePath,
    base: base,
    preview: preview,
    shown: shown,
    aspect: aspect,
    filter: filter,
    cropQuad: cropQuad,
    brightness: brightness,
    contrast: contrast,
    turns: turns,
    revision: revision,
    overlays: [
      for (final o in overlays)
        PageOverlay(
          o.png,
          o.fx,
          o.fy,
          o.fw,
          o.aspect,
          mask: o.mask,
          watermark: o.watermark,
        ),
    ],
  );
}

enum _SessionPhase { picking, cropping, processing, error }

/// Opaque full-screen session covering import/capture -> Crop -> Filters -> Review.
/// Uses progressive downsampled decoding so the first page opens immediately
/// without waiting for full-resolution normalization of every selected photo.
class ImportSessionPage extends StatefulWidget {
  const ImportSessionPage({
    super.key,
    this.loadImages,
    this.loadPaths,
    this.loadBatchWithContext,
    this.folder = '',
    this.cleanLook = false,
    this.skipCrop = false,
    this.openReview = true,
    this.returnPreparedOnly = false,
  });

  final Future<List<Uint8List>> Function()? loadImages;
  final Future<List<String>> Function()? loadPaths;
  final Future<PickedImportBatch> Function(BuildContext context)?
  loadBatchWithContext;
  final String folder;
  final bool cleanLook;
  final bool skipCrop;
  final bool openReview;
  final bool returnPreparedOnly;

  @override
  State<ImportSessionPage> createState() => _ImportSessionPageState();
}

class _ImportSessionPageState extends State<ImportSessionPage> {
  _SessionPhase _phase = _SessionPhase.picking;
  final List<String> _ids = [];
  final List<String?> _paths = [];
  final List<String?> _titles = [];
  final List<Uint8List?> _rawImages = [];
  final List<Uint8List?> _previews = [];
  final List<Quad?> _chosenQuads = [];
  final List<int> _turns = [];
  final List<PageFilter> _filters = [];
  final List<double> _brightness = [];
  final List<double> _contrast = [];
  final List<bool> _isPdfPage = [];
  Directory? _ownedTempDir;
  int _cropIndex = 0;
  int _prepCurrent = 0;
  int _prepTotal = 0;
  String? _errorMsg;
  bool _disposed = false;
  bool _busyAction = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _startPicking());
  }

  @override
  void dispose() {
    _disposed = true;
    final dir = _ownedTempDir;
    _ownedTempDir = null;
    if (dir != null) {
      dir.delete(recursive: true).catchError((_) => dir);
    }
    super.dispose();
  }

  Future<void> _startPicking() async {
    try {
      if (widget.loadBatchWithContext != null) {
        final batch = await widget.loadBatchWithContext!(context);
        _ownedTempDir = batch.tempDir;
        if (_disposed || !mounted) return;
        if (batch.isEmpty) {
          Navigator.pop(context);
          return;
        }
        final n = batch.paths.length;
        _ids
          ..clear()
          ..addAll([for (var i = 0; i < n; i++) 'draft_${++_nextDraftPageId}']);
        _paths
          ..clear()
          ..addAll(batch.paths);
        _isPdfPage
          ..clear()
          ..addAll(batch.isPdfPage);
        _titles
          ..clear()
          ..addAll([
            for (var i = 0; i < n; i++)
              batch.isPdfPage[i]
                  ? '${t('page')} ${i + 1}'
                  : batch.paths[i]
                        .split('/')
                        .last
                        .replaceFirst(RegExp(r'\.[^.]+$'), ''),
          ]);
        _rawImages
          ..clear()
          ..addAll(List<Uint8List?>.filled(n, null));
        _previews
          ..clear()
          ..addAll(List<Uint8List?>.filled(n, null));
        _chosenQuads
          ..clear()
          ..addAll(List<Quad?>.filled(n, null));
        _turns
          ..clear()
          ..addAll(List<int>.filled(n, 0));
        _filters
          ..clear()
          ..addAll(List<PageFilter>.filled(n, PageFilter.original));
        _brightness
          ..clear()
          ..addAll(List<double>.filled(n, 0.0));
        _contrast
          ..clear()
          ..addAll(List<double>.filled(n, 1.0));

        await _ensurePreview(0);
        if (_disposed || !mounted) return;
        if (!widget.skipCrop) _warmRemainingPreviews();
      } else if (widget.loadPaths != null) {
        final paths = await widget.loadPaths!();
        if (_disposed || !mounted) return;
        if (paths.isEmpty) {
          Navigator.pop(context);
          return;
        }
        _ids
          ..clear()
          ..addAll([
            for (var i = 0; i < paths.length; i++)
              'draft_${++_nextDraftPageId}',
          ]);
        _paths
          ..clear()
          ..addAll(paths);
        _isPdfPage
          ..clear()
          ..addAll(List<bool>.filled(paths.length, false));
        _titles
          ..clear()
          ..addAll([
            for (var i = 0; i < paths.length; i++)
              paths[i].split('/').last.replaceFirst(RegExp(r'\.[^.]+$'), ''),
          ]);
        _rawImages
          ..clear()
          ..addAll(List<Uint8List?>.filled(paths.length, null));
        _previews
          ..clear()
          ..addAll(List<Uint8List?>.filled(paths.length, null));
        _chosenQuads
          ..clear()
          ..addAll(List<Quad?>.filled(paths.length, null));
        _turns
          ..clear()
          ..addAll(List<int>.filled(paths.length, 0));
        _filters
          ..clear()
          ..addAll(List<PageFilter>.filled(paths.length, PageFilter.original));
        _brightness
          ..clear()
          ..addAll(List<double>.filled(paths.length, 0.0));
        _contrast
          ..clear()
          ..addAll(List<double>.filled(paths.length, 1.0));

        // Decode page 0 preview first (~35ms) and show Crop immediately.
        await _ensurePreview(0);
        if (_disposed || !mounted) return;
        // Progressively warm remaining previews in background without blocking UI.
        _warmRemainingPreviews();
      } else if (widget.loadImages != null) {
        final imgs = await widget.loadImages!();
        if (_disposed || !mounted) return;
        if (imgs.isEmpty) {
          Navigator.pop(context);
          return;
        }
        _ids
          ..clear()
          ..addAll([
            for (var i = 0; i < imgs.length; i++) 'draft_${++_nextDraftPageId}',
          ]);
        _paths
          ..clear()
          ..addAll(List<String?>.filled(imgs.length, null));
        _isPdfPage
          ..clear()
          ..addAll(List<bool>.filled(imgs.length, false));
        _titles
          ..clear()
          ..addAll([
            for (var i = 0; i < imgs.length; i++) '${t('page')} ${i + 1}',
          ]);
        _rawImages
          ..clear()
          ..addAll(imgs);
        _previews
          ..clear()
          ..addAll(List<Uint8List?>.filled(imgs.length, null));
        _chosenQuads
          ..clear()
          ..addAll(List<Quad?>.filled(imgs.length, null));
        _turns
          ..clear()
          ..addAll(List<int>.filled(imgs.length, 0));
        _filters
          ..clear()
          ..addAll(List<PageFilter>.filled(imgs.length, PageFilter.original));
        _brightness
          ..clear()
          ..addAll(List<double>.filled(imgs.length, 0.0));
        _contrast
          ..clear()
          ..addAll(List<double>.filled(imgs.length, 1.0));

        await _ensurePreview(0);
        if (_disposed || !mounted) return;
        _warmRemainingPreviews();
      } else {
        Navigator.pop(context);
        return;
      }

      if (widget.skipCrop) {
        await _handoffToFiltersOrReview(
          initialIndex: 0,
          goToReviewDirect: true,
        );
      } else {
        setState(() {
          _cropIndex = 0;
          _phase = _SessionPhase.cropping;
        });
      }
    } catch (e) {
      if (_disposed || !mounted) return;
      setState(() {
        _errorMsg = '$e';
        _phase = _SessionPhase.error;
      });
    }
  }

  Future<void> _ensurePreview(int i) async {
    if (i < 0 || i >= _previews.length || _previews[i] != null) return;
    Uint8List? raw = _rawImages[i];
    if (raw == null && _paths[i] != null) {
      raw = await File(_paths[i]!).readAsBytes();
      _rawImages[i] = raw;
    }
    if (raw == null) return;
    _previews[i] = await makeFastPreview(raw);
  }

  Future<void> _warmRemainingPreviews() async {
    for (var i = 1; i < _previews.length; i++) {
      if (_disposed || !mounted) return;
      await _ensurePreview(i);
    }
  }

  Future<void> _onConfirmCrop(Quad? quad) async {
    if (_busyAction || _disposed) return;
    _busyAction = true;
    try {
      _chosenQuads[_cropIndex] = quad ?? Quad.full;
      if (_cropIndex + 1 < _previews.length) {
        final nextIdx = _cropIndex + 1;
        await _ensurePreview(nextIdx);
        if (_disposed || !mounted) return;
        setState(() => _cropIndex = nextIdx);
        // Preload the following page while the user edits the current one.
        if (nextIdx + 1 < _previews.length) {
          unawaited(_ensurePreview(nextIdx + 1));
        }
        return;
      }
      await _handoffToFiltersOrReview(initialIndex: 0, goToReviewDirect: false);
    } finally {
      _busyAction = false;
    }
  }

  Future<void> _onSkipAllCrop() async {
    if (_busyAction || _disposed) return;
    _busyAction = true;
    try {
      for (var i = 0; i < _chosenQuads.length; i++) {
        _chosenQuads[i] ??= Quad.full;
      }
      await _handoffToFiltersOrReview(
        initialIndex: _cropIndex,
        goToReviewDirect: false,
      );
    } finally {
      _busyAction = false;
    }
  }

  Future<void> _switchCropPage(int target) async {
    if (_busyAction || _disposed || target < 0 || target >= _previews.length)
      return;
    await _ensurePreview(target);
    if (_disposed || !mounted) return;
    setState(() => _cropIndex = target);
    if (target + 1 < _previews.length) {
      unawaited(_ensurePreview(target + 1));
    }
  }

  /// Notes the step being done. If the phone closes the app during it, the next start says where
  /// it stopped (the same note the start-up check uses). Null when the work is finished.
  Future<void> _crumb(String? step) async {
    final prefs = await SharedPreferences.getInstance();
    if (step == null) {
      await prefs.remove('boot_step');
    } else {
      await prefs.setString('boot_step', 'scanning, $step');
    }
  }

  Future<void> _handoffToFiltersOrReview({
    required int initialIndex,
    required bool goToReviewDirect,
  }) async {
    if (_disposed || !mounted) return;
    final total = _previews.length;
    setState(() {
      _phase = _SessionPhase.processing;
      _prepCurrent = 0;
      _prepTotal = total;
      _errorMsg = null;
    });

    try {
      final preparedAt = List<PreparedEditorPage?>.filled(total, null);
      final infoAt = List<SmartInfo?>.filled(total, null);
      final smartDone = <int>{};
      var finished = 0;

      Future<void> prepOne(int i) async {
        if (_disposed || !mounted) return;
        final ocrBefore = OcrTelemetry.invocationCount;
        final pageSw = Stopwatch()..start();
        await _ensurePreview(i);
        var preview = _previews[i]!;
        final q = _chosenQuads[i];
        Uint8List? smartBase;
        double? smartAspect;
        var f = _filters[i];
        final isPdf = i < _isPdfPage.length && _isPdfPage[i];
        if (freshLook.value && !isPdf) {
          try {
            // Smart scan: turn, crop, remove fingers, straighten, inspect and preview in one pass.
            final photo = _rawImages[i] ?? await File(_paths[i]!).readAsBytes();
            await _crumb('page ${i + 1} of $total: cleaning and straightening the page');
            final page = await smartPage(photo, turns: _turns[i] % 4, quad: q);
            smartBase = page.base;
            preview = page.preview;
            smartAspect = page.previewHeight / page.previewWidth;
            final info = page.info;
            infoAt[i] = info;
            smartDone.add(i);
            if (f == PageFilter.original) {
              f = info.kind == DocKind.idCard
                  ? PageFilter.smart
                  : PageFilter.clean;
            }
          } catch (_) {
            // Safe fallback: never block a valid original document from reaching the editor.
            if (q != null && !q.isFull) {
              preview = await cropToQuad(preview, q);
            }
          }
        } else if (q != null && !q.isFull) {
          preview = await cropToQuad(preview, q);
        }
        final b = _brightness[i];
        final c = _contrast[i];
        final shown = await applyFilterAndAdjust(
          preview,
          f,
          brightness: b,
          contrast: c,
        );
        double aspect;
        if (smartAspect != null) {
          // The filter keeps the size, so the preview's own shape is the answer.
          aspect = smartAspect;
        } else {
          final im = await decodeImageFromList(shown);
          try {
            aspect = im.height / im.width;
          } finally {
            im.dispose();
          }
        }
        final baseBytes =
            smartBase ??
            _rawImages[i] ??
            (_paths[i] != null
                ? await File(_paths[i]!).readAsBytes()
                : Uint8List(0));
        // Release session copy once handed off so large multi-page PDFs do not double memory usage.
        if (isPdf) _rawImages[i] = null;

        preparedAt[i] = PreparedEditorPage(
          id: _ids[i],
          title: _titles[i],
          sourcePath: _paths[i],
          base: baseBytes,
          preview: preview,
          shown: shown,
          aspect: aspect,
          filter: f,
          cropQuad: smartBase != null ? null : q,
          brightness: b,
          contrast: c,
          turns: smartBase != null ? 0 : _turns[i],
        );
        pageSw.stop();
        final ocrDelta = OcrTelemetry.invocationCount - ocrBefore;
        finished++;
        if (mounted) setState(() => _prepCurrent = finished);
        debugPrint(
          '[V5.1.1] prep page ${i + 1}/$total (pdf=$isPdf, ocrDelta=$ocrDelta): ${pageSw.elapsedMilliseconds}ms',
        );
      }

      // Two pages at a time: each page's heavy work already runs in its own isolate.
      var next = 0;
      Future<void> worker() async {
        while (next < total) {
          final i = next++;
          await prepOne(i);
        }
      }

      await Future.wait([for (var w = 0; w < 2 && w < total; w++) worker()]);
      final prepared = [for (final p in preparedAt) if (p != null) p];
      final infos = [for (final x in infoAt) if (x != null) x];

      if (_disposed || !mounted) return;

      final warnings = <String>[];
      for (var i = 0; i < infos.length; i++) {
        if (infos[i].blurry) warnings.add('${i + 1}: ${t('blurWarn')}');
        for (var j = 0; j < i; j++) {
          if (hashDistance(infos[i].hash, infos[j].hash) <= duplicateBits) {
            warnings.add('${i + 1}: ${t('dupWarn')}');
            break;
          }
        }
      }
      if (warnings.isNotEmpty) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(warnings.take(3).join('\n')),
              duration: const Duration(seconds: 5),
            ),
          );
      }
      await _crumb(null);
      if (_disposed || !mounted) return;
      final suggested = infos.isNotEmpty ? suggestName(infos.first) : null;
      if (widget.returnPreparedOnly) {
        Navigator.pop(context, prepared);
        return;
      }

      final useReviewDirect =
          goToReviewDirect && widget.openReview && prepared.length > 1;
      if (useReviewDirect) {
        await Navigator.pushReplacement(
          context,
          PageRouteBuilder<ScanDoc?>(
            opaque: true,
            transitionDuration: const Duration(milliseconds: 140),
            reverseTransitionDuration: const Duration(milliseconds: 140),
            pageBuilder: (_, _, _) => MultiPageReviewScreen(
              initialPages: prepared,
              folder: widget.folder,
              initialName: suggested,
            ),
            transitionsBuilder: (_, anim, _, child) =>
                FadeTransition(opacity: anim, child: child),
          ),
        );
        return;
      }

      final res = await Navigator.push<Object?>(
        context,
        PageRouteBuilder<Object?>(
          opaque: true,
          transitionDuration: const Duration(milliseconds: 140),
          reverseTransitionDuration: const Duration(milliseconds: 140),
          pageBuilder: (_, _, _) => EditPage(
            preloaded: prepared,
            initialIndex: initialIndex,
            folder: widget.folder,
            cleanLook: widget.cleanLook,
            initialName: suggested,
            revealScan: smartDone.isNotEmpty,
            filtersLanding: true,
            returnToCropOnBack: !widget.skipCrop,
            proceedToReviewOnDone: prepared.length > 1 || widget.openReview,
          ),
          transitionsBuilder: (_, anim, _, child) =>
              FadeTransition(opacity: anim, child: child),
        ),
      );
      if (_disposed || !mounted) return;
      if (res is List<PreparedEditorPage>) {
        // User tapped Back to Crop: sync filter/rotation/crop edits back and return to CropView.
        for (var i = 0; i < res.length && i < _ids.length; i++) {
          _filters[i] = res[i].filter;
          _brightness[i] = res[i].brightness;
          _contrast[i] = res[i].contrast;
          if (!smartDone.contains(i)) _chosenQuads[i] = res[i].cropQuad;
        }
        setState(() => _phase = _SessionPhase.cropping);
      } else if (ModalRoute.of(context)?.isCurrent == true) {
        Navigator.pop(context, res);
      }
    } catch (e) {
      await _crumb(null);
      if (_disposed || !mounted) return;
      setState(() {
        _errorMsg = '$e';
        _phase = _SessionPhase.error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_phase != _SessionPhase.processing) {
          Navigator.pop(context);
        }
      },
      child: Builder(
        builder: (context) {
          final tk = AppTokens.of(context);
          return ColoredBox(
            color: Colors.transparent,
            child: switch (_phase) {
              _SessionPhase.picking => Scaffold(
                backgroundColor: Colors.transparent,
                body: Center(
                  child: CircularProgressIndicator(color: tk.primary),
                ),
              ),
              _SessionPhase.cropping => CropView(
                image: _previews[_cropIndex]!,
                title: _titles[_cropIndex],
                index: _cropIndex + 1,
                total: _previews.length,
                initialQuad: _chosenQuads[_cropIndex],
                busy: _busyAction,
                onBack: () => Navigator.pop(context),
                onConfirm: _onConfirmCrop,
                onSkipAll: _previews.length > 1 ? _onSkipAllCrop : null,
                onQuadChanged: (q) => _chosenQuads[_cropIndex] = q,
                onPageChanged: _switchCropPage,
                onRename: (name) => setState(() => _titles[_cropIndex] = name),
                onRotateImage: (current, turns) async {
                  final rotated = await rotateTurns(current, turns);
                  _previews[_cropIndex] = rotated;
                  _turns[_cropIndex] = (_turns[_cropIndex] + turns) % 4;
                  _chosenQuads[_cropIndex] = null;
                  return rotated;
                },
              ),
              _SessionPhase.processing => Scaffold(
                backgroundColor: Colors.transparent,
                body: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 320),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            t('preparingPage')
                                .replaceAll('{current}', '${_prepTotal > 0 ? (_prepCurrent + 1).clamp(1, _prepTotal) : 0}')
                                .replaceAll('{total}', '$_prepTotal'),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: tk.textPrimary,
                              fontSize: 16,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 16),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: _prepTotal > 0 && _prepCurrent > 0
                                  ? _prepCurrent / _prepTotal
                                  : null,
                              minHeight: 5,
                              backgroundColor: tk.glassBorder,
                              valueColor: AlwaysStoppedAnimation(tk.primary),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              _SessionPhase.error => Scaffold(
                backgroundColor: Colors.transparent,
                body: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.error_outline_rounded,
                          size: 44,
                          color: tk.destructive,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          _errorMsg ?? t('couldNotFinish'),
                          textAlign: TextAlign.center,
                          style: TextStyle(color: tk.textPrimary, fontSize: 15),
                        ),
                        const SizedBox(height: 20),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            TextButton(
                              onPressed: () => Navigator.pop(context),
                              child: Text(t('cancel')),
                            ),
                            const SizedBox(width: 12),
                            FilledButton(
                              onPressed: _previews.isNotEmpty
                                  ? () => _handoffToFiltersOrReview(
                                      initialIndex: _cropIndex,
                                      goToReviewDirect: false,
                                    )
                                  : _startPicking,
                              child: Text(t('retry')),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            },
          );
        },
      ),
    );
  }
}
