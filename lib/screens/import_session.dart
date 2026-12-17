import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../crop_page.dart';
import '../doc_detect.dart';
import '../edit_page.dart';
import '../imaging.dart';
import '../l10n.dart';
import '../store.dart';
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
  })  : id = id ?? 'draft_${++_nextDraftPageId}',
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
            PageOverlay(o.png, o.fx, o.fy, o.fw, o.aspect, mask: o.mask, watermark: o.watermark),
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
    this.folder = '',
    this.cleanLook = false,
    this.skipCrop = false,
    this.openReview = true,
    this.returnPreparedOnly = false,
  });

  final Future<List<Uint8List>> Function()? loadImages;
  final Future<List<String>> Function()? loadPaths;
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
  final List<String?> _paths = [];
  final List<String?> _titles = [];
  final List<Uint8List?> _rawImages = [];
  final List<Uint8List?> _previews = [];
  final List<Quad?> _chosenQuads = [];
  final List<int> _turns = [];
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
    super.dispose();
  }

  Future<void> _startPicking() async {
    try {
      if (widget.loadPaths != null) {
        final paths = await widget.loadPaths!();
        if (_disposed || !mounted) return;
        if (paths.isEmpty) {
          Navigator.pop(context);
          return;
        }
        _paths
          ..clear()
          ..addAll(paths);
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
        _paths
          ..clear()
          ..addAll(List<String?>.filled(imgs.length, null));
        _titles
          ..clear()
          ..addAll([for (var i = 0; i < imgs.length; i++) '${t('page')} ${i + 1}']);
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

        await _ensurePreview(0);
        if (_disposed || !mounted) return;
        _warmRemainingPreviews();
      } else {
        Navigator.pop(context);
        return;
      }

      if (widget.skipCrop) {
        await _handoffToFiltersOrReview(initialIndex: 0, goToReviewDirect: true);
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
      _chosenQuads[_cropIndex] = quad;
      // Next opens Filters immediately on the current page (never loops through N crops).
      await _handoffToFiltersOrReview(initialIndex: _cropIndex, goToReviewDirect: false);
    } finally {
      _busyAction = false;
    }
  }

  Future<void> _switchCropPage(int target) async {
    if (_busyAction || _disposed || target < 0 || target >= _previews.length) return;
    await _ensurePreview(target);
    if (_disposed || !mounted) return;
    setState(() => _cropIndex = target);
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
      final prepared = <PreparedEditorPage>[];
      const filter = PageFilter.original;

      for (var i = 0; i < total; i++) {
        if (_disposed || !mounted) return;
        setState(() => _prepCurrent = i + 1);
        await _ensurePreview(i);
        var preview = _previews[i]!;
        final q = _chosenQuads[i];
        if (q != null && !q.isFull) {
          preview = await cropToQuad(preview, q);
        }
        final im = await decodeImageFromList(preview);
        final aspect = im.height / im.width;
        im.dispose();

        prepared.add(PreparedEditorPage(
          title: _titles[i],
          sourcePath: _paths[i],
          base: _rawImages[i] ?? Uint8List(0),
          preview: preview,
          shown: preview,
          aspect: aspect,
          filter: filter,
          cropQuad: q,
          turns: _turns[i],
        ));
      }

      if (_disposed || !mounted) return;

      if (widget.returnPreparedOnly) {
        Navigator.pop(context, prepared);
        return;
      }

      final useReviewDirect = goToReviewDirect && widget.openReview && prepared.length > 1;
      await Navigator.pushReplacement(
        context,
        PageRouteBuilder<ScanDoc?>(
          opaque: true,
          transitionDuration: const Duration(milliseconds: 140),
          reverseTransitionDuration: const Duration(milliseconds: 140),
          pageBuilder: (_, _, _) => useReviewDirect
              ? MultiPageReviewScreen(
                  initialPages: prepared,
                  folder: widget.folder,
                )
              : EditPage(
                  preloaded: prepared,
                  initialIndex: initialIndex,
                  folder: widget.folder,
                  cleanLook: false,
                  filtersLanding: true,
                  proceedToReviewOnDone: prepared.length > 1 || widget.openReview,
                ),
          transitionsBuilder: (_, anim, _, child) => FadeTransition(opacity: anim, child: child),
        ),
      );
    } catch (e) {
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
      child: ColoredBox(
        color: editorGraphiteCanvas,
        child: switch (_phase) {
          _SessionPhase.picking => const Scaffold(
              backgroundColor: editorGraphiteCanvas,
              body: Center(
                child: CircularProgressIndicator(color: Color(0xFF86B5FF)),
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
              backgroundColor: editorGraphiteCanvas,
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
                              .replaceAll('{current}', '$_prepCurrent')
                              .replaceAll('{total}', '$_prepTotal'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Color(0xFFF4F6FA),
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 16),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: _prepTotal > 0 ? _prepCurrent / _prepTotal : null,
                            minHeight: 5,
                            backgroundColor: const Color(0xFF232A36),
                            valueColor: const AlwaysStoppedAnimation(Color(0xFF86B5FF)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          _SessionPhase.error => Scaffold(
              backgroundColor: editorGraphiteCanvas,
              body: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.error_outline_rounded, size: 44, color: Color(0xFFFF9299)),
                      const SizedBox(height: 12),
                      Text(
                        _errorMsg ?? t('couldNotFinish'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Color(0xFFF4F6FA), fontSize: 15),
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
      ),
    );
  }
}
