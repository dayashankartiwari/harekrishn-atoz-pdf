import 'dart:io';
import 'dart:ui' as ui;

import 'package:cunning_document_scanner/cunning_document_scanner.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'dart:math' as math;
import 'package:signature/signature.dart';

import 'imaging.dart';
import 'mask_match.dart';
import 'ocr.dart';
import 'pick_words_page.dart';
import 'pickers.dart';
import 'store.dart';

class _Page {
  _Page(this.base, this.shown, this.aspect, this.filter, List<PageOverlay> overlays)
      : overlays = [...overlays];

  Uint8List base; // after rotation, before filter
  Uint8List shown; // base with filter applied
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
  const EditPage({super.key, this.doc, this.initial = const [], this.folder = ''});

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
  OcrScript _script = OcrScript.latin;
  late final TextEditingController _name;

  @override
  void initState() {
    super.initState();
    final d = widget.doc;
    _name = TextEditingController(
        text: d?.name ?? 'Scan ${DateTime.now().toString().substring(0, 16)}');
    loadOcrScript().then((v) => mounted ? setState(() => _script = v) : null);
    _load(d != null ? Store.loadPages(d) : [for (final b in widget.initial) PageSave(b)]);
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _load(List<PageSave> saved) async {
    for (final s in saved) {
      final shown = await applyFilter(s.base, s.filter);
      _pages.add(_Page(s.base, shown, await _aspectOf(shown), s.filter, s.overlays));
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
        await _load([for (final b in jpgs) PageSave(b)]);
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
    final f = await ImagePicker().pickImage(source: ImageSource.camera);
    if (f != null) await _addJpgs(() => _normalizePaths([f.path]));
  }

  Future<void> _gallery() async {
    final f = await ImagePicker().pickMultiImage();
    await _addJpgs(() => _normalizePaths(f.map((x) => x.path).toList()));
  }

  Future<void> _files() => _addJpgs(() => pickFilesAsPages(context));

  _Page get _cur => _pages[_sel];

  Future<void> _setFilter(PageFilter f) => _guard(() async {
        final p = _cur;
        p.filter = f;
        p.shown = await applyFilter(p.base, f);
        setState(() {});
      });

  Future<void> _turn(_Page p) async {
    final before = p.aspect;
    final turned = [for (final o in p.overlays) await rotateOverlay(o, before)];
    p.overlays
      ..clear()
      ..addAll(turned);
    p.base = await rotate90(p.base);
    p.shown = await applyFilter(p.base, p.filter);
    p.aspect = await _aspectOf(p.shown);
  }

  Future<void> _rotate() => _guard(() async {
        await _turn(_cur);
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
          title: const Text('Mask these fields'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              for (final p in MaskPreset.values)
                CheckboxListTile(
                  dense: true,
                  title: Text(p.label),
                  value: presets.contains(p),
                  onChanged: (v) => set(() => v! ? presets.add(p) : presets.remove(p)),
                ),
              TextField(
                  controller: custom,
                  decoration: const InputDecoration(
                      labelText: 'Also hide these words', helperText: 'Separate with commas')),
              const SizedBox(height: 8),
              Row(children: [
                const Expanded(child: Text('Keep last digits visible')),
                DropdownButton<int>(
                  value: keep,
                  items: [for (final n in [0, 2, 4]) DropdownMenuItem(value: n, child: Text('$n'))],
                  onChanged: (v) => set(() => keep = v!),
                ),
              ]),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Find and mask')),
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
          title: const Text('Add watermark'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('Text')),
                  ButtonSegment(value: true, label: Text('Logo picture')),
                ],
                selected: {useLogo},
                onSelectionChanged: (v) => set(() => useLogo = v.first),
              ),
              if (!useLogo) ...[
                TextField(controller: text, decoration: const InputDecoration(labelText: 'Text')),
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
                const Text('Strength'),
                Expanded(
                    child: Slider(
                        min: 0.1, max: 0.6, value: opacity, onChanged: (v) => set(() => opacity = v))),
              ]),
              SwitchListTile(
                  dense: true,
                  title: const Text('All pages'),
                  value: allPages,
                  onChanged: (v) => set(() => allPages = v)),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                if (!useLogo && text.text.trim().isEmpty) return;
                Navigator.pop(ctx, true);
              },
              child: const Text('Add'),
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
        title: const Text('Draw signature'),
        content: Container(
          decoration: BoxDecoration(border: Border.all()),
          child: Signature(controller: c, width: 280, height: 140, backgroundColor: Colors.white),
        ),
        actions: [
          TextButton(onPressed: c.clear, child: const Text('Clear')),
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Add')),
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
    final t = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Add text'),
        content: TextField(controller: t, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, t.text), child: const Text('Add')),
        ],
      ),
    );
    t.dispose();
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
        final jpgs = <Uint8List>[
          for (final p in _pages) await bakeOverlays(p.shown, p.overlays)
        ];
        final saves = [
          for (var i = 0; i < _pages.length; i++)
            PageSave(jpgs[i],
                base: _pages[i].base, filter: _pages[i].filter, overlays: _pages[i].overlays)
        ];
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
        if (mounted) Navigator.pop(context, doc);
      });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _name,
          decoration: const InputDecoration(border: InputBorder.none, hintText: 'Name'),
        ),
        actions: [
          IconButton(
              tooltip: 'Save',
              icon: const Icon(Icons.check),
              onPressed: _busy ? null : _save),
        ],
      ),
      body: _pages.isEmpty
          ? Center(child: _busy ? const CircularProgressIndicator() : const Text('No pages'))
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
        return Center(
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
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(children: [
            for (final f in PageFilter.values)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  label: Text(const {
                    PageFilter.original: 'Original',
                    PageFilter.magic: 'Magic colour',
                    PageFilter.grayscale: 'Grayscale',
                    PageFilter.blackWhite: 'Black & white',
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
            _tool(Icons.rotate_right, 'Rotate page', _rotate),
            _tool(Icons.screen_rotation, 'Rotate all', _rotateAll),
            _tool(Icons.draw, 'Sign', _sign),
            _tool(Icons.text_fields, 'Text', _addText),
            _tool(Icons.highlight, 'Highlight', _highlight),
            _tool(Icons.hide_source, 'Mask box', _addMask),
            _tool(Icons.branding_watermark, 'Add watermark', _watermark),
            if (_pages.any((p) => p.overlays.any((o) => o.watermark)))
              _tool(Icons.hide_image, 'Remove watermark', _removeWatermarks),
            _tool(Icons.auto_fix_high, 'Smart mask', _smartMask),
            _tool(Icons.touch_app, 'Pick words', _pickWords),
            if (o != null) ...[
              _tool(Icons.zoom_in, 'Bigger', () => setState(() => o.fw = (o.fw + 0.05).clamp(0.05, 1.0 - o.fx))),
              _tool(Icons.zoom_out, 'Smaller', () => setState(() => o.fw = (o.fw - 0.05).clamp(0.05, 1.0))),
              if (o.mask) ...[
                _tool(Icons.height, 'Taller', () => setState(() => o.aspect = (o.aspect + 0.03).clamp(0.02, 3.0))),
                _tool(Icons.compress, 'Shorter', () => setState(() => o.aspect = (o.aspect - 0.03).clamp(0.02, 3.0))),
              ],
              _tool(Icons.layers_clear, 'Remove', () => setState(() {
                    p.overlays.remove(o);
                    _selOverlay = null;
                  })),
            ],
            _tool(Icons.delete_outline, 'Delete page', () {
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
          title: const Text('Recognise text (OCR, searchable PDF)'),
          value: _runOcr,
          onChanged: (v) => setState(() => _runOcr = v),
        ),
        if (_runOcr)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(children: [
              const Text('Text language  '),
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
            tooltip: 'Add pages',
            onSelected: (f) => f(),
            itemBuilder: (_) => [
              PopupMenuItem(value: _scanMore, child: const Text('Scan with camera')),
              PopupMenuItem(value: _takePhoto, child: const Text('Take photo (full quality)')),
              PopupMenuItem(value: _gallery, child: const Text('From gallery')),
              PopupMenuItem(value: _files, child: const Text('From Drive / Files')),
            ],
          ),
        ]),
      );
}
