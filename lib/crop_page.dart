import 'dart:typed_data';

import 'package:flutter/material.dart';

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

/// Shows the photo with the detected document edges. Touch near a corner or along an
/// edge and drag. A magnifier shows exactly where you are dragging.
class CropPage extends StatefulWidget {
  const CropPage({super.key, required this.image, this.index = 1, this.total = 1});

  final Uint8List image;
  final int index, total;

  @override
  State<CropPage> createState() => _CropPageState();
}

class _CropPageState extends State<CropPage> {
  Quad _quad = Quad.full;
  double _aspect = 1; // width / height of the photo
  bool _detecting = true;
  String _note = '';

  // What is being dragged: 0-3 a corner (tl, tr, br, bl), 4-7 an edge (top, right, bottom, left).
  int? _active;
  Offset? _touch;

  static const _margin = 40.0; // space round the photo so edges are easy to reach

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final im = await decodeImageFromList(widget.image);
    _aspect = im.width / im.height;
    await _auto();
  }

  Future<void> _auto() async {
    setState(() {
      _detecting = true;
      _note = '';
    });
    final q = await detectQuad(widget.image);
    if (!mounted) return;
    setState(() {
      _quad = q ?? Quad.full;
      _note = q == null ? 'No clear edges found. Drag the corners or edges yourself.' : '';
      _detecting = false;
    });
  }

  void _done({bool autoForRest = false}) =>
      Navigator.pop(context, CropDecision(_quad.isFull ? null : _quad, autoForRest: autoForRest));

  double _segDist(Offset p, Offset a, Offset b) {
    final ab = b - a;
    final t = ab.distanceSquared == 0 ? 0.0 : ((p - a).dx * ab.dx + (p - a).dy * ab.dy) / ab.distanceSquared;
    return (p - (a + ab * t.clamp(0.0, 1.0))).distance;
  }

  /// A corner if the finger is near one, else an edge if it is near the line, else the closest corner.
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
    (double, double) mv((double, double) p) => ((p.$1 + dx).clamp(0.0, 1.0), (p.$2 + dy).clamp(0.0, 1.0));
    var q = _quad;
    if (handle < 4) {
      q = q.withPoint(handle, mv(q.points[handle]));
    } else {
      final a = handle - 4, b = (a + 1) % 4; // the two corners of that edge
      q = q.withPoint(a, mv(q.points[a])).withPoint(b, mv(q.points[b]));
    }
    _quad = q;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      // Back goes to the previous photo; on the first photo it keeps all photos uncropped.
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, const CropDecision(null, back: true));
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.total > 1 ? '${t('crop')} ${widget.index}/${widget.total}' : t('crop')),
          actions: [
            TextButton(onPressed: _detecting ? null : _done, child: Text(t('crop'))),
          ],
        ),
        body: Column(children: [
          if (_detecting) const LinearProgressIndicator(),
          if (_note.isNotEmpty) Padding(padding: const EdgeInsets.all(8), child: Text(_note)),
          Expanded(
            child: LayoutBuilder(builder: (_, box) {
              final availW = box.maxWidth - 2 * _margin, availH = box.maxHeight - 2 * _margin;
              var w = availW, h = w / _aspect;
              if (h > availH) {
                h = availH;
                w = h * _aspect;
              }
              final ox = (box.maxWidth - w) / 2, oy = (box.maxHeight - h) / 2;
              Offset screen((double, double) p) => Offset(ox + p.$1 * w, oy + p.$2 * h);
              final corners = [for (final p in _quad.points) screen(p)];
              // Touches are read straight from the finger, so a drag starts at once.
              return Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: (e) => setState(() {
                  _active = _pick(e.localPosition, corners);
                  _touch = e.localPosition;
                }),
                onPointerMove: (e) {
                  final a = _active;
                  if (a == null) return;
                  setState(() {
                    _move(a, e.delta.dx / w, e.delta.dy / h);
                    _touch = e.localPosition;
                  });
                },
                onPointerUp: (_) => setState(() => _active = null),
                onPointerCancel: (_) => setState(() => _active = null),
                child: Stack(clipBehavior: Clip.none, children: [
                  Positioned(
                      left: ox,
                      top: oy,
                      width: w,
                      height: h,
                      child: Image.memory(widget.image, fit: BoxFit.fill, gaplessPlayback: true)),
                  Positioned.fill(child: CustomPaint(painter: _QuadPainter(corners, Rect.fromLTWH(ox, oy, w, h), _active))),
                  if (_active != null && _touch != null) _loupe(box.biggest),
                ]),
              );
            }),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
            child: Wrap(alignment: WrapAlignment.center, spacing: 8, children: [
              OutlinedButton.icon(
                  onPressed: _detecting ? null : _auto,
                  icon: const Icon(Icons.auto_fix_high),
                  label: Text(t('auto'))),
              OutlinedButton.icon(
                  onPressed: () => setState(() => _quad = Quad.full),
                  icon: const Icon(Icons.crop_free),
                  label: Text(t('wholePhoto'))),
              if (widget.total > 1 && widget.index < widget.total)
                OutlinedButton.icon(
                    onPressed: _detecting ? null : () => _done(autoForRest: true),
                    icon: const Icon(Icons.done_all),
                    label: Text(t('autoCropRest'))),
            ]),
          ),
        ]),
      ),
    );
  }

  /// A magnifier above the finger that shows the spot being dragged, enlarged.
  Widget _loupe(Size area) {
    const d = 130.0;
    final t = _touch!;
    // Fixed in a top corner, on the side away from the finger.
    final right = t.dx < area.width / 2 || t.dy > d + 40;
    final cx = right ? area.width - d / 2 - 8 : d / 2 + 8, cy = d / 2 + 8;
    return Positioned(
      left: cx - d / 2,
      top: cy - d / 2,
      child: IgnorePointer(
        child: RawMagnifier(
          size: const Size(d, d),
          magnificationScale: 2.5,
          // The magnifier looks at the finger, not at its own spot.
          focalPointOffset: Offset(t.dx - cx, t.dy - cy),
          decoration: MagnifierDecoration(
            shape: const CircleBorder(side: BorderSide(color: Colors.indigoAccent, width: 3)),
            shadows: const [BoxShadow(blurRadius: 8, color: Colors.black38)],
          ),
        ),
      ),
    );
  }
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
    canvas.drawPath(outside, Paint()..color = Colors.black.withValues(alpha: 0.5));
    canvas.drawPath(
        path,
        Paint()
          ..color = Colors.indigoAccent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3);
    final fill = Paint()..color = Colors.white;
    final ring = Paint()
      ..color = Colors.indigo
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    // Edge handles: small bars in the middle of each side.
    for (var i = 0; i < 4; i++) {
      final m = (c[i] + c[(i + 1) % 4]) / 2;
      final r = Rect.fromCenter(center: m, width: i.isEven ? 34 : 14, height: i.isEven ? 14 : 34);
      final rr = RRect.fromRectAndRadius(r, const Radius.circular(7));
      canvas.drawRRect(rr, fill);
      canvas.drawRRect(rr, ring..strokeWidth = active == 4 + i ? 5 : 3);
    }
    for (var i = 0; i < 4; i++) {
      final r = active == i ? 17.0 : 13.0;
      canvas.drawCircle(c[i], r, fill);
      canvas.drawCircle(c[i], r, ring..strokeWidth = active == i ? 5 : 3);
    }
  }

  @override
  bool shouldRepaint(covariant _QuadPainter old) => true;
}
