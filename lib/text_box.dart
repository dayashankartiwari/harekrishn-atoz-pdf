import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'l10n.dart';

enum TextBoxBorder { none, thin, dashed, thick }

/// Everything that decides how a text box looks. The box is drawn into a picture from this.
@immutable
class TextBoxSpec {
  const TextBoxSpec({
    this.text = '',
    this.font = 'Sans',
    this.size = 24,
    this.bold = false,
    this.italic = false,
    this.underline = false,
    this.strike = false,
    this.align = TextAlign.center,
    this.lineSpacing = 1.2,
    this.color = const Color(0xFF111111),
    this.fill,
    this.highlight,
    this.opacity = 1,
    this.border = TextBoxBorder.none,
    this.borderColor = const Color(0xFF4F6BEA),
    this.radius = 8,
    this.padding = 12,
    this.shadow = false,
    this.rotation = 0,
    this.locked = false,
  });

  final String text;
  final String font; // Sans, Serif, Mono, Hand, Bold
  final double size; // points, 10 to 96
  final bool bold, italic, underline, strike;
  final TextAlign align;
  final double lineSpacing; // 1.0 to 2.0
  final Color color;
  final Color? fill; // box background, none when null
  final Color? highlight; // marker behind the letters, none when null
  final double opacity; // 0.1 to 1
  final TextBoxBorder border;
  final Color borderColor;
  final double radius; // 0 to 40
  final double padding; // 0 to 40
  final bool shadow;
  final double rotation; // degrees, -180 to 180
  final bool locked; // cannot be moved or resized on the page

  TextBoxSpec copyWith({
    String? text,
    String? font,
    double? size,
    bool? bold,
    bool? italic,
    bool? underline,
    bool? strike,
    TextAlign? align,
    double? lineSpacing,
    Color? color,
    Color? fill,
    bool clearFill = false,
    Color? highlight,
    bool clearHighlight = false,
    double? opacity,
    TextBoxBorder? border,
    Color? borderColor,
    double? radius,
    double? padding,
    bool? shadow,
    double? rotation,
    bool? locked,
  }) => TextBoxSpec(
    text: text ?? this.text,
    font: font ?? this.font,
    size: size ?? this.size,
    bold: bold ?? this.bold,
    italic: italic ?? this.italic,
    underline: underline ?? this.underline,
    strike: strike ?? this.strike,
    align: align ?? this.align,
    lineSpacing: lineSpacing ?? this.lineSpacing,
    color: color ?? this.color,
    fill: clearFill ? null : (fill ?? this.fill),
    highlight: clearHighlight ? null : (highlight ?? this.highlight),
    opacity: opacity ?? this.opacity,
    border: border ?? this.border,
    borderColor: borderColor ?? this.borderColor,
    radius: radius ?? this.radius,
    padding: padding ?? this.padding,
    shadow: shadow ?? this.shadow,
    rotation: rotation ?? this.rotation,
    locked: locked ?? this.locked,
  );
}

class RenderedTextBox {
  const RenderedTextBox(this.png, this.width, this.height);
  final Uint8List png;
  final int width, height;

  double get aspect => height / width;

  /// The share of the page width the box takes when it is first placed.
  double get pageFraction => (width / 1500).clamp(0.06, 0.95).toDouble();
}

String? _family(String font) => switch (font) {
  'Serif' => 'serif',
  'Mono' => 'monospace',
  'Hand' => Platform.isIOS ? 'Snell Roundhand' : 'cursive',
  _ => null,
};

class _BoxPlan {
  _BoxPlan(this.tp, this.pad, this.line, this.boxW, this.boxH, this.margin, this.innerW, this.innerH, this.turn, this.cw, this.ch);
  final TextPainter tp;
  final double pad, line, boxW, boxH, margin, innerW, innerH, turn;
  final int cw, ch;
}

_BoxPlan _plan(TextBoxSpec s) {
  const scale = 3.0;
  final heavy = s.bold || s.font == 'Bold';
  final decorations = [
    if (s.underline) TextDecoration.underline,
    if (s.strike) TextDecoration.lineThrough,
  ];
  final style = TextStyle(
    color: s.color,
    fontSize: s.size * scale,
    height: s.lineSpacing,
    fontFamily: _family(s.font),
    fontWeight: heavy ? FontWeight.w800 : FontWeight.w400,
    fontStyle: s.italic ? FontStyle.italic : FontStyle.normal,
    decoration: decorations.isEmpty ? TextDecoration.none : TextDecoration.combine(decorations),
    decorationColor: s.color,
    background: s.highlight == null ? null : (Paint()..color = s.highlight!),
  );
  final tp = TextPainter(
    text: TextSpan(text: s.text.isEmpty ? ' ' : s.text, style: style),
    textAlign: s.align,
    textDirection: TextDirection.ltr,
  )..layout(maxWidth: 1400);
  final textW = tp.width;
  tp.layout(minWidth: textW, maxWidth: textW); // the width is fixed, so left, centre and right differ

  final pad = s.padding * 2;
  final line = switch (s.border) {
    TextBoxBorder.none => 0.0,
    TextBoxBorder.thin => 3.0,
    TextBoxBorder.dashed => 4.0,
    TextBoxBorder.thick => 9.0,
  };
  final boxW = textW + pad * 2 + line;
  final boxH = tp.height + pad * 2 + line;
  final margin = s.shadow ? 26.0 : 2.0;
  final innerW = boxW + margin * 2, innerH = boxH + margin * 2;
  final turn = s.rotation * math.pi / 180;
  final cw = (innerW * math.cos(turn).abs() + innerH * math.sin(turn).abs()).ceil().clamp(1, 4096);
  final ch = (innerW * math.sin(turn).abs() + innerH * math.cos(turn).abs()).ceil().clamp(1, 4096);

  return _BoxPlan(tp, pad, line, boxW, boxH, margin, innerW, innerH, turn, cw, ch);
}

void _paintBox(Canvas canvas, _BoxPlan p, TextBoxSpec s) {
  final (tp, pad, line, boxW, boxH, margin, innerW, innerH, turn, cw, ch) = (p.tp, p.pad, p.line, p.boxW, p.boxH, p.margin, p.innerW, p.innerH, p.turn, p.cw, p.ch);
  canvas.translate(cw / 2, ch / 2);
  canvas.rotate(turn);
  canvas.translate(-innerW / 2, -innerH / 2);
  if (s.opacity < 1) {
    canvas.saveLayer(Offset.zero & Size(innerW, innerH), Paint()..color = Color.fromRGBO(0, 0, 0, s.opacity));
  }
  final rect = Rect.fromLTWH(margin + line / 2, margin + line / 2, boxW - line, boxH - line);
  final rrect = RRect.fromRectAndRadius(rect, Radius.circular(s.radius * 2));
  if (s.shadow) {
    canvas.drawRRect(
      rrect.shift(const Offset(0, 7)),
      Paint()
        ..color = const Color(0x66000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
    );
  }
  if (s.fill != null) canvas.drawRRect(rrect, Paint()..color = s.fill!);
  if (s.border != TextBoxBorder.none) {
    final stroke = Paint()
      ..color = s.borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = line;
    if (s.border == TextBoxBorder.dashed) {
      final path = Path()..addRRect(rrect);
      for (final m in path.computeMetrics()) {
        for (var d = 0.0; d < m.length; d += 30) {
          canvas.drawPath(m.extractPath(d, math.min(d + 18, m.length)), stroke);
        }
      }
    } else {
      canvas.drawRRect(rrect, stroke);
    }
  }
  tp.paint(canvas, Offset(margin + line / 2 + pad, margin + line / 2 + pad));
  if (s.opacity < 1) canvas.restore();

}

/// Draws the box as a picture with a transparent background, at 3 pixels per point.
Future<RenderedTextBox> renderTextBox(TextBoxSpec s) async {
  final p = _plan(s);
  final rec = ui.PictureRecorder();
  _paintBox(Canvas(rec), p, s);
  final image = await rec.endRecording().toImage(p.cw, p.ch);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return RenderedTextBox(data!.buffer.asUint8List(), p.cw, p.ch);
}

/// Draws the box straight on screen, so the Add text sheet can show changes at once.
class _BoxPreview extends CustomPainter {
  _BoxPreview(this.s);
  final TextBoxSpec s;
  @override
  void paint(Canvas canvas, Size size) {
    final p = _plan(s);
    final k = math.min(size.width / p.cw, size.height / p.ch).clamp(0.0, 1.0);
    canvas.translate((size.width - p.cw * k) / 2, (size.height - p.ch * k) / 2);
    canvas.scale(k);
    _paintBox(canvas, p, s);
  }

  @override
  bool shouldRepaint(_BoxPreview old) => old.s != s;
}

enum TextBoxAction { save, copy, delete, front, back }

class TextBoxResult {
  const TextBoxResult(this.spec, this.action);
  final TextBoxSpec spec;
  final TextBoxAction action;
}

/// The Add text sheet. [editing] shows the Copy, Delete, Front and Back buttons of a box already on the page.
Future<TextBoxResult?> showTextBoxEditor(BuildContext context, {TextBoxSpec? initial, bool editing = false, bool document = false}) {
  return showModalBottomSheet<TextBoxResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Theme.of(context).colorScheme.surface.withValues(alpha: 1),
    barrierColor: Colors.black54,
    showDragHandle: true,
    builder: (_) => _TextBoxEditor(initial: initial ?? const TextBoxSpec(), editing: editing, document: document),
  );
}

const _textColours = [
  Color(0xFF111111),
  Color(0xFFB3261E),
  Color(0xFF2A55D6),
  Color(0xFF0E8A5F),
  Color(0xFFB7791F),
  Color(0xFF6B3FD0),
  Color(0xFFFFFFFF),
];
const _fillColours = [
  Color(0xFFFFF3B0),
  Color(0xFFD5F2E5),
  Color(0xFFDCE6FF),
  Color(0xFFFFE0F0),
  Color(0xFFFFFFFF),
  Color(0xFF111111),
];
const _highlightColours = [Color(0xFFFFEB3B), Color(0xFF9CFF8A), Color(0xFFFF9ED2), Color(0xFF8FD3FF)];

class _TextBoxEditor extends StatefulWidget {
  const _TextBoxEditor({required this.initial, required this.editing, this.document = false});

  final TextBoxSpec initial;
  final bool editing;

  /// Typed text for a PDF, Word file or pictures: only what a document can carry (font, size, style, align, spacing, colour).
  final bool document;

  @override
  State<_TextBoxEditor> createState() => _TextBoxEditorState();
}

class _TextBoxEditorState extends State<_TextBoxEditor> {
  late TextBoxSpec _s = widget.initial;
  late final TextEditingController _tc = TextEditingController(text: widget.initial.text);
  int _tab = 0;

  static const _allTabs = ['tbTabText', 'tbTabStyle', 'tbTabColour', 'tbTabBox', 'tbTabPlace'];
  List<String> get _tabs => widget.document ? _allTabs.sublist(0, 3) : _allTabs;

  @override
  void dispose() {
    _tc.dispose();
    super.dispose();
  }

  void _set(TextBoxSpec s) => setState(() => _s = s);

  void _finish(TextBoxAction action) {
    if (action == TextBoxAction.save && _s.text.trim().isEmpty) return;
    Navigator.pop(context, TextBoxResult(_s, action));
  }

  Widget _label(String key) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 6),
    child: Text(t(key), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 0.5)),
  );

  Widget _swatch(Color? c, bool on, VoidCallback tap) => GestureDetector(
    onTap: tap,
    child: Container(
      width: 32,
      height: 32,
      margin: const EdgeInsets.only(right: 9),
      decoration: BoxDecoration(
        color: c,
        shape: BoxShape.circle,
        border: Border.all(color: on ? const Color(0xFF2A55D6) : Colors.grey.shade400, width: on ? 3 : 1),
      ),
      child: c == null ? const Icon(Icons.block_rounded, size: 18, color: Colors.grey) : null,
    ),
  );

  Widget _swatches(List<Color> colours, Color? current, ValueChanged<Color?> pick, {bool none = false}) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      children: [
        if (none) _swatch(null, current == null, () => pick(null)),
        for (final c in colours) _swatch(c, current == c, () => pick(c)),
      ],
    ),
  );

  Widget _slider(double v, double min, double max, ValueChanged<double> on, String label) => Row(
    children: [
      Expanded(child: Slider(value: v.clamp(min, max), min: min, max: max, onChanged: on)),
      SizedBox(width: 52, child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700))),
    ],
  );

  Widget _toggle(Widget child, bool on, VoidCallback tap, {String? tooltip}) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: Tooltip(
      message: tooltip ?? '',
      child: GestureDetector(
        onTap: tap,
        child: Container(
          constraints: const BoxConstraints(minWidth: 44),
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            color: on ? const Color(0xFFDCE6FF) : const Color(0xFFF0F3FB),
            border: Border.all(color: on ? const Color(0xFF2A55D6) : Colors.transparent),
          ),
          child: DefaultTextStyle.merge(
            style: TextStyle(fontWeight: FontWeight.w800, color: on ? const Color(0xFF2A55D6) : const Color(0xFF0A1226)),
            child: child,
          ),
        ),
      ),
    ),
  );

  Widget _body() {
    switch (_tab) {
      case 0:
        return TextField(
          controller: _tc,
          autofocus: !widget.editing,
          minLines: 2,
          maxLines: widget.document ? 10 : 5,
          decoration: InputDecoration(hintText: t(widget.document ? 'fromTextHint' : 'tbTypeHere'), border: const OutlineInputBorder()),
          onChanged: (v) => _set(_s.copyWith(text: v)),
        );
      case 1:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _label('tbFont'),
            Wrap(
              spacing: 6,
              children: [
                for (final f in widget.document ? const ['Sans', 'Serif', 'Mono'] : const ['Sans', 'Serif', 'Mono', 'Hand', 'Bold'])
                  ChoiceChip(label: Text(f), selected: _s.font == f, onSelected: (_) => _set(_s.copyWith(font: f))),
              ],
            ),
            _label('tbSize'),
            _slider(_s.size, 10, 96, (v) => _set(_s.copyWith(size: v.roundToDouble())), '${_s.size.round()} pt'),
            _label('tbStyle'),
            Row(
              children: [
                _toggle(const Text('B'), _s.bold, () => _set(_s.copyWith(bold: !_s.bold)), tooltip: t('tbBold')),
                _toggle(const Text('I', style: TextStyle(fontStyle: FontStyle.italic)), _s.italic, () => _set(_s.copyWith(italic: !_s.italic)), tooltip: t('tbItalic')),
                _toggle(const Text('U', style: TextStyle(decoration: TextDecoration.underline)), _s.underline, () => _set(_s.copyWith(underline: !_s.underline)), tooltip: t('tbUnderline')),
                if (!widget.document) _toggle(const Text('S', style: TextStyle(decoration: TextDecoration.lineThrough)), _s.strike, () => _set(_s.copyWith(strike: !_s.strike)), tooltip: t('tbStrike')),
              ],
            ),
            _label('tbAlign'),
            Row(
              children: [
                _toggle(const Icon(Icons.format_align_left_rounded), _s.align == TextAlign.left, () => _set(_s.copyWith(align: TextAlign.left))),
                _toggle(const Icon(Icons.format_align_center_rounded), _s.align == TextAlign.center, () => _set(_s.copyWith(align: TextAlign.center))),
                _toggle(const Icon(Icons.format_align_right_rounded), _s.align == TextAlign.right, () => _set(_s.copyWith(align: TextAlign.right))),
              ],
            ),
            _label('tbLineSpacing'),
            _slider(_s.lineSpacing, 1.0, 2.0, (v) => _set(_s.copyWith(lineSpacing: (v * 10).round() / 10)), _s.lineSpacing.toStringAsFixed(1)),
          ],
        );
      case 2:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _label('tbTextColour'),
            _swatches(_textColours, _s.color, (c) => _set(_s.copyWith(color: c))),
            if (!widget.document) ...[
            _label('tbBackground'),
            _swatches(_fillColours, _s.fill, (c) => _set(c == null ? _s.copyWith(clearFill: true) : _s.copyWith(fill: c)), none: true),
            _label('tbHighlight'),
            _swatches(_highlightColours, _s.highlight, (c) => _set(c == null ? _s.copyWith(clearHighlight: true) : _s.copyWith(highlight: c)), none: true),
            _label('tbOpacity'),
            _slider(_s.opacity, 0.1, 1.0, (v) => _set(_s.copyWith(opacity: (v * 20).round() / 20)), '${(_s.opacity * 100).round()}%'),
            ],
          ],
        );
      case 3:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _label('tbBorder'),
            Row(
              children: [
                for (final (b, k) in const [
                  (TextBoxBorder.none, 'tbNone'),
                  (TextBoxBorder.thin, 'tbThin'),
                  (TextBoxBorder.dashed, 'tbDashed'),
                  (TextBoxBorder.thick, 'tbThick'),
                ])
                  _toggle(Text(t(k)), _s.border == b, () => _set(_s.copyWith(border: b))),
              ],
            ),
            _label('tbBorderColour'),
            _swatches(_textColours.take(6).toList(), _s.borderColor, (c) => _set(_s.copyWith(borderColor: c))),
            _label('tbCorners'),
            _slider(_s.radius, 0, 40, (v) => _set(_s.copyWith(radius: v.roundToDouble())), '${_s.radius.round()}'),
            _label('tbPadding'),
            _slider(_s.padding, 0, 40, (v) => _set(_s.copyWith(padding: v.roundToDouble())), '${_s.padding.round()}'),
            _label('tbShadow'),
            Row(
              children: [
                _toggle(Text(t('tbOff')), !_s.shadow, () => _set(_s.copyWith(shadow: false))),
                _toggle(Text(t('tbSoft')), _s.shadow, () => _set(_s.copyWith(shadow: true))),
              ],
            ),
          ],
        );
      default:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _label('tbRotate'),
            _slider(_s.rotation, -180, 180, (v) => _set(_s.copyWith(rotation: v.roundToDouble())), '${_s.rotation.round()}°'),
            if (widget.editing) ...[
              _label('tbActions'),
              Wrap(
                runSpacing: 8,
                children: [
                  _toggle(Row(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.copy_rounded, size: 18), const SizedBox(width: 6), Text(t('tbCopy'))]), false, () => _finish(TextBoxAction.copy)),
                  _toggle(Row(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.delete_outline_rounded, size: 18), const SizedBox(width: 6), Text(t('remove'))]), false, () => _finish(TextBoxAction.delete)),
                  _toggle(Row(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.flip_to_front_rounded, size: 18), const SizedBox(width: 6), Text(t('tbFront'))]), false, () => _finish(TextBoxAction.front)),
                  _toggle(Row(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.flip_to_back_rounded, size: 18), const SizedBox(width: 6), Text(t('tbBack'))]), false, () => _finish(TextBoxAction.back)),
                ],
              ),
            ],
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(t('tbLock')),
              value: _s.locked,
              onChanged: (v) => _set(_s.copyWith(locked: v)),
            ),
          ],
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text(t(widget.document ? 'fromText' : 'addText'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
                TextButton(onPressed: () => Navigator.pop(context), child: Text(t('cancel'))),
                FilledButton(onPressed: () => _finish(TextBoxAction.save), child: Text(widget.document ? t('ok') : (widget.editing ? t('done') : t('add')))),
              ],
            ),
            Container(
              height: 120,
              margin: const EdgeInsets.symmetric(vertical: 10),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: const Color(0xFFEFF3FB), borderRadius: BorderRadius.circular(14)),
              child: Padding(padding: const EdgeInsets.all(8), child: SizedBox.expand(child: CustomPaint(painter: _BoxPreview(_s)))),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (var i = 0; i < _tabs.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(label: Text(t(_tabs[i])), selected: _tab == i, onSelected: (_) => setState(() => _tab = i)),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            _body(),
          ],
        ),
      ),
    );
  }
}
