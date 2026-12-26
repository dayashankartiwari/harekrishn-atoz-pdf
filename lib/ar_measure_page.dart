import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:ar_flutter_plugin_plus/datatypes/config_planedetection.dart';
import 'package:ar_flutter_plugin_plus/managers/ar_anchor_manager.dart';
import 'package:ar_flutter_plugin_plus/managers/ar_location_manager.dart';
import 'package:ar_flutter_plugin_plus/managers/ar_object_manager.dart';
import 'package:ar_flutter_plugin_plus/managers/ar_session_manager.dart';
import 'package:ar_flutter_plugin_plus/models/ar_hittest_result.dart';
import 'package:ar_flutter_plugin_plus/widgets/ar_view.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vector_math/vector_math_64.dart' show Vector3;

import 'ar_measure.dart';
import 'l10n.dart';

/// Real AR measuring. Apple AR on iPhone, Google AR on Android phones that have it.
/// Tap on a surface to add a corner: two corners give a length, three or more give an area.
/// "Use picture" returns a picture of the view with the numbers on it.
class ArMeasurePage extends StatefulWidget {
  const ArMeasurePage({super.key});

  @override
  State<ArMeasurePage> createState() => _ArMeasurePageState();
}

class _ArMeasurePageState extends State<ArMeasurePage> {
  ARSessionManager? _session;
  final List<Vector3> _points = [];
  final List<Offset> _marks = []; // where each tap landed on the screen, for the dots
  bool _metric = true;
  bool _busy = false;
  Offset _lastTap = Offset.zero;

  ArMeasure get _m => ArMeasure(_points);

  void _created(ARSessionManager s, ARObjectManager o, ARAnchorManager a, ARLocationManager l) {
    _session = s;
    s.onInitialize(showFeaturePoints: false, showPlanes: true, showWorldOrigin: false, handleTaps: true);
    o.onInitialize();
    s.onPlaneOrPointTap = (List<ARHitTestResult> hits) {
      if (hits.isEmpty || !mounted) return;
      final p = hits.first.worldTransform.getTranslation();
      HapticFeedback.selectionClick();
      setState(() {
        _points.add(Vector3(p.x, p.y, p.z));
        _marks.add(_lastTap);
      });
    };
  }

  void _undo() {
    if (_points.isEmpty) return;
    setState(() {
      _points.removeLast();
      _marks.removeLast();
    });
  }

  void _clear() => setState(() {
    _points.clear();
    _marks.clear();
  });

  String get _summary {
    final m = _m;
    if (_points.length < 2) return t('arTapHint');
    final len = arLength(m.length, metric: _metric);
    if (_points.length < 3) return '${t('areaLength')} $len';
    return '${t('areaArea')} ${arArea(m.area, metric: _metric)} · ${t('areaPerimeter')} ${arLength(m.perimeter, metric: _metric)}';
  }

  Future<void> _use() async {
    final s = _session;
    if (s == null || _busy) return;
    setState(() => _busy = true);
    try {
      final shot = await s.snapshot();
      final bytes = (shot as MemoryImage).bytes;
      final out = await _withText(bytes, _summary);
      if (mounted) Navigator.pop(context, out);
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  Future<Uint8List> _withText(Uint8List png, String text) async {
    final codec = await ui.instantiateImageCodec(png);
    final base = (await codec.getNextFrame()).image;
    final w = base.width.toDouble(), h = base.height.toDouble();
    final rec = ui.PictureRecorder();
    final cv = Canvas(rec);
    cv.drawImage(base, Offset.zero, Paint());
    final tp = TextPainter(
      text: TextSpan(text: text, style: TextStyle(fontSize: w * 0.05, fontWeight: FontWeight.w800, color: Colors.white)),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: w * 0.9);
    final pad = w * 0.03;
    cv.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(pad, h - tp.height - pad * 3, tp.width + pad * 2, tp.height + pad * 2), Radius.circular(pad)),
      Paint()..color = const Color(0xCC1B2A4E),
    );
    tp.paint(cv, Offset(pad * 2, h - tp.height - pad * 2));
    final dot = Paint()..color = const Color(0xFF2F8CFF);
    final ring = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.004;
    final box = MediaQuery.sizeOf(context);
    for (final m in _marks) {
      final o = Offset(m.dx / box.width * w, m.dy / box.height * h);
      cv.drawCircle(o, w * 0.014, dot);
      cv.drawCircle(o, w * 0.014, ring);
    }
    final out = await rec.endRecording().toImage(base.width, base.height);
    final data = await out.toByteData(format: ui.ImageByteFormat.png);
    base.dispose();
    out.dispose();
    return data!.buffer.asUint8List();
  }

  @override
  void dispose() {
    _session?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Listener(
            onPointerUp: (e) => _lastTap = e.position,
            child: ARView(
              key: const Key('ar_view'),
              onARViewCreated: _created,
              planeDetectionConfig: PlaneDetectionConfig.horizontalAndVertical,
            ),
          ),
          IgnorePointer(child: CustomPaint(painter: _MarksPainter(_marks))),
          Positioned(
            top: pad.top + 8,
            left: 12,
            right: 12,
            child: Row(
              children: [
                IconButton(key: const Key('ar_close'), color: Colors.white, icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.pop(context)),
                const Spacer(),
                TextButton(
                  key: const Key('ar_units'),
                  onPressed: () => setState(() => _metric = !_metric),
                  child: Text(_metric ? 'cm' : 'in', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                ),
                IconButton(key: const Key('ar_undo'), color: Colors.white, icon: const Icon(Icons.undo_rounded), onPressed: _undo),
                IconButton(key: const Key('ar_clear'), color: Colors.white, icon: const Icon(Icons.delete_outline_rounded), onPressed: _clear),
              ],
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              padding: EdgeInsets.fromLTRB(20, 16, 20, pad.bottom + 16),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_summary, key: const Key('ar_summary'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      key: const Key('ar_use'),
                      onPressed: _points.length >= 2 && !_busy ? _use : null,
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48), shape: const StadiumBorder()),
                      child: Text(t('areaUse')),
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
}

class _MarksPainter extends CustomPainter {
  const _MarksPainter(this.marks);

  final List<Offset> marks;

  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint()..color = const Color(0xFF2F8CFF);
    final ring = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (final m in marks) {
      canvas.drawCircle(m, 8, fill);
      canvas.drawCircle(m, 8, ring);
    }
  }

  @override
  bool shouldRepaint(_MarksPainter old) => true;
}
