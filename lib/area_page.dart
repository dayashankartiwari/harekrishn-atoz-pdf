import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'area_math.dart';
import 'design/n_sheet.dart' show NGradientButton;
import 'l10n.dart';

/// Measures lengths and an area from a photo of a flat surface. A sheet of known size (A4, Letter or a card)
/// lies on the surface. Step 1: drag the four dots onto its corners. Step 2: tap the corners of the thing to measure.
/// It works on every phone, with no depth sensor. The surface and the sheet must be flat and in the same plane.
class AreaPage extends StatefulWidget {
  const AreaPage({super.key, required this.photo});

  final Uint8List photo;

  @override
  State<AreaPage> createState() => _AreaPageState();
}

class _AreaPageState extends State<AreaPage> {
  ui.Image? _im;
  int _step = 0;
  RefObject _ref = refObjects.first;
  bool _turned = false, _imperial = false;
  // Points in 0 to 1 picture units.
  List<Pt> _corners = const [(0.3, 0.3), (0.7, 0.3), (0.7, 0.7), (0.3, 0.7)];
  final List<Pt> _shape = [];
  int? _drag;

  @override
  void initState() {
    super.initState();
    decodeImageFromList(widget.photo).then((i) {
      if (mounted) setState(() => _im = i);
    });
  }

  @override
  void dispose() {
    _im?.dispose();
    super.dispose();
  }

  List<Pt> get _active => _step == 0 ? _corners : _shape;

  FlatMeasure? get _measure {
    final im = _im;
    if (im == null) return null;
    final w = _turned ? _ref.h : _ref.w, h = _turned ? _ref.w : _ref.h;
    final px = _corners.map((p) => (p.$1 * im.width, p.$2 * im.height)).toList();
    return FlatMeasure.fromReference(px, w, h);
  }

  Pt _px(Pt p) => (p.$1 * _im!.width, p.$2 * _im!.height);

  int? _near(Offset at, Size box) {
    int? best;
    var bd = 30.0;
    for (var i = 0; i < _active.length; i++) {
      final d = (Offset(_active[i].$1 * box.width, _active[i].$2 * box.height) - at).distance;
      if (d < bd) {
        bd = d;
        best = i;
      }
    }
    return best;
  }

  void _move(int i, Offset at, Size box) {
    final p = (at.dx.clamp(0, box.width) / box.width, at.dy.clamp(0, box.height) / box.height);
    setState(() {
      if (_step == 0) {
        _corners = [..._corners]..[i] = p;
      } else {
        _shape[i] = p;
      }
    });
  }

  Future<Uint8List> _drawn() async {
    final im = _im!;
    final rec = ui.PictureRecorder();
    final cv = Canvas(rec);
    final size = Size(im.width.toDouble(), im.height.toDouble());
    cv.drawImage(im, Offset.zero, Paint());
    _MeasurePainter(this).paint(cv, size);
    final out = await rec.endRecording().toImage(im.width, im.height);
    final bytes = await out.toByteData(format: ui.ImageByteFormat.png);
    out.dispose();
    return bytes!.buffer.asUint8List();
  }

  @override
  Widget build(BuildContext context) {
    final im = _im;
    final m = _step == 1 ? _measure : null;
    String summary = '';
    if (_step == 1) {
      if (m == null) {
        summary = t('areaBadRef');
      } else if (_shape.length == 2) {
        summary = lengthText(m.distance(_px(_shape[0]), _px(_shape[1])), imperial: _imperial);
      } else if (_shape.length >= 3) {
        summary = areaText(m.area(_shape.map(_px).toList()), imperial: _imperial);
      } else {
        summary = t('areaTapCorners');
      }
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(t('areaTitle')),
        actions: [
          if (_step == 1) ...[
            IconButton(
              key: const Key('area_undo'),
              tooltip: t('undo'),
              icon: const Icon(Icons.undo_rounded),
              onPressed: _shape.isEmpty ? null : () => setState(_shape.removeLast),
            ),
            IconButton(
              key: const Key('area_clear'),
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: _shape.isEmpty ? null : () => setState(_shape.clear),
            ),
          ],
        ],
      ),
      body: im == null
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: _step == 0
                        ? Text(t('areaStep1'), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800))
                        : Text(t('areaTapCorners'), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                  ),
                ),
                Expanded(
                  child: Center(
                    child: AspectRatio(
                      aspectRatio: im.width / im.height,
                      child: LayoutBuilder(
                        builder: (_, box) {
                          final size = box.biggest;
                          return GestureDetector(
                            key: const Key('area_canvas'),
                            onPanStart: (d) => _drag = _near(d.localPosition, size),
                            onPanUpdate: (d) {
                              final i = _drag;
                              if (i != null) _move(i, d.localPosition, size);
                            },
                            onPanEnd: (_) => _drag = null,
                            onTapUp: (d) {
                              if (_step == 1 && _near(d.localPosition, size) == null) {
                                setState(() => _shape.add((d.localPosition.dx / size.width, d.localPosition.dy / size.height)));
                              }
                            },
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                Image.memory(widget.photo, fit: BoxFit.fill),
                                CustomPaint(painter: _MeasurePainter(this)),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
                if (_step == 0)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                    child: Wrap(
                      spacing: 8,
                      children: [
                        for (final r in refObjects)
                          ChoiceChip(
                            key: Key('area_${r.key}'),
                            label: Text(t(r.key)),
                            selected: _ref == r,
                            onSelected: (_) => setState(() => _ref = r),
                          ),
                        FilterChip(
                          key: const Key('area_turn'),
                          label: Text(t('areaTurn')),
                          selected: _turned,
                          onSelected: (v) => setState(() => _turned = v),
                        ),
                      ],
                    ),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                    child: Row(
                      children: [
                        ChoiceChip(label: Text(t('areaMetric')), selected: !_imperial, onSelected: (_) => setState(() => _imperial = false)),
                        const SizedBox(width: 8),
                        ChoiceChip(label: Text(t('areaImperial')), selected: _imperial, onSelected: (_) => setState(() => _imperial = true)),
                        const Spacer(),
                        TextButton(onPressed: () => setState(() => _step = 0), child: Text(t('areaRedoRef'))),
                      ],
                    ),
                  ),
                if (_step == 1)
                  Container(
                    margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    padding: const EdgeInsets.all(14),
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Text(summary, key: const Key('area_summary'), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                  ),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                    child: NGradientButton(
                      label: _step == 0 ? t('next') : t('countUse'),
                      onTap: _step == 0
                          ? (_measure == null ? null : () => setState(() => _step = 1))
                          : (_shape.length < 2 ? null : () async => Navigator.pop(context, await _drawn())),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

class _MeasurePainter extends CustomPainter {
  _MeasurePainter(this.s);

  final _AreaPageState s;

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 360; // sizes are drawn for a 360 wide screen and scaled for the saved picture
    Offset o(Pt p) => Offset(p.$1 * size.width, p.$2 * size.height);
    void handles(List<Pt> pts, Color c) {
      for (final p in pts) {
        canvas.drawCircle(o(p), 9 * k, Paint()..color = Colors.white);
        canvas.drawCircle(o(p), 9 * k, Paint()..color = c..style = PaintingStyle.stroke..strokeWidth = 3 * k);
      }
    }

    void text(String txt, Offset at, double fs, Color bg) {
      final tp = TextPainter(
        text: TextSpan(text: txt, style: TextStyle(fontSize: fs * k, fontWeight: FontWeight.w800, color: Colors.white)),
        textDirection: TextDirection.ltr,
      )..layout();
      final r = Rect.fromCenter(center: at, width: tp.width + 10 * k, height: tp.height + 4 * k);
      canvas.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(8 * k)), Paint()..color = bg);
      tp.paint(canvas, r.topLeft + Offset(5 * k, 2 * k));
    }

    final orange = const Color(0xFFE8892B), blue = const Color(0xFF6E96FF);
    final c = s._corners;
    final refPath = Path()..addPolygon(c.map(o).toList(), true);
    canvas.drawPath(refPath, Paint()..color = orange.withValues(alpha: 0.18));
    canvas.drawPath(refPath, Paint()..color = orange..style = PaintingStyle.stroke..strokeWidth = 2.5 * k);
    if (s._step == 0) {
      handles(c, orange);
      return;
    }
    final shape = s._shape;
    final m = s._measure;
    if (shape.length >= 2) {
      final path = Path()..addPolygon(shape.map(o).toList(), shape.length >= 3);
      if (shape.length >= 3) canvas.drawPath(path, Paint()..color = blue.withValues(alpha: 0.22));
      canvas.drawPath(path, Paint()..color = blue..style = PaintingStyle.stroke..strokeWidth = 3 * k);
      if (m != null) {
        final n = shape.length >= 3 ? shape.length : 1;
        for (var i = 0; i < n; i++) {
          final a = shape[i], b = shape[(i + 1) % shape.length];
          text(lengthText(m.distance(s._px(a), s._px(b)), imperial: s._imperial), o(((a.$1 + b.$1) / 2, (a.$2 + b.$2) / 2)), 12, const Color(0xCC1B2A4E));
        }
        if (shape.length >= 3) {
          var cx = 0.0, cy = 0.0;
          for (final p in shape) {
            cx += p.$1;
            cy += p.$2;
          }
          text(areaText(m.area(shape.map(s._px).toList()), imperial: s._imperial), o((cx / shape.length, cy / shape.length)), 16, blue);
        }
      }
    }
    handles(shape, blue);
  }

  @override
  bool shouldRepaint(covariant _MeasurePainter old) => true;
}
