import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'doc_detect.dart';
import 'imaging.dart';
import 'l10n.dart';

/// What the user chose on the crop screen. [quad] null means keep the whole photo.
class CropDecision {
  const CropDecision(this.quad, {this.autoForRest = false, this.back = false});

  final bool back;
  final Quad? quad;
  final bool autoForRest;
}

const editorGraphiteCanvas = Color(0xFF0A1330);
const _editorAccent = Color(0xFF9DB2FF);

/// Reusable opaque graphite crop view used inside [ImportSessionPage] and [CropPage].
class CropView extends StatefulWidget {
  const CropView({
    super.key,
    required this.image,
    this.title,
    this.index = 1,
    this.total = 1,
    this.initialQuad,
    this.busy = false,
    this.showNextHint = true,
    required this.onBack,
    required this.onConfirm,
    this.onQuadChanged,
    this.onPageChanged,
    this.onRename,
    this.onAutoForRest,
    this.onSkipAll,
    this.onRotateImage,
  });

  final Uint8List image;
  final String? title;
  final int index;
  final int total;
  final Quad? initialQuad;
  final bool busy;
  final bool showNextHint;
  final VoidCallback onBack;
  final ValueChanged<Quad?> onConfirm;
  final ValueChanged<Quad?>? onQuadChanged;
  final ValueChanged<int>? onPageChanged;
  final ValueChanged<String>? onRename;
  final ValueChanged<Quad?>? onAutoForRest;
  final VoidCallback? onSkipAll;
  final Future<Uint8List> Function(Uint8List current, int turns)? onRotateImage;

  @override
  State<CropView> createState() => _CropViewState();
}

class _CropViewState extends State<CropView> {
  late Uint8List _image = widget.image;
  Quad _quad = Quad.full;
  double _aspect = 1;
  bool _ready = false;
  String? _loadError;
  ui.Image? _decodedImg;
  bool _detecting = false;
  bool _userEdited = false;
  int? _active;
  Offset? _touch;
  int _gen = 0;

  static const _margin = 36.0;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void didUpdateWidget(covariant CropView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.image, widget.image) ||
        oldWidget.index != widget.index) {
      _image = widget.image;
      _active = null;
      _touch = null;
      _userEdited = false;
      _ready = false;
      _init();
    }
  }

  @override
  void dispose() {
    _decodedImg?.dispose();
    _decodedImg = null;
    super.dispose();
  }

  Future<void> _init() async {
    final token = ++_gen;
    try {
      final im = await decodeImageFromList(_image);
      if (!mounted || token != _gen) {
        im.dispose();
        return;
      }
      final prev = _decodedImg;
      setState(() {
        _decodedImg = im;
        _aspect = im.width / im.height;
        _ready = true;
        _loadError = null;
      });
      prev?.dispose();
    } catch (e) {
      if (mounted && token == _gen) {
        setState(() {
          _ready = false;
          _loadError = '$e';
        });
      }
      return;
    }
    if (widget.initialQuad != null) {
      setState(() {
        _quad = widget.initialQuad!;
        _detecting = false;
      });
      return;
    }
    await _auto();
  }

  Future<void> _auto() async {
    final token = ++_gen;
    setState(() => _detecting = true);
    final q = await detectQuad(_image);
    if (!mounted || token != _gen || _userEdited) {
      if (mounted && token == _gen) setState(() => _detecting = false);
      return;
    }
    setState(() {
      _quad = q ?? Quad.full;
      _detecting = false;
    });
    widget.onQuadChanged?.call(_quad);
  }

  Future<void> _rotate(int turns) async {
    if (!_ready || widget.busy) return;
    final rot = widget.onRotateImage != null
        ? await widget.onRotateImage!(_image, turns)
        : await rotateTurns(_image, turns);
    if (!mounted) return;
    _image = rot;
    _userEdited = false;
    await _init();
  }

  double _segDist(Offset p, Offset a, Offset b) {
    final ab = b - a;
    final t = ab.distanceSquared == 0
        ? 0.0
        : ((p - a).dx * ab.dx + (p - a).dy * ab.dy) / ab.distanceSquared;
    return (p - (a + ab * t.clamp(0.0, 1.0))).distance;
  }

  int? _pick(Offset p, List<Offset> c) {
    var best = 0, bestD = double.infinity;
    for (var i = 0; i < 4; i++) {
      final d = (p - c[i]).distance;
      if (d < bestD) {
        bestD = d;
        best = i;
      }
    }
    if (bestD < 60) return best;
    var edge = 0, edgeD = double.infinity;
    for (var i = 0; i < 4; i++) {
      final d = _segDist(p, c[i], c[(i + 1) % 4]);
      if (d < edgeD) {
        edgeD = d;
        edge = i;
      }
    }
    if (edgeD < 44) return 4 + edge;
    return bestD < 110 ? best : null;
  }

  void _move(int handle, double dx, double dy) {
    (double, double) mv((double, double) p) =>
        ((p.$1 + dx).clamp(0.0, 1.0), (p.$2 + dy).clamp(0.0, 1.0));
    var q = _quad;
    if (handle < 4) {
      q = q.withPoint(handle, mv(q.points[handle]));
    } else {
      final a = handle - 4, b = (a + 1) % 4;
      q = q.withPoint(a, mv(q.points[a])).withPoint(b, mv(q.points[b]));
    }
    _quad = q;
  }

  @override
  Widget build(BuildContext context) {
    final disabled = !_ready || widget.busy;
    final cropHeader = widget.total > 1
        ? '${t('crop')} · ${widget.index} ${t('ofWord')} ${widget.total}'
        : t('crop');

    return Scaffold(
      backgroundColor: editorGraphiteCanvas,
      appBar: AppBar(
        backgroundColor: editorGraphiteCanvas,
        foregroundColor: const Color(0xFFF3F5FF),
        centerTitle: true,
        leading: IconButton(
          tooltip: t('cancel'),
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: widget.busy ? null : widget.onBack,
        ),
        title: Text(
          cropHeader,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Color(0xFFF3F5FF),
            fontSize: 17,
            fontWeight: FontWeight.w600,
          ),
        ),
        actions: [
          if (widget.onSkipAll != null && widget.total > 1)
            TextButton(
              onPressed: widget.busy ? null : widget.onSkipAll,
              child: Text(
                t('skipAll'),
                style: const TextStyle(
                  color: _editorAccent,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          if (_detecting || widget.busy)
            const LinearProgressIndicator(
              minHeight: 2,
              backgroundColor: Color(0xFF1B2A5E),
              valueColor: AlwaysStoppedAnimation(_editorAccent),
            ),
          Expanded(
            child: _loadError != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _loadError!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Color(0xFFA0ABBE)),
                          ),
                          const SizedBox(height: 12),
                          FilledButton(
                            onPressed: _init,
                            child: Text(t('retry')),
                          ),
                        ],
                      ),
                    ),
                  )
                : !_ready || _decodedImg == null
                ? const Center(
                    child: CircularProgressIndicator(color: _editorAccent),
                  )
                : LayoutBuilder(
                    builder: (_, box) {
                      final availW = box.maxWidth - 2 * _margin;
                      final availH = box.maxHeight - 2 * _margin - 20;
                      var w = availW, h = w / _aspect;
                      if (h > availH) {
                        h = availH;
                        w = h * _aspect;
                      }
                      final ox = (box.maxWidth - w) / 2;
                      final oy = (box.maxHeight - h - 20) / 2;
                      Offset screen((double, double) p) =>
                          Offset(ox + p.$1 * w, oy + p.$2 * h);
                      final corners = [for (final p in _quad.points) screen(p)];

                      return GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onHorizontalDragEnd:
                            _active != null ||
                                widget.onPageChanged == null ||
                                widget.total <= 1
                            ? null
                            : (d) {
                                final v = d.primaryVelocity ?? 0;
                                if (v < -300 && widget.index < widget.total) {
                                  widget.onPageChanged!(widget.index);
                                } else if (v > 300 && widget.index > 1) {
                                  widget.onPageChanged!(widget.index - 2);
                                }
                              },
                        child: Listener(
                          behavior: HitTestBehavior.opaque,
                          onPointerDown: disabled
                              ? null
                              : (e) => setState(() {
                                  _active = _pick(e.localPosition, corners);
                                  if (_active != null) _userEdited = true;
                                  _touch = e.localPosition;
                                }),
                          onPointerMove: disabled
                              ? null
                              : (e) {
                                  final a = _active;
                                  if (a == null) return;
                                  setState(() {
                                    _userEdited = true;
                                    _move(a, e.delta.dx / w, e.delta.dy / h);
                                    _touch = e.localPosition;
                                  });
                                },
                          onPointerUp: (_) {
                            setState(() => _active = null);
                            widget.onQuadChanged?.call(_quad);
                          },
                          onPointerCancel: (_) {
                            setState(() => _active = null);
                            widget.onQuadChanged?.call(_quad);
                          },
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Positioned(
                                left: ox,
                                top: oy,
                                width: w,
                                height: h,
                                child: RawImage(
                                  image: _decodedImg,
                                  fit: BoxFit.fill,
                                ),
                              ),
                              if (_ready)
                                Positioned.fill(
                                  child: CustomPaint(
                                    painter: _QuadPainter(
                                      corners,
                                      Rect.fromLTWH(ox, oy, w, h),
                                      _active,
                                    ),
                                  ),
                                ),
                              if (_active != null && _touch != null)
                                _loupe(box.biggest),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
          SafeArea(
            top: false,
            child: Container(
              color: const Color(0xFF14204A),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: _CropActionBtn(
                      icon: Icons.rotate_left_rounded,
                      label: t('leftShort'),
                      onTap: disabled ? null : () => _rotate(3),
                    ),
                  ),
                  Expanded(
                    child: _CropActionBtn(
                      icon: Icons.rotate_right_rounded,
                      label: t('rightShort'),
                      onTap: disabled ? null : () => _rotate(1),
                    ),
                  ),
                  Expanded(
                    child: _CropActionBtn(
                      icon: Icons.auto_fix_high_outlined,
                      label: t('autoCrop'),
                      onTap: disabled
                          ? null
                          : () {
                              _userEdited = false;
                              _auto();
                            },
                    ),
                  ),
                  Expanded(
                    child: _CropActionBtn(
                      icon: Icons.crop_free_rounded,
                      label: t('noCrop'),
                      onTap: disabled
                          ? null
                          : () {
                              setState(() {
                                _userEdited = true;
                                _quad = Quad.full;
                              });
                              widget.onQuadChanged?.call(Quad.full);
                            },
                    ),
                  ),
                  const SizedBox(width: 6),
                  Tooltip(
                    message: t('done'),
                    child: Semantics(
                      button: true,
                      label: t('done'),
                      child: Material(
                        color: disabled
                            ? const Color(0xFF9DB2FF).withValues(alpha: 0.45)
                            : const Color(0xFF9DB2FF),
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: disabled
                              ? null
                              : () => widget.onConfirm(_quad),
                          child: const SizedBox(
                            width: 48,
                            height: 48,
                            child: Icon(
                              Icons.check_rounded,
                              color: Color(0xFF0A1330),
                              size: 26,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _loupe(Size area) {
    const d = 124.0;
    final tPos = _touch!;
    final right = tPos.dx < area.width / 2 || tPos.dy > d + 40;
    final cx = right ? area.width - d / 2 - 12 : d / 2 + 12;
    const cy = d / 2 + 12;
    return Positioned(
      left: cx - d / 2,
      top: cy - d / 2,
      child: IgnorePointer(
        child: RawMagnifier(
          size: const Size(d, d),
          magnificationScale: 2.5,
          focalPointOffset: Offset(tPos.dx - cx, tPos.dy - cy),
          decoration: const MagnifierDecoration(
            shape: CircleBorder(
              side: BorderSide(color: _editorAccent, width: 2.5),
            ),
            shadows: [BoxShadow(blurRadius: 10, color: Colors.black54)],
          ),
        ),
      ),
    );
  }
}

class _CropActionBtn extends StatelessWidget {
  const _CropActionBtn({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = onTap == null
        ? const Color(0xFF6B78A8)
        : const Color(0xFFF3F5FF);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 64, minHeight: 48),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 22, color: color),
              const SizedBox(height: 4),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: color,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Standalone route wrapper kept for backward compatibility (e.g. direct crop calls).
class CropPage extends StatelessWidget {
  const CropPage({
    super.key,
    required this.image,
    this.index = 1,
    this.total = 1,
  });

  final Uint8List image;
  final int index;
  final int total;

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) Navigator.pop(context, const CropDecision(null, back: true));
    },
    child: CropView(
      image: image,
      index: index,
      total: total,
      onBack: () =>
          Navigator.pop(context, const CropDecision(null, back: true)),
      onConfirm: (q) => Navigator.pop(context, CropDecision(q)),
      onAutoForRest: (q) =>
          Navigator.pop(context, CropDecision(q, autoForRest: true)),
    ),
  );
}

class _QuadPainter extends CustomPainter {
  _QuadPainter(this.c, this.image, this.active);

  final List<Offset> c;
  final Rect image;
  final int? active;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..addPolygon(c, true);
    final outside = Path.combine(
      PathOperation.difference,
      Path()..addRect(image),
      path,
    );
    canvas.drawPath(
      outside,
      Paint()..color = Colors.black.withValues(alpha: 0.56),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = _editorAccent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
    final fill = Paint()..color = Colors.white;
    final ring = Paint()
      ..color = _editorAccent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;
    for (var i = 0; i < 4; i++) {
      final m = (c[i] + c[(i + 1) % 4]) / 2;
      final r = Rect.fromCenter(
        center: m,
        width: i.isEven ? 30 : 12,
        height: i.isEven ? 12 : 30,
      );
      final rr = RRect.fromRectAndRadius(r, const Radius.circular(6));
      canvas.drawRRect(rr, fill);
      canvas.drawRRect(rr, ring..strokeWidth = active == 4 + i ? 4 : 2.5);
    }
    for (var i = 0; i < 4; i++) {
      final r = active == i ? 15.0 : 11.5;
      canvas.drawCircle(c[i], r, fill);
      canvas.drawCircle(c[i], r, ring..strokeWidth = active == i ? 4 : 2.5);
    }
  }

  @override
  bool shouldRepaint(covariant _QuadPainter old) => true;
}
