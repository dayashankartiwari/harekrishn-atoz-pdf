import 'dart:typed_data';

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

const editorGraphiteCanvas = Color(0xFF161920);
const _editorAccent = Color(0xFF86B5FF);

/// Reusable opaque graphite crop view used inside [ImportSessionPage] and [CropPage].
class CropView extends StatefulWidget {
  const CropView({
    super.key,
    required this.image,
    this.index = 1,
    this.total = 1,
    this.initialQuad,
    this.busy = false,
    required this.onBack,
    required this.onConfirm,
    this.onAutoForRest,
    this.onRotateImage,
  });

  final Uint8List image;
  final int index;
  final int total;
  final Quad? initialQuad;
  final bool busy;
  final VoidCallback onBack;
  final ValueChanged<Quad?> onConfirm;
  final ValueChanged<Quad?>? onAutoForRest;
  final Future<Uint8List> Function(Uint8List current)? onRotateImage;

  @override
  State<CropView> createState() => _CropViewState();
}

class _CropViewState extends State<CropView> {
  late Uint8List _image = widget.image;
  Quad _quad = Quad.full;
  double _aspect = 1;
  bool _detecting = true;
  String _note = '';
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
    if (!identical(oldWidget.image, widget.image) || oldWidget.index != widget.index) {
      _image = widget.image;
      _active = null;
      _touch = null;
      _init();
    }
  }

  Future<void> _init() async {
    final token = ++_gen;
    final im = await decodeImageFromList(_image);
    if (!mounted || token != _gen) return;
    _aspect = im.width / im.height;
    if (widget.initialQuad != null) {
      setState(() {
        _quad = widget.initialQuad!;
        _note = '';
        _detecting = false;
      });
      return;
    }
    await _auto();
  }

  Future<void> _auto() async {
    final token = ++_gen;
    setState(() {
      _detecting = true;
      _note = '';
    });
    final q = await detectQuad(_image);
    if (!mounted || token != _gen) return;
    setState(() {
      _quad = q ?? Quad.full;
      _note = q == null ? t('cropNoEdgesHint') : '';
      _detecting = false;
    });
  }

  Future<void> _rotate() async {
    if (_detecting || widget.busy) return;
    final rot = widget.onRotateImage != null
        ? await widget.onRotateImage!(_image)
        : await rotate90(_image);
    if (!mounted) return;
    _image = rot;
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
    final disabled = _detecting || widget.busy;
    final hasNext = widget.total > 1 && widget.index < widget.total;
    final titleText = widget.total > 1
        ? '${t('crop')} · ${widget.index} ${t('ofWord')} ${widget.total}'
        : t('crop');

    return Scaffold(
      backgroundColor: editorGraphiteCanvas,
      appBar: AppBar(
        backgroundColor: editorGraphiteCanvas,
        foregroundColor: const Color(0xFFF4F6FA),
        leading: IconButton(
          tooltip: t('cancel'),
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: widget.busy ? null : widget.onBack,
        ),
        title: Text(
          titleText,
          style: const TextStyle(color: Color(0xFFF4F6FA), fontSize: 18, fontWeight: FontWeight.w600),
        ),
        actions: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 12),
            child: FilledButton(
              onPressed: disabled ? null : () => widget.onConfirm(_quad.isFull ? null : _quad),
              style: FilledButton.styleFrom(
                backgroundColor: _editorAccent,
                foregroundColor: const Color(0xFF0A1424),
                minimumSize: const Size(72, 38),
                padding: const EdgeInsets.symmetric(horizontal: 16),
              ),
              child: Text(hasNext ? t('next') : t('done')),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          if (_detecting || widget.busy)
            const LinearProgressIndicator(
              minHeight: 2,
              backgroundColor: Color(0xFF232A36),
              valueColor: AlwaysStoppedAnimation(_editorAccent),
            ),
          if (_note.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Text(
                _note,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Color(0xFFB6C0CE), fontSize: 13),
              ),
            ),
          Expanded(
            child: LayoutBuilder(
              builder: (_, box) {
                final availW = box.maxWidth - 2 * _margin;
                final availH = box.maxHeight - 2 * _margin;
                var w = availW, h = w / _aspect;
                if (h > availH) {
                  h = availH;
                  w = h * _aspect;
                }
                final ox = (box.maxWidth - w) / 2;
                final oy = (box.maxHeight - h) / 2;
                Offset screen((double, double) p) => Offset(ox + p.$1 * w, oy + p.$2 * h);
                final corners = [for (final p in _quad.points) screen(p)];

                return Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: disabled
                      ? null
                      : (e) => setState(() {
                            _active = _pick(e.localPosition, corners);
                            _touch = e.localPosition;
                          }),
                  onPointerMove: disabled
                      ? null
                      : (e) {
                          final a = _active;
                          if (a == null) return;
                          setState(() {
                            _move(a, e.delta.dx / w, e.delta.dy / h);
                            _touch = e.localPosition;
                          });
                        },
                  onPointerUp: (_) => setState(() => _active = null),
                  onPointerCancel: (_) => setState(() => _active = null),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned(
                        left: ox,
                        top: oy,
                        width: w,
                        height: h,
                        child: Image.memory(_image, fit: BoxFit.fill, gaplessPlayback: true),
                      ),
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _QuadPainter(corners, Rect.fromLTWH(ox, oy, w, h), _active),
                        ),
                      ),
                      if (_active != null && _touch != null) _loupe(box.biggest),
                    ],
                  ),
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Container(
              color: const Color(0xFF19212D),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: _CropActionBtn(
                      icon: Icons.auto_fix_high_outlined,
                      label: t('detectEdges'),
                      onTap: disabled ? null : _auto,
                    ),
                  ),
                  Expanded(
                    child: _CropActionBtn(
                      icon: Icons.crop_free_rounded,
                      label: t('wholePhoto'),
                      onTap: disabled
                          ? null
                          : () => setState(() {
                                _quad = Quad.full;
                                _note = '';
                              }),
                    ),
                  ),
                  Expanded(
                    child: _CropActionBtn(
                      icon: Icons.rotate_right_rounded,
                      label: t('rotateShort'),
                      onTap: disabled ? null : _rotate,
                    ),
                  ),
                  if (hasNext && widget.onAutoForRest != null)
                    Expanded(
                      child: _CropActionBtn(
                        icon: Icons.done_all_rounded,
                        label: t('autoCropRest'),
                        onTap: disabled ? null : () => widget.onAutoForRest!(_quad.isFull ? null : _quad),
                      ),
                    ),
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
            shape: CircleBorder(side: BorderSide(color: _editorAccent, width: 2.5)),
            shadows: [BoxShadow(blurRadius: 10, color: Colors.black54)],
          ),
        ),
      ),
    );
  }
}

class _CropActionBtn extends StatelessWidget {
  const _CropActionBtn({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = onTap == null ? const Color(0xFF5A6577) : const Color(0xFFF4F6FA);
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
                style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w500),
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
  const CropPage({super.key, required this.image, this.index = 1, this.total = 1});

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
          onBack: () => Navigator.pop(context, const CropDecision(null, back: true)),
          onConfirm: (q) => Navigator.pop(context, CropDecision(q)),
          onAutoForRest: (q) => Navigator.pop(context, CropDecision(q, autoForRest: true)),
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
    final outside = Path.combine(PathOperation.difference, Path()..addRect(image), path);
    canvas.drawPath(outside, Paint()..color = Colors.black.withValues(alpha: 0.56));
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
      final r = Rect.fromCenter(center: m, width: i.isEven ? 30 : 12, height: i.isEven ? 12 : 30);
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
