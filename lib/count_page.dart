import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';

import 'count_objects.dart';
import 'design/n_sheet.dart' show NGradientButton;
import 'l10n.dart';

/// What is being counted. Each kind has its own starting settings.
class CountKind {
  const CountKind(this.key, this.dark, this.sens, this.splitAt, this.smallest);

  final String key;
  final bool dark;
  final double sens, splitAt, smallest;
}

const countKinds = [
  CountKind('kindAny', true, 0.5, 1.6, 0.3),
  CountKind('kindCoins', true, 0.5, 1.5, 0.4),
  CountKind('kindPills', false, 0.5, 1.5, 0.4),
  CountKind('kindPipes', true, 0.6, 1.3, 0.3),
  CountKind('kindLogs', true, 0.4, 1.3, 0.3),
  CountKind('kindRods', true, 0.6, 1.3, 0.3),
  CountKind('kindTimber', true, 0.4, 1.3, 0.3),
  CountKind('kindBoxes', true, 0.35, 1.8, 0.5),
  CountKind('kindParts', true, 0.7, 1.7, 0.25),
];

List<CountSpot> _similar((Uint8List, double, double, double, double) a) {
  final im = img.decodeImage(a.$1);
  if (im == null) return const [];
  return countSimilar(im, a.$2, a.$3, sensitivity: a.$4, colour: a.$5);
}

List<CountSpot> _run((Uint8List, bool, double, double, double) a) {
  final im = img.decodeImage(a.$1);
  if (im == null) return const [];
  return countObjects(im, dark: a.$2, sensitivity: a.$3, splitAt: a.$4, smallest: a.$5);
}

/// Counts the objects in a photo. The marks can be fixed by hand: tap an empty place to add one,
/// tap a mark to remove it. "Use picture" returns the photo with the marks and the total drawn on it.
class CountPage extends StatefulWidget {
  const CountPage({super.key, required this.photo, this.kindKey, this.dark});

  final Uint8List photo;
  final String? kindKey; // starting kind, chosen on the camera
  final bool? dark;

  @override
  State<CountPage> createState() => _CountPageState();
}

class _CountPageState extends State<CountPage> {
  List<CountSpot> _spots = [];
  bool _dark = true, _busy = true;
  double _sens = 0.5;
  double _aspect = 1;
  CountKind _kind = countKinds.first;
  // true: a tap on an object finds all objects like it. false: a tap adds or removes one mark.
  bool _find = true;

  @override
  void initState() {
    super.initState();
    _kind = countKinds.firstWhere((k) => k.key == widget.kindKey, orElse: () => countKinds.first);
    _dark = widget.dark ?? _kind.dark;
    _sens = _kind.sens;
    _load();
  }

  Future<void> _load() async {
    final im = await decodeImageFromList(widget.photo);
    _aspect = im.width / im.height;
    im.dispose();
    await _count();
  }

  Future<void> _count() async {
    setState(() => _busy = true);
    final r = await compute(_run, (widget.photo, _dark, _sens, _kind.splitAt, _kind.smallest));
    if (!mounted) return;
    setState(() {
      _spots = r;
      _busy = false;
    });
  }

  Future<void> _tap(Offset p, Size box) async {
    final nx = p.dx / box.width, ny = p.dy / box.height;
    if (_find) {
      setState(() => _busy = true);
      final found = await compute(_similar, (widget.photo, nx, ny, _sens, 70.0));
      if (!mounted) return;
      final keep = [..._spots];
      var added = 0;
      for (final f in found) {
        final near = keep.any((s) => (s.x - f.x) * (s.x - f.x) * _aspect * _aspect + (s.y - f.y) * (s.y - f.y) < 0.03 * 0.03);
        if (!near) {
          keep.add(f);
          added++;
        }
      }
      setState(() {
        _spots = keep;
        _busy = false;
      });
      if (found.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('countNoneHere')), persist: false, duration: const Duration(seconds: 3)));
      } else if (added == 0) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('countAllMarked')), persist: false, duration: const Duration(seconds: 2)));
      }
      return;
    }
    final r = 22 / box.width;
    final hit = _spots.indexWhere((s) => (s.x - nx) * (s.x - nx) + (s.y - ny) * (s.y - ny) < r * r * (box.height / box.width) * (box.height / box.width) + r * r);
    setState(() {
      if (hit >= 0) {
        _spots = [..._spots]..removeAt(hit);
      } else {
        _spots = [..._spots, CountSpot(nx, ny)];
      }
    });
  }

  Future<Uint8List> _drawn() async {
    final base = await decodeImageFromList(widget.photo);
    final w = base.width.toDouble(), h = base.height.toDouble();
    final rec = ui.PictureRecorder();
    final cv = Canvas(rec);
    cv.drawImage(base, Offset.zero, Paint());
    final r = w * 0.012;
    final fill = Paint()..color = const Color(0xFF6E96FF);
    final ring = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.3;
    for (final s in _spots) {
      cv.drawCircle(Offset(s.x * w, s.y * h), r, fill);
      cv.drawCircle(Offset(s.x * w, s.y * h), r, ring);
    }
    final tp = TextPainter(
      text: TextSpan(text: '${_spots.length}', style: TextStyle(fontSize: w * 0.09, fontWeight: FontWeight.w800, color: Colors.white)),
      textDirection: TextDirection.ltr,
    )..layout();
    final pad = w * 0.02;
    final box = Rect.fromLTWH(pad, pad, tp.width + pad * 2, tp.height + pad);
    cv.drawRRect(RRect.fromRectAndRadius(box, Radius.circular(pad)), Paint()..color = const Color(0xCC1B2A4E));
    tp.paint(cv, Offset(pad * 2, pad + pad * 0.3));
    final out = await rec.endRecording().toImage(base.width, base.height);
    final bytes = await out.toByteData(format: ui.ImageByteFormat.png);
    base.dispose();
    out.dispose();
    return bytes!.buffer.asUint8List();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(t('countTitle'))),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Row(
              children: [
                Text('${_spots.length}', key: const Key('count_total'), style: const TextStyle(fontSize: 44, fontWeight: FontWeight.w800)),
                const SizedBox(width: 10),
                Expanded(child: Text(_find ? t('countFindHint') : t('countHint'), style: const TextStyle(fontSize: 12.5))),
              ],
            ),
          ),
          Expanded(
            child: Center(
              child: AspectRatio(
                aspectRatio: _aspect,
                child: LayoutBuilder(
                  builder: (_, box) => GestureDetector(
                    key: const Key('count_canvas'),
                    onTapUp: _busy ? null : (d) => _tap(d.localPosition, box.biggest),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.memory(widget.photo, fit: BoxFit.fill),
                        CustomPaint(painter: _SpotPainter(_spots)),
                        if (_busy) const Center(child: CircularProgressIndicator()),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Row(
              children: [
                ChoiceChip(key: const Key('count_tool_find'), label: Text(t('countToolFind')), selected: _find, onSelected: (_) => setState(() => _find = true)),
                const SizedBox(width: 8),
                ChoiceChip(key: const Key('count_tool_edit'), label: Text(t('countToolEdit')), selected: !_find, onSelected: (_) => setState(() => _find = false)),
                const Spacer(),
                TextButton.icon(
                  key: const Key('count_clear'),
                  icon: const Icon(Icons.layers_clear_outlined, size: 18),
                  label: Text(t('countClear')),
                  onPressed: _spots.isEmpty ? null : () => setState(() => _spots = const []),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                for (final k in countKinds)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: ChoiceChip(
                      key: Key('count_${k.key}'),
                      label: Text(t(k.key)),
                      selected: _kind == k,
                      onSelected: (_) {
                        _kind = k;
                        _dark = k.dark;
                        _sens = k.sens;
                        _count();
                      },
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Row(
              children: [
                ChoiceChip(
                  key: const Key('count_dark'),
                  label: Text(t('countDark')),
                  selected: _dark,
                  onSelected: (_) {
                    _dark = true;
                    _count();
                  },
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  key: const Key('count_light'),
                  label: Text(t('countLight')),
                  selected: !_dark,
                  onSelected: (_) {
                    _dark = false;
                    _count();
                  },
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                const SizedBox(width: 8),
                Text(t('countSensitivity'), style: const TextStyle(fontSize: 12.5)),
                Expanded(
                  child: Slider(
                    key: const Key('count_sens'),
                    value: _sens,
                    onChanged: (v) => setState(() => _sens = v),
                    onChangeEnd: (_) => _count(),
                  ),
                ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: NGradientButton(
                label: t('countUse'),
                onTap: _busy ? null : () async => Navigator.pop(context, await _drawn()),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SpotPainter extends CustomPainter {
  const _SpotPainter(this.spots);

  final List<CountSpot> spots;

  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint()..color = const Color(0xFF6E96FF);
    final ring = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (final s in spots) {
      final c = Offset(s.x * size.width, s.y * size.height);
      canvas.drawCircle(c, 7, fill);
      canvas.drawCircle(c, 7, ring);
    }
  }

  @override
  bool shouldRepaint(covariant _SpotPainter old) => true;
}
