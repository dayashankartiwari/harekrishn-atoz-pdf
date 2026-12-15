import 'dart:io';
import 'dart:ui' as ui;

import 'package:cunning_document_scanner/cunning_document_scanner.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'dart:math' as math;
import 'package:signature/signature.dart';

import 'camera_page.dart';
import 'crop_flow.dart';
import 'crop_page.dart';
import 'export_dialog.dart';
import 'imaging.dart';
import 'l10n.dart';
import 'mask_match.dart';
import 'ocr.dart';
import 'pick_words_page.dart';
import 'pickers.dart';
import 'store.dart';

class _Page {
  _Page(this.base, this.prev, this.shown, this.aspect, this.filter, List<PageOverlay> overlays)
      : overlays = [...overlays];

  Uint8List base; // full size, before the pending turns and the filter
  int turns = 0; // pending clockwise quarter turns, applied to the full size at save
  Uint8List prev; // small copy of base with the turns applied
  Uint8List shown; // prev with filter applied (what the screen shows)
  double aspect; // height / width
  PageFilter filter;
  final List<PageOverlay> overlays;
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
  const EditPage({super.key, this.doc, this.initial = const [], this.folder = '', this.startTool = '', this.cleanLook = false});

  /// New photos start with the Clean filter (white, even paper). One tap on Original undoes it.
  final bool cleanLook;

  final String startTool; // sign, text, mask, watermark, rotate or crop: opens that tool at once

  final ScanDoc? doc;
  final List<Uint8List> initial; // already normalised page JPGs
  final String folder;

  @override
  State<EditPage> createState() => _EditPageState();
}

class _EditPageState extends State<EditPage> {
  final List<_Page> _pages = [];
  int _sel = 0;
  int? _selOverlay;
  bool _busy = false;
  bool _runOcr = true;
  bool _filterAll = true; // filters go to every page unless switched to this page only
  OcrScript _script = OcrScript.latin;
  late final TextEditingController _name;

  @override
  void initState() {
    super.initState();
    final d = widget.doc;
    _name = TextEditingController(
        text: d?.name ?? 'Scan ${DateTime.now().toString().substring(0, 16)}');
    loadOcrScript().then((v) => mounted ? setState(() => _script = v) : null);
    _load(d != null ? Store.loadPages(d) : [for (final b in widget.initial) PageSave(b, filter: widget.cleanLook ? PageFilter.clean : PageFilter.original)]).then((_) {
      if (!mounted || _pages.isEmpty) return;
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
      }
    });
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
        await _load([for (final b in jpgs) PageSave(b, filter: widget.cleanLook ? PageFilter.clean : PageFilter.original)]);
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
    if (paths == null || paths.isEmpty) return;
    await _addJpgs(() async => cropFlow(context, await _normalizePaths(paths)));
  }

  Future<void> _gallery() async {
    final f = await ImagePicker().pickMultiImage();
    if (f.isEmpty) return;
    await _addJpgs(() async => cropFlow(context, await _normalizePaths(f.map((x) => x.path).toList())));
  }

  Future<void> _files() => _addJpgs(
      () => pickFilesAsPages(context, cropImages: (pics) => cropFlow(context, pics)));

  _Page get _cur => _pages[_sel];

  Future<void> _setFilter(PageFilter f) => _guard(() async {
        for (final p in _filterAll ? _pages : [_cur]) {
          p.filter = f;
          p.shown = await applyFilter(p.prev, f);
        }
        setState(() {});
      });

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
    }
    p.shown = await applyFilter(p.prev, p.filter);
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

  Future<void> _save() => _guard(() async {
        if (_pages.isEmpty) throw StateError('Add at least one page');
        // Full size work happens once, here: turns, filter, then the items placed on the page.
        final jpgs = <Uint8List>[];
        final saves = <PageSave>[];
        for (final p in _pages) {
          p.base = await rotateTurns(p.base, p.turns);
          p.turns = 0;
          final full = await applyFilter(p.base, p.filter);
          final jpg = await bakeOverlays(full, p.overlays);
          jpgs.add(jpg);
          saves.add(PageSave(jpg, base: p.base, filter: p.filter, overlays: p.overlays));
        }
        final ocr = _runOcr ? await recognizePages(jpgs, _script) : null;
        final doc = await Store.save(
          existing: widget.doc,
          name: _name.text.trim().isEmpty ? 'Scan' : _name.text.trim(),
          folder: widget.doc?.folder ?? widget.folder,
          pages: saves,
          ocr: ocr,
          // Without OCR there is no text. Old text could still hold words that are now masked.
          text: ocr?.map((p) => p.text).join('\n\n') ?? '',
        );
        // The tick also puts a copy on the phone: the dialog offers Save to phone and Share.
        if (mounted) await exportDialog(context, doc);
        if (mounted) Navigator.pop(context, doc);
      });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _name,
          decoration: InputDecoration(border: InputBorder.none, hintText: t('name')),
        ),
        actions: [
          IconButton(
              tooltip: t('save'),
              icon: const Icon(Icons.check),
              onPressed: _busy ? null : _save),
        ],
      ),
      body: _pages.isEmpty
          ? Center(child: _busy ? const CircularProgressIndicator() : Text(t('noPages')))
          : Column(children: [
              if (_busy) const LinearProgressIndicator(),
              Expanded(child: _preview()),
              _toolbar(),
              _strip(),
            ]),
    );
  }

  Widget _preview() {
    final p = _cur;
    return Padding(
      padding: const EdgeInsets.all(8),
      child: LayoutBuilder(builder: (_, box) {
        var w = box.maxWidth;
        var h = w * p.aspect;
        if (h > box.maxHeight) {
          h = box.maxHeight;
          w = h / p.aspect;
        }
        return GestureDetector(
          behavior: HitTestBehavior.translucent,
          // Swipe left for the next page, right for the previous one.
          onHorizontalDragEnd: (d) {
            final v = d.primaryVelocity ?? 0;
            final n = v < -300 ? _sel + 1 : (v > 300 ? _sel - 1 : _sel);
            if (n != _sel && n >= 0 && n < _pages.length) setState(() { _sel = n; _selOverlay = null; });
          },
          child: Center(
          child: SizedBox(
            width: w,
            height: h,
            child: Stack(clipBehavior: Clip.hardEdge, children: [
              Positioned.fill(child: Image.memory(p.shown, fit: BoxFit.fill, gaplessPlayback: true)),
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
                          ? BoxDecoration(border: Border.all(color: Colors.indigo))
                          : null,
                      child: Image.memory(p.overlays[i].png, fit: BoxFit.fill),
                    ),
                  ),
                ),
            ]),
          ),
          ),
        );
      }),
    );
  }

  Widget _toolbar() {
    final p = _cur;
    final o = _selOverlay != null && _selOverlay! < p.overlays.length
        ? p.overlays[_selOverlay!]
        : null;
    return Material(
      elevation: 2,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
          child: SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: true, label: Text(t('filterAll'))),
              ButtonSegment(value: false, label: Text(t('thisPageOnly'))),
            ],
            selected: {_filterAll},
            onSelectionChanged: (v) => setState(() => _filterAll = v.first),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(children: [
            for (final f in PageFilter.values)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  label: Text({
                    PageFilter.original: t('pOriginal'),
                    PageFilter.magic: t('pMagic'),
                    PageFilter.grayscale: t('pGray'),
                    PageFilter.blackWhite: t('pBW'),
                    PageFilter.clean: t('pClean'),
                  }[f]!),
                  selected: p.filter == f,
                  onSelected: _busy ? null : (_) => _setFilter(f),
                ),
              ),
          ]),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            _tool(Icons.crop, t('crop'), _cropPage),
            _tool(Icons.rotate_left, t('rotateLeft'), () => _rotate(3)),
            _tool(Icons.rotate_right, t('rotateRight'), _rotate),
            _tool(Icons.screen_rotation, t('rotateAll'), _rotateAll),
            _tool(Icons.draw, t('sign'), _sign),
            _tool(Icons.text_fields, t('textTool'), _addText),
            _tool(Icons.highlight, t('highlight'), _highlight),
            _tool(Icons.hide_source, t('maskBox'), _addMask),
            _tool(Icons.branding_watermark, t('addWatermark'), _watermark),
            if (_pages.any((p) => p.overlays.any((o) => o.watermark)))
              _tool(Icons.hide_image, t('removeWatermark'), _removeWatermarks),
            _tool(Icons.auto_fix_high, t('smartMask'), _smartMask),
            _tool(Icons.touch_app, t('pickWords'), _pickWords),
            _tool(Icons.edit_note, t('editText'), _editText),
            if (o != null) ...[
              _tool(Icons.zoom_in, t('bigger'), () => setState(() => o.fw = (o.fw + 0.05).clamp(0.05, 1.0 - o.fx))),
              _tool(Icons.zoom_out, t('smaller'), () => setState(() => o.fw = (o.fw - 0.05).clamp(0.05, 1.0))),
              if (o.mask) ...[
                _tool(Icons.height, t('taller'), () => setState(() => o.aspect = (o.aspect + 0.03).clamp(0.02, 3.0))),
                _tool(Icons.compress, t('shorter'), () => setState(() => o.aspect = (o.aspect - 0.03).clamp(0.02, 3.0))),
              ],
              _tool(Icons.layers_clear, t('remove'), () => setState(() {
                    p.overlays.remove(o);
                    _selOverlay = null;
                  })),
            ],
            _tool(Icons.delete_outline, t('deletePage'), () {
              setState(() {
                _pages.removeAt(_sel);
                _sel = _sel.clamp(0, _pages.isEmpty ? 0 : _pages.length - 1);
                _selOverlay = null;
              });
            }),
          ]),
        ),
        SwitchListTile(
          dense: true,
          title: Text(t('ocrTitle')),
          value: _runOcr,
          onChanged: (v) => setState(() => _runOcr = v),
        ),
        if (_runOcr)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(children: [
              Text('${t('textLanguage')}  '),
              DropdownButton<OcrScript>(
                value: _script,
                items: [for (final o in OcrScript.values) DropdownMenuItem(value: o, child: Text(o.label))],
                onChanged: (v) {
                  setState(() => _script = v!);
                  saveOcrScript(v!);
                },
              ),
            ]),
          ),
      ]),
    );
  }

  Widget _tool(IconData icon, String label, VoidCallback onTap) => TextButton.icon(
      onPressed: _busy ? null : onTap, icon: Icon(icon), label: Text(label));

  Widget _strip() => SizedBox(
        height: 92,
        child: Row(children: [
          Expanded(
            child: ReorderableListView.builder(
              scrollDirection: Axis.horizontal,
              buildDefaultDragHandles: true,
              itemCount: _pages.length,
              onReorderItem: (o, n) => setState(() {
                final cur = _cur;
                _pages.insert(n, _pages.removeAt(o));
                _sel = _pages.indexOf(cur);
              }),
              itemBuilder: (_, i) => GestureDetector(
                key: ObjectKey(_pages[i]),
                onTap: () => setState(() {
                  _sel = i;
                  _selOverlay = null;
                }),
                child: Container(
                  width: 64,
                  margin: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    border: Border.all(
                        color: i == _sel ? Colors.indigo : Colors.grey, width: i == _sel ? 3 : 1),
                  ),
                  child: Image.memory(_pages[i].shown, fit: BoxFit.cover, cacheWidth: 128),
                ),
              ),
            ),
          ),
          PopupMenuButton<VoidCallback>(
            icon: const Icon(Icons.add_photo_alternate),
            tooltip: t('addPages'),
            onSelected: (f) => f(),
            itemBuilder: (_) => [
              PopupMenuItem(value: _scanMore, child: Text(t('scanCamera'))),
              PopupMenuItem(value: _takePhoto, child: Text(t('camera'))),
              PopupMenuItem(value: _gallery, child: Text(t('fromGallery'))),
              PopupMenuItem(value: _files, child: Text(t('fromDrive'))),
            ],
          ),
        ]),
      );
}
