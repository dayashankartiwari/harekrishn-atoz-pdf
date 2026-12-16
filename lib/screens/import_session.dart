import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../crop_page.dart';
import '../doc_detect.dart';
import '../edit_page.dart';
import '../imaging.dart';
import '../l10n.dart';
import '../store.dart';

/// Holds a pre-rendered page ready for instant display in [EditPage].
class PreparedEditorPage {
  PreparedEditorPage({
    required this.base,
    required this.preview,
    required this.shown,
    required this.aspect,
    required this.filter,
  });

  final Uint8List base;
  final Uint8List preview;
  final Uint8List shown;
  final double aspect;
  final PageFilter filter;
}

enum _SessionPhase { picking, cropping, processing, error }

/// Opaque full-screen session covering import/capture -> crop -> processing -> editor.
/// Guarantees Home, dock, or an empty editor never appear between steps.
class ImportSessionPage extends StatefulWidget {
  const ImportSessionPage({
    super.key,
    required this.loadImages,
    this.folder = '',
    this.cleanLook = false,
    this.skipCrop = false,
    this.returnPreparedOnly = false,
  });

  final Future<List<Uint8List>> Function() loadImages;
  final String folder;
  final bool cleanLook;
  final bool skipCrop;
  final bool returnPreparedOnly;

  @override
  State<ImportSessionPage> createState() => _ImportSessionPageState();
}

class _ImportSessionPageState extends State<ImportSessionPage> {
  _SessionPhase _phase = _SessionPhase.picking;
  List<Uint8List> _rawImages = [];
  final List<Quad?> _chosenQuads = [];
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
      final imgs = await widget.loadImages();
      if (_disposed || !mounted) return;
      if (imgs.isEmpty) {
        Navigator.pop(context);
        return;
      }
      _rawImages = List<Uint8List>.of(imgs);
      _chosenQuads
        ..clear()
        ..addAll(List<Quad?>.filled(imgs.length, null));
      if (widget.skipCrop) {
        await _processAndHandoff(autoCropRemainingFrom: null);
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

  Future<void> _onConfirmCrop(Quad? quad, {bool autoForRest = false}) async {
    if (_busyAction || _disposed) return;
    _busyAction = true;
    try {
      _chosenQuads[_cropIndex] = quad;
      if (!autoForRest && _cropIndex + 1 < _rawImages.length) {
        setState(() => _cropIndex++);
        return;
      }
      await _processAndHandoff(
        autoCropRemainingFrom: autoForRest ? _cropIndex + 1 : null,
      );
    } finally {
      _busyAction = false;
    }
  }

  void _onBackFromCrop() {
    if (_busyAction || _disposed) return;
    if (_cropIndex > 0) {
      setState(() => _cropIndex--);
    } else {
      Navigator.pop(context);
    }
  }

  Future<void> _processAndHandoff({int? autoCropRemainingFrom}) async {
    if (_disposed || !mounted) return;
    final total = _rawImages.length;
    setState(() {
      _phase = _SessionPhase.processing;
      _prepCurrent = 0;
      _prepTotal = total;
      _errorMsg = null;
    });

    try {
      final prepared = <PreparedEditorPage>[];
      final filter = widget.cleanLook ? PageFilter.clean : PageFilter.original;

      for (var i = 0; i < total; i++) {
        if (_disposed || !mounted) return;
        setState(() => _prepCurrent = i + 1);

        Uint8List base = _rawImages[i];
        Quad? q = _chosenQuads[i];
        if (autoCropRemainingFrom != null && i >= autoCropRemainingFrom) {
          q = await detectQuad(base);
        }
        if (q != null && !q.isFull) {
          base = await cropToQuad(base, q);
        }
        final preview = await makePreview(base);
        final shown = await applyFilter(preview, filter);
        final im = await decodeImageFromList(shown);
        final aspect = im.height / im.width;
        im.dispose();

        prepared.add(PreparedEditorPage(
          base: base,
          preview: preview,
          shown: shown,
          aspect: aspect,
          filter: filter,
        ));
      }

      if (_disposed || !mounted) return;

      if (widget.returnPreparedOnly) {
        Navigator.pop(context, prepared);
        return;
      }

      await Navigator.pushReplacement(
        context,
        PageRouteBuilder<ScanDoc?>(
          opaque: true,
          transitionDuration: const Duration(milliseconds: 140),
          reverseTransitionDuration: const Duration(milliseconds: 140),
          pageBuilder: (_, _, _) => EditPage(
            preloaded: prepared,
            folder: widget.folder,
            cleanLook: widget.cleanLook,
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
        if (_phase == _SessionPhase.cropping) {
          _onBackFromCrop();
        } else if (_phase != _SessionPhase.processing) {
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
              image: _rawImages[_cropIndex],
              index: _cropIndex + 1,
              total: _rawImages.length,
              initialQuad: _chosenQuads[_cropIndex],
              busy: _busyAction,
              onBack: _onBackFromCrop,
              onConfirm: (q) => _onConfirmCrop(q),
              onAutoForRest: (q) => _onConfirmCrop(q, autoForRest: true),
              onRotateImage: (current) async {
                final rotated = await rotate90(current);
                _rawImages[_cropIndex] = rotated;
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
                            onPressed: _rawImages.isNotEmpty
                                ? () => _processAndHandoff()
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
