import 'dart:io';
import 'dart:ui' as ui;

import 'package:cunning_document_scanner/cunning_document_scanner.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'dart:math' as math;
import 'package:signature/signature.dart';

import 'camera_page.dart';
import 'crop_flow.dart';
import 'crop_page.dart';
import 'design/progress_sheet.dart';
import 'screens/import_session.dart';
import 'export_dialog.dart';
import 'imaging.dart';
import 'l10n.dart';
import 'mask_match.dart';
import 'ocr.dart';
import 'pick_words_page.dart';
import 'pickers.dart';
import 'store.dart';

class _Page {
  _Page(
    this.base,
    this.prev,
    this.shown,
    this.aspect,
    this.filter,
    List<PageOverlay> overlays, {
    this.brightness = 0.0,
    this.contrast = 1.0,
    this.revision = 0,
  }) : overlays = [...overlays];

  Uint8List base; // full size, before the pending turns and the filter
  int turns = 0; // pending clockwise quarter turns, applied to the full size at save
  Uint8List prev; // small copy of base with the turns applied
  Uint8List shown; // prev with filter & adjustments applied (what the screen shows)
  double aspect; // height / width
  PageFilter filter;
  double brightness;
  double contrast;
  int revision;
  final List<PageOverlay> overlays;

  _Page copy() {
    final c = _Page(
      base,
      prev,
      shown,
      aspect,
      filter,
      [
        for (final o in overlays)
          PageOverlay(o.png, o.fx, o.fy, o.fw, o.aspect, mask: o.mask, watermark: o.watermark),
      ],
      brightness: brightness,
      contrast: contrast,
      revision: revision,
    );
    c.turns = turns;
    return c;
  }
}

Future<double> _aspectOf(Uint8List bytes) async {
  final im = await decodeImageFromList(bytes);
  return im.height / im.width;
}

Future<Uint8List> _pngOf(ui.Picture pic, int w, int h) async {
  final im = await pic.toImage(w, h);
  final data = await im.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

class EditPage extends StatefulWidget {
  const EditPage({
    super.key,
    this.doc,
    this.initial = const [],
    this.preloaded = const [],
    this.folder = '',
    this.startTool = '',
    this.cleanLook = false,
  });

  /// New photos start with the Clean filter (white, even paper). One tap on Original undoes it.
  final bool cleanLook;

  final String startTool; // sign, text, mask, watermark, rotate or crop: opens that tool at once

  final ScanDoc? doc;
  final List<Uint8List> initial; // already normalised page JPGs
  final List<PreparedEditorPage> preloaded;
  final String folder;

  @override
  State<EditPage> createState() => _EditPageState();
}

class _EditPageState extends State<EditPage> {
  final List<_Page> _pages = [];
  final List<(List<_Page>, int)> _undoStack = [];
  final List<(List<_Page>, int)> _redoStack = [];
  int _sel = 0;

  void _pushUndo() {
    if (_pages.isEmpty) return;
    _undoStack.add(([for (final p in _pages) p.copy()], _sel));
    if (_undoStack.length > 20) _undoStack.removeAt(0);
    _redoStack.clear();
  }

  void _undo() {
    if (_undoStack.isEmpty) return;
    _redoStack.add(([for (final p in _pages) p.copy()], _sel));
    final (prevPages, prevSel) = _undoStack.removeLast();
    setState(() {
      _pages
        ..clear()
        ..addAll(prevPages);
      _sel = prevSel.clamp(0, _pages.isEmpty ? 0 : _pages.length - 1);
      _selOverlay = null;
    });
  }

  void _redo() {
    if (_redoStack.isEmpty) return;
    _undoStack.add(([for (final p in _pages) p.copy()], _sel));
    final (nextPages, nextSel) = _redoStack.removeLast();
    setState(() {
      _pages
        ..clear()
        ..addAll(nextPages);
      _sel = nextSel.clamp(0, _pages.isEmpty ? 0 : _pages.length - 1);
      _selOverlay = null;
    });
  }
  int? _selOverlay;
  bool _busy = false;
  bool _runOcr = false; // OCR is opt-in ("Make PDF searchable") so ordinary saves are fast & crash-safe
  bool _filterAll = false; // default edits to this page; user can switch to All pages
  bool _filterMode = false;
  bool _showAdjust = false;
  bool _comparingOriginal = false;
  final Map<String, Uint8List> _filterThumbs = {};
  (List<_Page>, int)? _filterSnapshot;
  OcrScript _script = OcrScript.latin;
  late final TextEditingController _name;

  @override
  void initState() {
    super.initState();
    final d = widget.doc;
    _name = TextEditingController(
        text: d?.name ?? 'Scan ${DateTime.now().toString().substring(0, 16)}');
    loadOcrScript().then((v) => mounted ? setState(() => _script = v) : null);
    if (widget.preloaded.isNotEmpty) {
      for (final p in widget.preloaded) {
        _pages.add(_Page(p.base, p.preview, p.shown, p.aspect, p.filter, const []));
      }
      if (widget.startTool.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _runStartTool());
      }
    } else {
      _load(d != null ? Store.loadPages(d) : [for (final b in widget.initial) PageSave(b, filter: widget.cleanLook ? PageFilter.clean : PageFilter.original)]).then((_) {
        if (!mounted || _pages.isEmpty) return;
        _runStartTool();
      });
    }
  }

  void _runStartTool() {
    switch (widget.startTool) {
      case 'sign':
        _sign();
      case 'text':
        _addText();
      case 'mask':
        _addMask();
      case 'watermark':
        _watermark();
      case 'rotate':
        _rotate();
      case 'crop':
        _cropPage();
      case 'edittext':
        _editText();
      case 'enhance':
        _enterFilterMode();
    }
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _load(List<PageSave> saved) async {
    for (final s in saved) {
      final prev = await makePreview(s.base);
      final shown = await applyFilter(prev, s.filter);
      _pages.add(_Page(s.base, prev, shown, await _aspectOf(shown), s.filter, s.overlays));
    }
    if (mounted) setState(() {});
  }

  void _msg(String t) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  Future<void> _guard(Future<void> Function() job) async {
    setState(() => _busy = true);
    try {
      await job();
    } catch (e) {
      if (mounted) _msg('Failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addJpgs(Future<List<Uint8List>> Function() job) => _guard(() async {
        final jpgs = await job();
        if (jpgs.isEmpty) return;
        await _load([for (final b in jpgs) PageSave(b, filter: PageFilter.original)]);
        setState(() => _sel = _pages.length - 1);
      });

  Future<List<Uint8List>> _normalizePaths(List<String> paths) async =>
      [for (final p in paths) await normalizeImage(await File(p).readAsBytes())];

  Future<void> _scanMore() async {
    final r = await CunningDocumentScanner.scanDocuments(
        scannerSource: ScannerSource.cameraAndGallery);
    if (r != null) await _addJpgs(() => _normalizePaths(r.images));
  }

  Future<void> _takePhoto() async {
    final paths = await Navigator.push<List<String>>(
        context, MaterialPageRoute(builder: (_) => const CameraPage()));
    if (paths == null || paths.isEmpty || !mounted) return;
    final norm = await _normalizePaths(paths);
    if (!mounted) return;
    await _addJpgs(() => cropFlow(context, norm));
  }

  Future<void> _gallery() async {
    final f = await ImagePicker().pickMultiImage();
    if (f.isEmpty || !mounted) return;
    final norm = await _normalizePaths(f.map((x) => x.path).toList());
    if (!mounted) return;
    await _addJpgs(() => cropFlow(context, norm));
  }

  Future<void> _files() => _addJpgs(
      () => pickFilesAsPages(context, cropImages: (pics) => cropFlow(context, pics)));

  _Page get _cur => _pages[_sel];

  Future<void> _setFilter(PageFilter f) => _guard(() async {
        for (final p in _filterAll ? _pages : [_cur]) {
          p.filter = f;
          p.shown = await applyFilterAndAdjust(
            p.prev,
            p.filter,
            brightness: p.brightness,
            contrast: p.contrast,
          );
        }
        setState(() {});
      });

  Future<void> _refreshShown(_Page p) async {
    p.shown = await applyFilterAndAdjust(
      p.prev,
      p.filter,
      brightness: p.brightness,
      contrast: p.contrast,
    );
  }

  void _enterFilterMode() {
    if (_pages.isEmpty) return;
    _filterSnapshot = ([for (final p in _pages) p.copy()], _sel);
    setState(() {
      _filterMode = true;
      _showAdjust = false;
      _selOverlay = null;
    });
    _warmFilterThumbs(_cur);
  }

  void _acceptFilterMode() {
    if (_filterSnapshot != null) {
      _undoStack.add(_filterSnapshot!);
      if (_undoStack.length > 20) _undoStack.removeAt(0);
      _redoStack.clear();
      _filterSnapshot = null;
    }
    setState(() {
      _filterMode = false;
      _showAdjust = false;
    });
  }

  void _cancelFilterMode() {
    if (_filterSnapshot != null) {
      final (prevPages, prevSel) = _filterSnapshot!;
      _pages
        ..clear()
        ..addAll(prevPages);
      _sel = prevSel.clamp(0, _pages.isEmpty ? 0 : _pages.length - 1);
      _filterSnapshot = null;
    }
    setState(() {
      _filterMode = false;
      _showAdjust = false;
    });
  }

  Future<void> _warmFilterThumbs(_Page p) async {
    final rev = p.revision;
    final pageKey = '${identityHashCode(p.prev)}_$rev';
    final tiny = await makePreview(p.prev, 160);
    for (final f in PageFilter.values) {
      final key = '${pageKey}_${f.name}';
      if (_filterThumbs.containsKey(key)) continue;
      final rendered = await applyFilter(tiny, f);
      if (!mounted) return;
      setState(() => _filterThumbs[key] = rendered);
    }
  }

  /// Turns the small copy now; the full size is turned once at save. [times] clockwise quarter turns.
  Future<void> _turn(_Page p, [int times = 1]) async {
    for (var k = 0; k < times; k++) {
      final before = p.aspect;
      final turned = [for (final o in p.overlays) await rotateOverlay(o, before)];
      p.overlays
        ..clear()
        ..addAll(turned);
      p.prev = await rotate90(p.prev);
      p.turns = (p.turns + 1) % 4;
      p.aspect = before == 0 ? 1 : 1 / before;
      p.revision++;
    }
    await _refreshShown(p);
    if (_filterMode && identical(p, _cur)) {
      _warmFilterThumbs(p);
    }
  }

  /// Changes a line of text on the page: the old line is covered with the paper colour and the
  /// new text is drawn in the same place, size and ink colour. Works on printed text.
  Future<void> _editText() => _guard(() async {
        final p = _cur;
        final (w, h, lines) = await recognizeWordLines(p.shown, _script);
        if (lines.isEmpty) {
          _msg(t('noLines'));
          return;
        }
        if (!mounted) return;
        final line = await showDialog<TextLineOfWords>(
          context: context,
          builder: (ctx) => SimpleDialog(title: Text(t('tapLine')), children: [
            for (final l in lines)
              SimpleDialogOption(
                  onPressed: () => Navigator.pop(ctx, l),
                  child: Text(l.words.map((x) => x.text).join(' '), maxLines: 2, overflow: TextOverflow.ellipsis)),
          ]),
        );
        if (line == null || !mounted) return;
        final box = line.words.map((x) => x.box).reduce((a, b) => a.union(b));
        final old = line.words.map((x) => x.text).join(' ');
        final c = TextEditingController(text: old);
        final replacement = await showDialog<String>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(t('editText')),
            content: TextField(controller: c, autofocus: true, maxLines: null),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: Text(t('cancel'))),
              FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text(t('apply'))),
            ],
          ),
        );
        c.dispose();
        if (replacement == null || replacement == old) return;
        final (paper, ink) = await sampleLineColours(p.shown, box.left, box.top, box.right, box.bottom);
        const pad = 3.0;
        final cw = box.width + 2 * pad, ch = box.height + 2 * pad;
        p.overlays.add(PageOverlay(solidPng(paper[0], paper[1], paper[2]), (box.left - pad) / w,
            (box.top - pad) / h, cw / w, ch / cw));
        // Draw the new text to a picture the same height as the old line.
        final fontSize = box.height * 0.8;
        final tp = TextPainter(
          text: TextSpan(
              text: replacement, style: TextStyle(fontSize: fontSize, color: Color.fromARGB(255, ink[0], ink[1], ink[2]))),
          textDirection: TextDirection.ltr,
        )..layout();
        final tw = tp.width.ceil(), th = (box.height).ceil();
        final rec = ui.PictureRecorder();
        tp.paint(ui.Canvas(rec), Offset(0, (th - tp.height) / 2));
        final png = await _pngOf(rec.endRecording(), tw < 1 ? 1 : tw, th < 1 ? 1 : th);
        final maxW = (w - box.left).clamp(10.0, w.toDouble());
        final fw = (tw > maxW ? maxW : tw.toDouble()) / w;
        p.overlays.add(PageOverlay(png, box.left / w, box.top / h, fw, th / (tw < 1 ? 1 : tw)));
        _selOverlay = p.overlays.length - 1;
        setState(() {});
      });

  /// Crops the current page again. Items placed on it (signature, text, masks) are removed.
  Future<void> _cropPage() async {
    final p = _cur;
    final r = await Navigator.push<CropDecision>(
        context, MaterialPageRoute(builder: (_) => CropPage(image: p.prev)));
    final q = r?.quad;
    if (q == null || r?.back == true) return;
    await _guard(() async {
      p.overlays.clear();
      _selOverlay = null;
      p.base = await cropToQuad(await rotateTurns(p.base, p.turns), q);
      p.turns = 0;
      p.prev = await makePreview(p.base);
      p.shown = await applyFilter(p.prev, p.filter);
      p.aspect = await _aspectOf(p.shown);
      setState(() {});
      _msg('Cropped. Signatures, text and masks on this page were removed, add them again.');
    });
  }

  Future<void> _rotate([int times = 1]) => _guard(() async {
        await _turn(_cur, times);
        _selOverlay = null;
        setState(() {});
      });

  Future<void> _rotateAll() => _guard(() async {
        for (final p in _pages) {
          await _turn(p);
        }
        _selOverlay = null;
        setState(() {});
      });

  void _addOverlay(Uint8List png, double aspect, double fw, {bool mask = false}) {
    setState(() {
      _cur.overlays.add(PageOverlay(png, 0.3, 0.4, fw, aspect, mask: mask));
      _selOverlay = _cur.overlays.length - 1;
    });
  }

  void _addMask() => _addOverlay(maskPng(), 0.15, 0.4, mask: true);

  void _addMaskBoxes(int w, int h, List<Box> boxes) {
    const pad = 4.0; // a few pixels so no letter edge shows
    setState(() {
      for (final r in boxes) {
        final bw = r.width + 2 * pad, bh = r.height + 2 * pad;
        _cur.overlays.add(PageOverlay(maskPng(), (r.left - pad) / w, (r.top - pad) / h, bw / w, bh / bw, mask: true));
      }
      _selOverlay = _cur.overlays.length - 1;
    });
  }

  /// Finds fields of the chosen kinds (numbers, emails, dates, your own words) and covers them.
  Future<void> _smartMask() async {
    final presets = <MaskPreset>{MaskPreset.idNumber};
    final custom = TextEditingController();
    var keep = 4;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(t('maskFields')),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              for (final p in MaskPreset.values)
                CheckboxListTile(
                  dense: true,
                  title: Text(t('mp${p.index + 1}')),
                  value: presets.contains(p),
                  onChanged: (v) => set(() => v! ? presets.add(p) : presets.remove(p)),
                ),
              TextField(
                  controller: custom,
                  decoration: InputDecoration(
                      labelText: t('alsoHide'), helperText: t('separateCommas'))),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: Text(t('keepDigits'))),
                DropdownButton<int>(
                  value: keep,
                  items: [for (final n in [0, 2, 4]) DropdownMenuItem(value: n, child: Text('$n'))],
                  onChanged: (v) => set(() => keep = v!),
                ),
              ]),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(t('cancel'))),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(t('findAndMask'))),
          ],
        ),
      ),
    );
    final words = custom.text.split(',');
    custom.dispose();
    if (ok != true) return;
    await _guard(() async {
      final (w, h, lines) = await recognizeWordLines(_cur.shown, _script);
      final boxes = findMaskBoxes(lines, rulesFor(presets, keepLast: keep, custom: words));
      if (boxes.isEmpty) {
        _msg('Nothing found on this page. Try Pick words or Mask box.');
        return;
      }
      _addMaskBoxes(w, h, boxes);
      _msg('Masked ${boxes.length} field(s). Check the page before saving.');
    });
  }

  /// Shows every word on the page so the user can tap the ones to hide.
  Future<void> _pickWords() => _guard(() async {
        final (w, h, lines) = await recognizeWordLines(_cur.shown, _script);
        final words = [for (final l in lines) ...l.words];
        if (words.isEmpty) {
          _msg('No text found on this page. Use Mask box.');
          return;
        }
        if (!mounted) return;
        final boxes = await Navigator.push<List<Box>>(
            context,
            MaterialPageRoute(
                builder: (_) => PickWordsPage(image: _cur.shown, imageWidth: w, imageHeight: h, words: words)));
        if (boxes != null && boxes.isNotEmpty) _addMaskBoxes(w, h, boxes);
      });

  /// Adds a diagonal text watermark or a logo picture, faded, on this page or all pages.
  Future<void> _watermark() async {
    final text = TextEditingController(text: 'CONFIDENTIAL');
    var opacity = 0.25;
    var allPages = true;
    var useLogo = false;
    Color color = Colors.grey;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(t('addWatermark')),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              SegmentedButton<bool>(
                segments: [
                  ButtonSegment(value: false, label: Text(t('textTool'))),
                  ButtonSegment(value: true, label: Text(t('logoPicture'))),
                ],
                selected: {useLogo},
                onSelectionChanged: (v) => set(() => useLogo = v.first),
              ),
              if (!useLogo) ...[
                TextField(controller: text, decoration: InputDecoration(labelText: t('textTool'))),
                Wrap(spacing: 8, children: [
                  for (final c in [Colors.grey, Colors.red, Colors.blue, Colors.black])
                    ChoiceChip(
                      label: const SizedBox(width: 12),
                      backgroundColor: c,
                      selectedColor: c,
                      shape: CircleBorder(side: BorderSide(width: color == c ? 3 : 0)),
                      selected: color == c,
                      onSelected: (_) => set(() => color = c),
                    ),
                ]),
              ],
              Row(children: [
                Text(t('strength')),
                Expanded(
                    child: Slider(
                        min: 0.1, max: 0.6, value: opacity, onChanged: (v) => set(() => opacity = v))),
              ]),
              SwitchListTile(
                  dense: true,
                  title: Text(t('allPages')),
                  value: allPages,
                  onChanged: (v) => set(() => allPages = v)),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(t('cancel'))),
            FilledButton(
              onPressed: () {
                if (!useLogo && text.text.trim().isEmpty) return;
                Navigator.pop(ctx, true);
              },
              child: Text(t('add')),
            ),
          ],
        ),
      ),
    );
    final label = text.text.trim();
    text.dispose();
    if (ok != true) return;
    await _guard(() async {
      late Uint8List png;
      late double aspect;
      if (useLogo) {
        final f = await ImagePicker().pickImage(source: ImageSource.gallery);
        if (f == null) return;
        final logo = await decodeImageFromList(await File(f.path).readAsBytes());
        final rec = ui.PictureRecorder();
        ui.Canvas(rec).drawImage(
            logo, Offset.zero, Paint()..color = Colors.white.withValues(alpha: opacity));
        png = await _pngOf(rec.endRecording(), logo.width, logo.height);
        aspect = logo.height / logo.width;
      } else {
        final tp = TextPainter(
          text: TextSpan(
              text: label,
              style: TextStyle(
                  color: color.withValues(alpha: opacity), fontSize: 120, fontWeight: FontWeight.bold)),
          textDirection: TextDirection.ltr,
        )..layout();
        // Turn the text 45 degrees; the picture is the box around it.
        final side = ((tp.width + tp.height) * math.sqrt1_2).ceil();
        final rec = ui.PictureRecorder();
        final canvas = ui.Canvas(rec)
          ..translate(side / 2, side / 2)
          ..rotate(-math.pi / 4);
        tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
        png = await _pngOf(rec.endRecording(), side, side);
        aspect = 1;
      }
      for (final p in allPages ? _pages : [_cur]) {
        var fw = useLogo ? 0.4 : 0.8;
        var h = fw * aspect / p.aspect; // overlay height as a fraction of the page
        if (h > 0.9) {
          fw *= 0.9 / h;
          h = 0.9;
        }
        p.overlays.add(PageOverlay(png, (1 - fw) / 2, (1 - h) / 2, fw, aspect, watermark: true));
      }
      setState(() => _selOverlay = null);
    });
  }

  void _removeWatermarks() {
    var n = 0;
    for (final p in _pages) {
      final before = p.overlays.length;
      p.overlays.removeWhere((o) => o.watermark);
      n += before - p.overlays.length;
    }
    setState(() => _selOverlay = null);
    _msg(n == 0 ? 'No watermark to remove' : 'Removed $n watermark(s) from all pages');
  }

  Future<void> _sign() async {
    final c = SignatureController(
        penStrokeWidth: 4, penColor: Colors.black, exportPenColor: Colors.black);
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(t('drawSignature')),
        content: Container(
          decoration: BoxDecoration(border: Border.all()),
          child: Signature(controller: c, width: 280, height: 140, backgroundColor: Colors.white),
        ),
        actions: [
          TextButton(onPressed: c.clear, child: Text(t('clear'))),
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(t('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(t('add'))),
        ],
      ),
    );
    if (ok == true && c.isNotEmpty) {
      final png = await c.toPngBytes();
      c.dispose();
      if (png != null) _addOverlay(png, await _aspectOf(png), 0.35);
    } else {
      c.dispose();
    }
  }

  Future<void> _addText() async {
    final tc = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(t('addText')),
        content: TextField(controller: tc, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(t('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(context, tc.text), child: Text(t('add'))),
        ],
      ),
    );
    tc.dispose();
    if (text == null || text.trim().isEmpty) return;
    final tp = TextPainter(
      text: TextSpan(text: text, style: const TextStyle(color: Colors.black, fontSize: 64)),
      textDirection: TextDirection.ltr,
    )..layout();
    final rec = ui.PictureRecorder();
    tp.paint(ui.Canvas(rec), Offset.zero);
    final w = tp.width.ceil(), h = tp.height.ceil();
    _addOverlay(await _pngOf(rec.endRecording(), w, h), h / w, 0.4);
  }

  Future<void> _highlight() async {
    final rec = ui.PictureRecorder();
    ui.Canvas(rec).drawRect(const Rect.fromLTWH(0, 0, 600, 80),
        Paint()..color = const Color(0x66FFEB3B));
    _addOverlay(await _pngOf(rec.endRecording(), 600, 80), 80 / 600, 0.5);
  }

  Future<void> _save() async {
    if (_busy) return;
    await _guard(() async {
      if (_pages.isEmpty) throw StateError('Add at least one page');
      final docName = _name.text.trim().isEmpty ? 'Scan' : _name.text.trim();
      final docFolder = widget.doc?.folder ?? widget.folder;

      final jpgs = <Uint8List>[];
      final saves = <PageSave>[];
      var pixelsChanged = widget.doc == null || _pages.length != widget.doc!.pages;
      for (final p in _pages) {
        if (p.turns != 0 ||
            p.filter != PageFilter.original ||
            p.brightness.abs() >= 0.005 ||
            (p.contrast - 1.0).abs() >= 0.005 ||
            p.overlays.isNotEmpty) {
          pixelsChanged = true;
        }
        p.base = p.turns == 0 ? p.base : await rotateTurns(p.base, p.turns);
        p.turns = 0;
        final full = await applyFilterAndAdjust(
          p.base,
          p.filter,
          brightness: p.brightness,
          contrast: p.contrast,
        );
        final jpg = p.overlays.isEmpty ? full : await bakeOverlays(full, p.overlays);
        jpgs.add(jpg);
        saves.add(PageSave(jpg, base: p.base, filter: p.filter, overlays: p.overlays));
      }

      // Reuse existing OCR only when editing an existing doc with no pixel/mask changes.
      final existingOcr = (!pixelsChanged && widget.doc != null) ? Store.loadOcr(widget.doc!) : null;

      // 1. Always persist the edited document safely BEFORE running optional OCR.
      var savedDoc = await Store.save(
        existing: widget.doc,
        name: docName,
        folder: docFolder,
        pages: saves,
        ocr: existingOcr,
        text: existingOcr?.map((p) => p.text).join('\n\n') ?? '',
      );

      if (_runOcr) {
        if (!mounted) return;
        savedDoc = await _runOcrAndUpdate(savedDoc, docName, docFolder, saves, jpgs);
      }

      if (!mounted) return;
      await exportDialog(context, savedDoc);
      if (!mounted) return;
      Navigator.pop(context, savedDoc);
    });
  }

  Future<ScanDoc> _runOcrAndUpdate(
    ScanDoc baseDoc,
    String docName,
    String docFolder,
    List<PageSave> saves,
    List<Uint8List> jpgs,
  ) async {
    while (mounted) {
      final status = ValueNotifier<String>(
        t('ocrProgress').replaceAll('{current}', '1').replaceAll('{total}', '${jpgs.length}'),
      );
      final progress = ValueNotifier<double?>(null);
      var cancelled = false;

      if (!mounted) break;
      showModalBottomSheet<void>(
        context: context,
        isDismissible: false,
        enableDrag: false,
        backgroundColor: Colors.transparent,
        builder: (_) => ValueListenableBuilder<String>(
          valueListenable: status,
          builder: (_, s, _) => ValueListenableBuilder<double?>(
            valueListenable: progress,
            builder: (_, pVal, _) => ProgressSheet(
              title: t('makeSearchableTitle'),
              status: s,
              progress: pVal,
              cancelLabel: t('cancel'),
              onCancel: () {
                cancelled = true;
                if (mounted) Navigator.of(context, rootNavigator: true).pop();
              },
            ),
          ),
        ),
      );

      var sheetOpen = true;
      void closeSheet() {
        if (sheetOpen && !cancelled && mounted) {
          Navigator.of(context, rootNavigator: true).pop();
        }
        sheetOpen = false;
      }

      try {
        final ocr = await recognizePages(
          jpgs,
          _script,
          onProgress: (cur, tot) {
            status.value = t('ocrProgress')
                .replaceAll('{current}', '$cur')
                .replaceAll('{total}', '$tot');
            progress.value = tot > 0 ? cur / tot : null;
          },
          isCancelled: () => cancelled,
        );
        closeSheet();
        if (cancelled) return baseDoc;
        return await Store.save(
          existing: baseDoc,
          name: docName,
          folder: docFolder,
          pages: saves,
          ocr: ocr,
          text: ocr.map((p) => p.text).join('\n\n'),
        );
      } catch (e) {
        closeSheet();
        if (cancelled || !mounted) return baseDoc;
        final retry = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(t('ocrFailedTitle')),
            content: Text('$e'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(t('saveWithoutOcr')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(t('retry')),
              ),
            ],
          ),
        );
        if (retry != true) return baseDoc;
      } finally {
        status.dispose();
        progress.dispose();
      }
    }
    return baseDoc;
  }

  static const _surface = Color(0xFF19212D);
  static const _accent = Color(0xFF86B5FF);
  static const _fg = Color(0xFFF4F6FA);
  static const _fgMuted = Color(0xFFB6C0CE);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: editorGraphiteCanvas,
      appBar: AppBar(
        backgroundColor: editorGraphiteCanvas,
        foregroundColor: _fg,
        leading: IconButton(
          tooltip: t('close'),
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => _filterMode ? _cancelFilterMode() : Navigator.pop(context),
        ),
        title: TextField(
          controller: _name,
          style: const TextStyle(color: _fg, fontSize: 17, fontWeight: FontWeight.w600),
          decoration: InputDecoration(
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            filled: false,
            hintText: t('name'),
            hintStyle: const TextStyle(color: _fgMuted),
          ),
        ),
        actions: [
          IconButton(
            tooltip: t('undo'),
            icon: const Icon(Icons.undo_rounded),
            onPressed: _busy || _undoStack.isEmpty ? null : _undo,
          ),
          IconButton(
            tooltip: t('redo'),
            icon: const Icon(Icons.redo_rounded),
            onPressed: _busy || _redoStack.isEmpty ? null : _redo,
          ),
          if (!_filterMode)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: IconButton(
                tooltip: t('save'),
                icon: const Icon(Icons.check_rounded, color: Color(0xFF5ADBC1)),
                onPressed: _busy || _pages.isEmpty ? null : _save,
              ),
            ),
        ],
      ),
      body: _pages.isEmpty
          ? Center(
              child: _busy
                  ? const CircularProgressIndicator(color: _accent)
                  : Text(t('noPages'), style: const TextStyle(color: _fgMuted)),
            )
          : Column(
              children: [
                if (_busy)
                  const LinearProgressIndicator(
                    minHeight: 2,
                    backgroundColor: _surface,
                    valueColor: AlwaysStoppedAnimation(_accent),
                  ),
                Expanded(
                  child: Stack(
                    alignment: Alignment.bottomCenter,
                    children: [
                      _preview(),
                      if (_comparingOriginal)
                        Positioned(
                          top: 12,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.72),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              t('pOriginal'),
                              style: const TextStyle(color: _fg, fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ),
                      Positioned(
                        bottom: 10,
                        child: GestureDetector(
                          onTap: _openPageTray,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                            decoration: BoxDecoration(
                              color: const Color(0xCC19212D),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
                            ),
                            child: Text(
                              '${_sel + 1}/${_pages.length}',
                              style: const TextStyle(
                                color: _fg,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_filterMode) _filterTray() else _normalBar(),
              ],
            ),
    );
  }

  Widget _preview() {
    final p = _cur;
    final displayBytes = _comparingOriginal ? p.prev : p.shown;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 42),
      child: LayoutBuilder(
        builder: (_, box) {
          var w = box.maxWidth;
          var h = w * p.aspect;
          if (h > box.maxHeight) {
            h = box.maxHeight;
            w = h / p.aspect;
          }
          return GestureDetector(
            behavior: HitTestBehavior.translucent,
            onLongPressStart: (_) => setState(() => _comparingOriginal = true),
            onLongPressEnd: (_) => setState(() => _comparingOriginal = false),
            onHorizontalDragEnd: (d) {
              if (_selOverlay != null) return;
              final v = d.primaryVelocity ?? 0;
              final n = v < -300 ? _sel + 1 : (v > 300 ? _sel - 1 : _sel);
              if (n != _sel && n >= 0 && n < _pages.length) {
                setState(() {
                  _sel = n;
                  _selOverlay = null;
                });
                if (_filterMode) _warmFilterThumbs(_cur);
              }
            },
            child: InteractiveViewer(
              maxScale: 5,
              child: Center(
                child: SizedBox(
                  width: w,
                  height: h,
                  child: Stack(
                    clipBehavior: Clip.hardEdge,
                    children: [
                      Positioned.fill(
                        child: Image.memory(displayBytes, fit: BoxFit.fill, gaplessPlayback: true),
                      ),
                      if (!_comparingOriginal)
                        for (var i = 0; i < p.overlays.length; i++)
                          Positioned(
                            left: p.overlays[i].fx * w,
                            top: p.overlays[i].fy * h,
                            width: p.overlays[i].fw * w,
                            height: p.overlays[i].fw * w * p.overlays[i].aspect,
                            child: GestureDetector(
                              onTap: () => setState(() => _selOverlay = i),
                              onPanUpdate: (d) => setState(() {
                                final o = p.overlays[i];
                                o.fx = (o.fx + d.delta.dx / w).clamp(0.0, 1 - o.fw);
                                o.fy = (o.fy + d.delta.dy / h).clamp(0.0, 1 - o.fw * o.aspect * w / h);
                                _selOverlay = i;
                              }),
                              child: Container(
                                decoration: _selOverlay == i
                                    ? BoxDecoration(border: Border.all(color: _accent, width: 1.5))
                                    : null,
                                child: Image.memory(p.overlays[i].png, fit: BoxFit.fill),
                              ),
                            ),
                          ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _normalBar() {
    final p = _cur;
    final o = _selOverlay != null && _selOverlay! < p.overlays.length
        ? p.overlays[_selOverlay!]
        : null;
    return SafeArea(
      top: false,
      child: Container(
        color: _surface,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (o != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: Colors.white.withValues(alpha: 0.08))),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _barAction(Icons.zoom_in_rounded, t('bigger'), () {
                      setState(() => o.fw = (o.fw + 0.05).clamp(0.05, 1.0 - o.fx));
                    }),
                    _barAction(Icons.zoom_out_rounded, t('smaller'), () {
                      setState(() => o.fw = (o.fw - 0.05).clamp(0.05, 1.0));
                    }),
                    if (o.mask) ...[
                      _barAction(Icons.height_rounded, t('taller'), () {
                        setState(() => o.aspect = (o.aspect + 0.03).clamp(0.02, 3.0));
                      }),
                      _barAction(Icons.compress_rounded, t('shorter'), () {
                        setState(() => o.aspect = (o.aspect - 0.03).clamp(0.02, 3.0));
                      }),
                    ],
                    _barAction(Icons.delete_outline_rounded, t('remove'), () {
                      _pushUndo();
                      setState(() {
                        p.overlays.remove(o);
                        _selOverlay = null;
                      });
                    }),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _barAction(Icons.crop_rounded, t('crop'), _cropPage),
                  _barAction(Icons.auto_awesome_outlined, t('filters'), _enterFilterMode),
                  _barAction(Icons.rotate_right_rounded, t('rotateShort'), () {
                    _pushUndo();
                    _rotate();
                  }),
                  _barAction(Icons.draw_outlined, t('markUp'), _openMarkupSheet),
                  _barAction(Icons.more_horiz_rounded, t('more'), _openMoreSheet),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _filterTray() {
    final p = _cur;
    final pageKey = '${identityHashCode(p.prev)}_${p.revision}';
    final filterLabels = {
      PageFilter.original: t('pOriginal'),
      PageFilter.magic: t('filterEnhance'),
      PageFilter.grayscale: t('pGray'),
      PageFilter.blackWhite: t('filterBW'),
      PageFilter.clean: t('filterClean'),
    };

    return SafeArea(
      top: false,
      child: Container(
        color: _surface,
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                if (_pages.length > 1)
                  PopupMenuButton<bool>(
                    initialValue: _filterAll,
                    onSelected: (v) => setState(() => _filterAll = v),
                    itemBuilder: (_) => [
                      PopupMenuItem(value: false, child: Text(t('thisPageOnly'))),
                      PopupMenuItem(value: true, child: Text('${t('allPages')} (${_pages.length})')),
                    ],
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _filterAll ? '${t('allPages')} (${_pages.length})' : t('thisPageOnly'),
                            style: const TextStyle(color: _fg, fontSize: 12, fontWeight: FontWeight.w500),
                          ),
                          const SizedBox(width: 4),
                          const Icon(Icons.arrow_drop_down_rounded, size: 18, color: _fg),
                        ],
                      ),
                    ),
                  ),
                const Spacer(),
                Text(
                  t('holdToCompare'),
                  style: const TextStyle(color: _fgMuted, fontSize: 12),
                ),
              ],
            ),
            const SizedBox(height: 10),

            if (_showAdjust) ...[
              Row(
                children: [
                  SizedBox(
                    width: 82,
                    child: Text(t('brightness'), style: const TextStyle(color: _fg, fontSize: 12)),
                  ),
                  Expanded(
                    child: Slider(
                      value: p.brightness,
                      min: -0.4,
                      max: 0.4,
                      onChanged: (v) => setState(() => p.brightness = v),
                      onChangeEnd: (_) => _guard(() async {
                        for (final target in _filterAll ? _pages : [p]) {
                          target.brightness = p.brightness;
                          await _refreshShown(target);
                        }
                        if (mounted) setState(() {});
                      }),
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  SizedBox(
                    width: 82,
                    child: Text(t('contrast'), style: const TextStyle(color: _fg, fontSize: 12)),
                  ),
                  Expanded(
                    child: Slider(
                      value: p.contrast,
                      min: 0.6,
                      max: 1.6,
                      onChanged: (v) => setState(() => p.contrast = v),
                      onChangeEnd: (_) => _guard(() async {
                        for (final target in _filterAll ? _pages : [p]) {
                          target.contrast = p.contrast;
                          await _refreshShown(target);
                        }
                        if (mounted) setState(() {});
                      }),
                    ),
                  ),
                  TextButton(
                    onPressed: () => _guard(() async {
                      for (final target in _filterAll ? _pages : [p]) {
                        target.brightness = 0.0;
                        target.contrast = 1.0;
                        await _refreshShown(target);
                      }
                      if (mounted) setState(() {});
                    }),
                    child: Text(t('reset')),
                  ),
                ],
              ),
            ] else
              SizedBox(
                height: 102,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: PageFilter.values.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (_, i) {
                    final f = PageFilter.values[i];
                    final selected = p.filter == f;
                    final thumb = _filterThumbs['${pageKey}_${f.name}'] ?? p.prev;
                    return Semantics(
                      selected: selected,
                      button: true,
                      label: filterLabels[f],
                      child: InkWell(
                        onTap: _busy ? null : () => _setFilter(f),
                        borderRadius: BorderRadius.circular(8),
                        child: SizedBox(
                          width: 66,
                          child: Column(
                            children: [
                              Stack(
                                alignment: Alignment.topRight,
                                children: [
                                  Container(
                                    width: 64,
                                    height: 76,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: selected ? _accent : Colors.white.withValues(alpha: 0.16),
                                        width: selected ? 2 : 1,
                                      ),
                                    ),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(6.5),
                                      child: Image.memory(
                                        thumb,
                                        fit: BoxFit.cover,
                                        cacheWidth: 140,
                                        gaplessPlayback: true,
                                      ),
                                    ),
                                  ),
                                  if (selected)
                                    Container(
                                      margin: const EdgeInsets.all(4),
                                      width: 18,
                                      height: 18,
                                      decoration: const BoxDecoration(
                                        color: _accent,
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(Icons.check_rounded, size: 12, color: Color(0xFF0A1424)),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 5),
                              Text(
                                filterLabels[f]!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: selected ? _accent : _fgMuted,
                                  fontSize: 12,
                                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),

            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _barAction(Icons.rotate_left_rounded, t('leftShort'), () => _rotate(3)),
                ),
                Expanded(
                  child: _barAction(Icons.rotate_right_rounded, t('rightShort'), _rotate),
                ),
                Expanded(
                  child: _barAction(
                    Icons.tune_rounded,
                    t('adjust'),
                    () => setState(() => _showAdjust = !_showAdjust),
                    active: _showAdjust,
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _busy ? null : _acceptFilterMode,
                  style: FilledButton.styleFrom(
                    backgroundColor: _accent,
                    foregroundColor: const Color(0xFF0A1424),
                    minimumSize: const Size(84, 44),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                  ),
                  child: Text(t('done'), style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _barAction(IconData icon, String label, VoidCallback? onTap, {bool active = false}) {
    final color = onTap == null ? const Color(0xFF5A6577) : (active ? _accent : _fg);
    return InkWell(
      onTap: _busy ? null : onTap,
      borderRadius: BorderRadius.circular(10),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 52, minHeight: 48),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 22, color: color),
              const SizedBox(height: 3),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w500),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openMarkupSheet() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(leading: const Icon(Icons.draw_outlined), title: Text(t('sign')), onTap: () { Navigator.pop(ctx); _pushUndo(); _sign(); }),
            ListTile(leading: const Icon(Icons.text_fields_rounded), title: Text(t('addText')), onTap: () { Navigator.pop(ctx); _pushUndo(); _addText(); }),
            ListTile(leading: const Icon(Icons.highlight_outlined), title: Text(t('highlight')), onTap: () { Navigator.pop(ctx); _pushUndo(); _highlight(); }),
            ListTile(leading: const Icon(Icons.visibility_off_outlined), title: Text(t('maskBox')), onTap: () { Navigator.pop(ctx); _pushUndo(); _addMask(); }),
            ListTile(leading: const Icon(Icons.manage_search_rounded), title: Text(t('smartMask')), onTap: () { Navigator.pop(ctx); _pushUndo(); _smartMask(); }),
            ListTile(leading: const Icon(Icons.touch_app_outlined), title: Text(t('pickWords')), onTap: () { Navigator.pop(ctx); _pushUndo(); _pickWords(); }),
            ListTile(leading: const Icon(Icons.edit_note_rounded), title: Text(t('editText')), onTap: () { Navigator.pop(ctx); _pushUndo(); _editText(); }),
            ListTile(leading: const Icon(Icons.branding_watermark_outlined), title: Text(t('addWatermark')), onTap: () { Navigator.pop(ctx); _pushUndo(); _watermark(); }),
            if (_pages.any((p) => p.overlays.any((o) => o.watermark)))
              ListTile(leading: const Icon(Icons.hide_image_outlined), title: Text(t('removeWatermark')), onTap: () { Navigator.pop(ctx); _pushUndo(); _removeWatermarks(); }),
          ],
        ),
      ),
    );
  }

  void _openMoreSheet() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              ListTile(leading: const Icon(Icons.view_carousel_outlined), title: Text(t('reorderPagesTitle')), onTap: () { Navigator.pop(ctx); _openPageTray(); }),
              ListTile(leading: const Icon(Icons.screen_rotation_rounded), title: Text(t('rotateAll')), onTap: () { Navigator.pop(ctx); _pushUndo(); _rotateAll(); }),
              ListTile(leading: const Icon(Icons.document_scanner_outlined), title: Text(t('scanCamera')), onTap: () { Navigator.pop(ctx); _scanMore(); }),
              ListTile(leading: const Icon(Icons.photo_camera_outlined), title: Text(t('camera')), onTap: () { Navigator.pop(ctx); _takePhoto(); }),
              ListTile(leading: const Icon(Icons.photo_library_outlined), title: Text(t('fromGallery')), onTap: () { Navigator.pop(ctx); _gallery(); }),
              ListTile(leading: const Icon(Icons.folder_open_outlined), title: Text(t('fromDrive')), onTap: () { Navigator.pop(ctx); _files(); }),
              const Divider(),
              SwitchListTile(
                title: Text(t('makeSearchableTitle')),
                subtitle: Text(t('makeSearchableSub')),
                value: _runOcr,
                onChanged: (v) {
                  setState(() => _runOcr = v);
                  setSheet(() {});
                },
              ),
              if (_runOcr)
                ListTile(
                  title: Text(t('textLanguage')),
                  subtitle: Text(_script.label),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () async {
                    final picked = await showDialog<OcrScript>(
                      context: ctx,
                      builder: (dCtx) => SimpleDialog(
                        title: Text(t('textLanguage')),
                        children: [
                          for (final s in OcrScript.values)
                            SimpleDialogOption(onPressed: () => Navigator.pop(dCtx, s), child: Text(s.label)),
                        ],
                      ),
                    );
                    if (picked != null) {
                      await saveOcrScript(picked);
                      if (mounted) setState(() => _script = picked);
                      setSheet(() {});
                    }
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _openPageTray() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('${_pages.length} ${t('pagesWord')}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                    PopupMenuButton<VoidCallback>(
                      icon: const Icon(Icons.add_photo_alternate_outlined),
                      tooltip: t('addPages'),
                      onSelected: (f) {
                        Navigator.pop(ctx);
                        f();
                      },
                      itemBuilder: (_) => [
                        PopupMenuItem(value: _scanMore, child: Text(t('scanCamera'))),
                        PopupMenuItem(value: _takePhoto, child: Text(t('camera'))),
                        PopupMenuItem(value: _gallery, child: Text(t('fromGallery'))),
                        PopupMenuItem(value: _files, child: Text(t('fromDrive'))),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 112,
                  child: ReorderableListView.builder(
                    scrollDirection: Axis.horizontal,
                    itemCount: _pages.length,
                    onReorderItem: (o, n) {
                      setState(() {
                        final cur = _cur;
                        _pages.insert(n, _pages.removeAt(o));
                        _sel = _pages.indexOf(cur);
                      });
                      setSheet(() {});
                    },
                    itemBuilder: (_, i) => GestureDetector(
                      key: ObjectKey(_pages[i]),
                      onTap: () {
                        setState(() {
                          _sel = i;
                          _selOverlay = null;
                        });
                        Navigator.pop(ctx);
                      },
                      child: Container(
                        width: 74,
                        margin: const EdgeInsets.only(right: 10),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: i == _sel ? _accent : Colors.grey.withValues(alpha: 0.4),
                            width: i == _sel ? 2.5 : 1,
                          ),
                        ),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: Image.memory(_pages[i].shown, fit: BoxFit.cover, cacheWidth: 148),
                            ),
                            if (_pages.length > 1)
                              Positioned(
                                top: 2,
                                right: 2,
                                child: GestureDetector(
                                  onTap: () {
                                    _pushUndo();
                                    setState(() {
                                      _pages.removeAt(i);
                                      _sel = _sel.clamp(0, _pages.length - 1);
                                      _selOverlay = null;
                                    });
                                    setSheet(() {});
                                  },
                                  child: Container(
                                    width: 22,
                                    height: 22,
                                    decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                                    child: const Icon(Icons.close_rounded, size: 14, color: Colors.white),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
