
import 'dart:async';

import 'package:ar_flutter_plugin_plus/datatypes/config_planedetection.dart';
import 'package:ar_flutter_plugin_plus/datatypes/hittest_result_types.dart';
import 'package:ar_flutter_plugin_plus/managers/ar_anchor_manager.dart';
import 'package:ar_flutter_plugin_plus/managers/ar_location_manager.dart';
import 'package:ar_flutter_plugin_plus/managers/ar_object_manager.dart';
import 'package:ar_flutter_plugin_plus/managers/ar_session_manager.dart';
import 'package:ar_flutter_plugin_plus/models/ar_hittest_result.dart';
import 'package:ar_flutter_plugin_plus/widgets/ar_view.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vector_math/vector_math_64.dart' show Matrix4, Vector3;

import 'ar_diagram.dart';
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
  ArProjector? _proj;
  Matrix4? _pose;
  Timer? _poll;
  bool _noSurface = false;

  ArMeasure get _m => ArMeasure(_points);

  void _created(ARSessionManager s, ARObjectManager o, ARAnchorManager a, ARLocationManager l) {
    _session = s;
    s.onInitialize(showFeaturePoints: false, showPlanes: true, showWorldOrigin: false, handleTaps: true);
    o.onInitialize();
    _poll = Timer.periodic(const Duration(milliseconds: 60), (_) async {
      final pose = await s.getCameraPose();
      if (pose != null && mounted && _points.isNotEmpty) setState(() => _pose = pose);
    });
    s.onPlaneOrPointTap = (List<ARHitTestResult> hits) async {
      if (!mounted) return;
      // Only a real surface counts. A loose feature point can be metres away and gives wrong sizes.
      final planes = hits.where((h) => h.type == ARHitTestResultType.plane && h.distance < 8).toList();
      if (planes.isEmpty) {
        setState(() => _noSurface = true);
        return;
      }
      final p = planes.first.worldTransform.getTranslation();
      final tap = _lastTap;
      final world = Vector3(p.x, p.y, p.z);
      final pose = await s.getCameraPose();
      if (!mounted) return;
      HapticFeedback.selectionClick();
      final size = MediaQuery.sizeOf(context);
      final proj = _proj ??= ArProjector(size.width, size.height);
      if (pose != null) proj.addTap(pose, world, tap.dx, tap.dy);
      setState(() {
        _noSurface = false;
        _pose = pose ?? _pose;
        _points.add(world);
        _marks.add(tap);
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
    if (_noSurface) return t('arNoSurface');
    if (_points.length < 2) return t('arTapHint');
    final len = arLength(m.length, metric: _metric);
    if (_points.length < 3) return '${t('areaLength')} $len';
    return '${t('areaArea')} ${arArea(m.area, metric: _metric)} · ${t('areaPerimeter')} ${arLength(m.perimeter, metric: _metric)}';
  }

  Future<void> _use() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final out = await buildMeasureDiagram(
        _m,
        metric: _metric,
        areaLabel: t('areaArea'),
        perimeterLabel: t('areaPerimeter'),
        lengthLabel: t('areaLength'),
      );
      if (mounted) Navigator.pop(context, out);
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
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
          IgnorePointer(child: CustomPaint(painter: _MarksPainter(_points, _marks, _proj, _pose, _metric))),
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
  const _MarksPainter(this.world, this.taps, this.proj, this.pose, this.metric);

  final List<Vector3> world;
  final List<Offset> taps;
  final ArProjector? proj;
  final Matrix4? pose;
  final bool metric;

  @override
  void paint(Canvas canvas, Size size) {
    // Each corner stays on its spot on the real surface when the phone moves. Until the lens is learned from the taps,
    // the corner is drawn where the finger touched.
    final pts = <Offset?>[];
    for (var i = 0; i < world.length; i++) {
      final r = (proj != null && pose != null && proj!.ready) ? proj!.project(pose!, world[i]) : null;
      pts.add(r != null ? Offset(r.$1, r.$2) : (proj != null && proj!.ready ? null : taps[i]));
    }
    final line = Paint()
      ..color = const Color(0xFF2F8CFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..strokeJoin = StrokeJoin.round;
    final n = pts.length;
    if (n >= 2) {
      final path = Path();
      var started = false;
      for (final p in pts) {
        if (p == null) continue;
        if (!started) {
          path.moveTo(p.dx, p.dy);
          started = true;
        } else {
          path.lineTo(p.dx, p.dy);
        }
      }
      if (n >= 3 && !pts.contains(null)) {
        path.close();
        canvas.drawPath(path, Paint()..color = const Color(0x332F8CFF));
      }
      canvas.drawPath(path, line);
      final m = ArMeasure(world);
      final sides = m.sides;
      for (var i = 0; i < sides.length; i++) {
        final a = pts[i], b = pts[(i + 1) % n];
        if (a == null || b == null) continue;
        final mid = Offset((a.dx + b.dx) / 2, (a.dy + b.dy) / 2);
        final tp = TextPainter(
          text: TextSpan(text: arLength(sides[i], metric: metric), style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700)),
          textDirection: TextDirection.ltr,
        )..layout();
        final r = RRect.fromRectAndRadius(Rect.fromCenter(center: mid, width: tp.width + 14, height: tp.height + 8), const Radius.circular(10));
        canvas.drawRRect(r, Paint()..color = const Color(0xCC2F8CFF));
        tp.paint(canvas, mid - Offset(tp.width / 2, tp.height / 2));
      }
    }
    final fill = Paint()..color = const Color(0xFF2F8CFF);
    final ring = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (final p in pts) {
      if (p == null) continue;
      canvas.drawCircle(p, 8, fill);
      canvas.drawCircle(p, 8, ring);
    }
  }

  @override
  bool shouldRepaint(_MarksPainter old) => true;
}
