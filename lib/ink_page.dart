import 'dart:async';

import 'package:material_ui/material_ui.dart' hide Ink;
import 'package:google_mlkit_digital_ink_recognition/google_mlkit_digital_ink_recognition.dart';
import 'l10n.dart';
import 'design/n_sheet.dart';
import 'design/n_widgets.dart';
import 'design/sf_icons.dart';
import 'design/tokens.dart';

const inkLanguages = {
  'en-US': 'English',
  'hi': 'Hindi',
  'mr': 'Marathi',
  'gu': 'Gujarati',
  'ta': 'Tamil',
  'te': 'Telugu',
  'kn': 'Kannada',
  'ml': 'Malayalam',
  'bn': 'Bengali',
};

/// Write with a finger or stylus and get typed text. Pops with the chosen text.
class InkPage extends StatefulWidget {
  const InkPage({super.key, this.language = 'en-US', this.title = ''});

  final String language;
  final String title;

  @override
  State<InkPage> createState() => _InkPageState();
}

class _InkPageState extends State<InkPage> {
  final List<List<Offset>> _strokes = [];
  final List<List<int>> _times = [];
  final _clock = Stopwatch()..start();
  late String _lang = widget.language;
  List<String> _candidates = [];
  String _status = '';
  bool _busy = false;
  Size _area = Size.zero;
  Timer? _pause;

  @override
  void dispose() {
    _pause?.cancel();
    super.dispose();
  }

  /// Reads the writing by itself a moment after the finger is lifted, so the result shows while writing.
  void _readSoon() {
    _pause?.cancel();
    _pause = Timer(const Duration(milliseconds: 700), () {
      if (mounted && !_busy && _strokes.isNotEmpty) _recognize();
    });
  }

  Future<void> _recognize() async {
    if (_strokes.isEmpty) return;
    setState(() {
      _busy = true;
      _status = '';
    });
    final recognizer = DigitalInkRecognizer(languageCode: _lang);
    try {
      final mm = DigitalInkRecognizerModelManager();
      if (!await mm.isModelDownloaded(_lang)) {
        setState(() => _status = 'Downloading ${inkLanguages[_lang]} handwriting (first time only)...');
        if (!await mm.downloadModel(_lang, isWifiRequired: false)) {
          throw StateError('Could not download the handwriting model. Check the internet connection.');
        }
      }
      final ink = Ink();
      for (var s = 0; s < _strokes.length; s++) {
        final stroke = Stroke();
        for (var p = 0; p < _strokes[s].length; p++) {
          stroke.points.add(StrokePoint(x: _strokes[s][p].dx, y: _strokes[s][p].dy, t: _times[s][p]));
        }
        ink.strokes.add(stroke);
      }
      final res = await recognizer.recognize(ink,
          context: DigitalInkRecognitionContext(
              writingArea: WritingArea(width: _area.width, height: _area.height)));
      setState(() {
        _candidates = res.map((c) => c.text).toList();
        _status = res.isEmpty ? 'Could not read that. Write bigger and clearer.' : 'Tap the right one';
      });
    } catch (e) {
      setState(() => _status = 'Failed: ${e is StateError ? e.message : e}');
    } finally {
      await recognizer.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.title == 'write' ? t('write') : t('handwriting')), actions: [
          DropdownButton<String>(
            value: _lang,
            underline: const SizedBox(),
            items: [for (final e in inkLanguages.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
            onChanged: (v) => setState(() {
              _lang = v!;
              _candidates = [];
            }),
          ),
        ]),
        body: Column(children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: NGlass(
                padding: EdgeInsets.zero,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(22),
                  child: LayoutBuilder(builder: (_, box) {
              _area = box.biggest;
              // Raw touch events, not a drag gesture: a drag gesture only starts after the finger has moved about
              // 18 pixels and loses that first part of every stroke (and every dot), which the reader needs.
              return Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: (e) {
                  _pause?.cancel();
                  setState(() {
                    _strokes.add([e.localPosition]);
                    _times.add([_clock.elapsedMilliseconds]);
                  });
                },
                onPointerMove: (e) => setState(() {
                  if (_strokes.isEmpty) return;
                  _strokes.last.add(e.localPosition);
                  _times.last.add(_clock.elapsedMilliseconds);
                }),
                onPointerUp: (_) => _readSoon(),
                onPointerCancel: (_) => _readSoon(),
                child: Container(
                  color: Colors.transparent,
                  width: double.infinity,
                  height: double.infinity,
                  child: CustomPaint(painter: _InkPainter(_strokes)),
                ),
              );
            }),
                ),
              ),
            ),
          ),
          if (_busy) const LinearProgressIndicator(),
          if (_status.isNotEmpty) Padding(padding: const EdgeInsets.all(8), child: Text(_status)),
          if (_candidates.isNotEmpty)
            SizedBox(
              height: 52,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                for (final c in _candidates.take(6))
                  Padding(
                    padding: const EdgeInsets.all(6),
                    child: ActionChip(label: Text(c), onPressed: () => Navigator.pop(context, c)),
                  ),
              ]),
            ),
          SafeArea(
            top: false,
            child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: NGlass(
            radius: 26,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
              OutlinedButton.icon(
                  icon: SfIcon('rotate', size: 18, color: AppTokens.of(context).primary),
                  onPressed: _strokes.isEmpty
                      ? null
                      : () => setState(() {
                            _strokes.removeLast();
                            _times.removeLast();
                            _candidates = [];
                          }),
                  label: Text(t('undo'))),
              OutlinedButton.icon(
                  icon: SfIcon('delete', size: 18, color: AppTokens.of(context).primary),
                  onPressed: () => setState(() {
                        _strokes.clear();
                        _times.clear();
                        _candidates = [];
                        _status = '';
                      }),
                  label: Text(t('clear'))),
              NGradientButton(label: t('read'), height: 44, onTap: _busy ? null : _recognize),
            ]),
          ))),
        ]),
      );
}

class _InkPainter extends CustomPainter {
  _InkPainter(this.strokes);

  final List<List<Offset>> strokes;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.black
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (final s in strokes) {
      if (s.length == 1) {
        canvas.drawCircle(s.first, 2, paint..style = PaintingStyle.fill);
        paint.style = PaintingStyle.stroke;
      } else {
        canvas.drawPath(Path()..addPolygon(s, false), paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _InkPainter old) => true;
}
