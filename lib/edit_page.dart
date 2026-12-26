import 'dart:async' show unawaited;
import 'dart:io';
import 'dart:ui' as ui;

import 'package:cunning_document_scanner/cunning_document_scanner.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';

import 'dart:math' as math;
import 'package:flutter/services.dart' show Clipboard, ClipboardData;

import 'text_box.dart';
import 'camera_page.dart';
import 'crop_page.dart';
import 'design/menu_row.dart';
import 'design/progress_sheet.dart';
import 'doc_detect.dart';
import 'screens/import_session.dart';
import 'screens/multi_page_review.dart'
    show LastPageAction, MultiPageReviewScreen, showLastPageDialog;
import 'screens/done_page.dart';
import 'screens/save_pdf_sheet.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'convert/convert_tools.dart';
import 'refine.dart';
import 'summarize.dart';
import 'translate_page.dart';
import 'design/n_sheet.dart';
import 'design/n_widgets.dart';
import 'design/sf_icons.dart';
import 'design/tokens.dart' show AppTokens, shouldReduceMotion;
import 'imaging.dart';
import 'l10n.dart';
import 'mask_match.dart';
import 'ocr.dart';
import 'pdf_builder.dart';
import 'pick_words_page.dart';
import 'pickers.dart';
import 'signatures.dart';
import 'lock.dart' show deviceAuth;
import 'export_dialog.dart' show deliverFiles;
import 'store.dart';
import 'design/glass_surface.dart' show showGlassSheet;

class _Page {
  _Page(
    this.base,
    this.prev,
    this.shown,
    this.aspect,
    this.filter,
    List<PageOverlay> overlays, {
    this.id,
    this.title,
    this.sourcePath,
    this.cropQuad,
    this.brightness = 0.0,
    this.contrast = 1.0,
    this.revision = 0,
  }) : overlays = [...overlays];

  String? id;
  String? title;
  String? sourcePath;
  Quad? cropQuad;
  Uint8List base; // full size, before the pending turns and the filter
  int turns =
      0; // pending clockwise quarter turns, applied to the full size at save
  Uint8List prev; // small copy of base with the turns applied
  Uint8List
  shown; // prev with filter & adjustments applied (what the screen shows)
  double aspect; // height / width
  PageFilter filter;
  double brightness;
  double contrast;
  int revision;
  Uint8List? origin; // the picture before the first Refine or Size step, for Revert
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
          PageOverlay(
            o.png,
            o.fx,
            o.fy,
            o.fw,
            o.aspect,
            mask: o.mask,
            watermark: o.watermark,
            text: o.text,
            renderW: o.renderW,
          ),
      ],
      id: id,
      title: title,
      sourcePath: sourcePath,
      cropQuad: cropQuad,
      brightness: brightness,
      contrast: contrast,
      revision: revision,
    );
    c.turns = turns;
    c.origin = origin;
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
    this.initialIndex = 0,
    this.returnPagesOnPop = false,
    this.returnToCropOnBack = false,
    this.filtersLanding = false,
    this.proceedToReviewOnDone = false,
    this.folder = '',
    this.startTool = '',
    this.cleanLook = false,
    this.initialName,
    this.revealScan = false,
  });

  /// Shows a scan line sweeping down the first page, from the photo to the cleaned page.
  final bool revealScan;

  /// Name suggested by the smart scanner for a new document.
  final String? initialName;

  /// New photos start with the Clean filter (white, even paper). One tap on Original undoes it.
  final bool cleanLook;

  final String startTool; // sign, text, mask, watermark, rotate or crop: opens that tool at once

  final ScanDoc? doc;
  final List<Uint8List> initial; // already normalised page JPGs
  final List<PreparedEditorPage> preloaded;
  final int initialIndex;
  final bool returnPagesOnPop;
  final bool returnToCropOnBack;
  final bool filtersLanding;
  final bool proceedToReviewOnDone;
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

  // Words of each page, read in the background so tapping Edit text is instant.
  final Map<String, (int, int, List<TextLineOfWords>)> _linesCache = {};
  late bool _reveal = widget.revealScan;

  String _linesKey(_Page p) => '${identityHashCode(p)}_${p.revision}';

  // Type on the page: the lines found by OCR are tapped and edited in place.
  bool _textMode = false;
  _Page? _textPage;
  List<TextLineOfWords> _lines = [];
  int _linesW = 1, _linesH = 1;
  int? _lineEditing;
  final Map<int, String> _lineEdits = {};
  // Look of the typed text: size (1 = size of the old line), colour (null = colour of the old
  // text), bold, serif and alignment (0 left, 1 centre, 2 right).
  double _tSize = 1.0;
  Color? _tColor;
  bool _tBold = false, _tSerif = false;
  int _tAlign = 0;
  final TextEditingController _inlineCtrl = TextEditingController();
  final FocusNode _inlineFocus = FocusNode();

  // Draw a signature straight on the page. Points are fractions of the page size.
  bool _signMode = false;
  final List<List<Offset>> _sigStrokes = [];
  Color _penColor = Colors.black;
  double _penFrac = 0.006; // pen width as a fraction of the page width
  bool _busy = false;
  bool _firstLoad = true;
  bool _tiltTip = false;
  bool _navigating = false;
  bool _deleting = false;
  final bool _runOcr = false; // OCR is opt-in ("Make PDF searchable") so ordinary saves are fast & crash-safe
  bool _filterAll =
      false; // default edits to this page; user can switch to All pages
  bool _filterMode = false;
  bool _showAdjust = false;
  bool _comparingOriginal = false;
  final Map<String, Uint8List> _filterThumbs = {};
  (List<_Page>, int)? _filterSnapshot;
  OcrScript _script = OcrScript.latin;
  late final TextEditingController _name;
  final TransformationController _zoomCtrl = TransformationController();
  Offset? _doubleTapPos;

  @override
  void initState() {
    super.initState();
    final d = widget.doc;
    _name = TextEditingController(
      text:
          d?.name ??
          widget.initialName ??
          'Scan ${DateTime.now().toString().substring(0, 16)}',
    );
    loadOcrScript().then((v) {
      if (!mounted) return;
      setState(() => _script = v);
    });
    if (widget.preloaded.isNotEmpty) {
      for (final p in widget.preloaded) {
        final page = _Page(
          p.base,
          p.preview,
          p.shown,
          p.aspect,
          p.filter,
          p.overlays,
          id: p.id,
          title: p.title,
          sourcePath: p.sourcePath,
          cropQuad: p.cropQuad,
          brightness: p.brightness,
          contrast: p.contrast,
          revision: p.revision,
        );
        page.turns = p.turns;
        _pages.add(page);
      }
      _sel = widget.initialIndex.clamp(0, _pages.length - 1);
      if (widget.filtersLanding) {
        _filterMode = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _pages.isNotEmpty) _warmFilterThumbs(_cur);
        });
      }
      if (widget.startTool.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _runStartTool());
      }
    } else {
      (d != null
              ? Store.loadPagesAsync(d)
              : Future.value([
                  for (final b in widget.initial)
                    PageSave(
                      b,
                      filter: widget.cleanLook
                          ? PageFilter.clean
                          : PageFilter.original,
                    ),
                ]))
          .then(_load)
          .then((_) {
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
      case 'stamp':
        _addStamp();
      case 'mask':
        _addMask();
      case 'watermark':
        _watermark();
      case 'rotate':
        _rotate();
      case 'highlight':
        _highlight();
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
    _zoomCtrl.dispose();
    _inlineCtrl.dispose();
    _inlineFocus.dispose();
    _name.dispose();
    super.dispose();
  }

  List<PreparedEditorPage> _exportPreparedPages() => [
    for (final p in _pages)
      PreparedEditorPage(
        id: p.id,
        title: p.title,
        sourcePath: p.sourcePath,
        base: p.base,
        preview: p.prev,
        shown: p.shown,
        aspect: p.aspect,
        filter: p.filter,
        cropQuad: p.cropQuad,
        brightness: p.brightness,
        contrast: p.contrast,
        turns: p.turns,
        revision: p.revision,
        overlays: p.overlays,
      ),
  ];

  void _resetZoom() {
    _zoomCtrl.value = Matrix4.identity();
  }

  void _toggleDoubleTapZoom() {
    final scale = _zoomCtrl.value.getMaxScaleOnAxis();
    if (scale > 1.05) {
      _resetZoom();
      return;
    }
    final pos = _doubleTapPos ?? Offset.zero;
    const z = 2.4;
    _zoomCtrl.value = Matrix4.identity()
      ..translateByDouble(-pos.dx * (z - 1), -pos.dy * (z - 1), 0, 1)
      ..scaleByDouble(z, z, 1, 1);
  }

  Future<void> _switchToReviewWithAddedPage() async {
    await _gallery();
    if (!mounted || _pages.length <= 1) return;
    final saved = await Navigator.pushReplacement<ScanDoc?, ScanDoc?>(
      context,
      MaterialPageRoute(
        builder: (_) => MultiPageReviewScreen(
          initialPages: _exportPreparedPages(),
          doc: widget.doc,
          folder: widget.folder,
          initialName: _name.text.trim(),
        ),
      ),
    );
    if (saved != null && mounted) {
      Navigator.pop(context, saved);
    }
  }

  Future<void> _deleteCurrentPage() async {
    if (_busy || _deleting || _pages.isEmpty) return;
    _deleting = true;
    try {
      if (_pages.length <= 1) {
        final action = await showLastPageDialog(context);
        if (!mounted) return;
        switch (action) {
          case LastPageAction.addPage:
            await _gallery();
          case LastPageAction.discard:
            if (widget.returnPagesOnPop) {
              Navigator.pop(context, <PreparedEditorPage>[]);
            } else {
              Navigator.pop(context, null);
            }
          case LastPageAction.cancel || null:
            break;
        }
        return;
      }

      final sure = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(t('deletePage')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(t('cancel'))),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(t('delete'), style: const TextStyle(color: Color(0xFFE5484D))),
            ),
          ],
        ),
      );
      if (sure != true || !mounted) return;
      _pushUndo();
      final removedAt = _sel;
      setState(() {
        _pages.removeAt(removedAt);
        _sel = removedAt >= _pages.length ? _pages.length - 1 : removedAt;
        _selOverlay = null;
        _resetZoom();
      });
      if (_filterMode) _warmFilterThumbs(_cur);

      final messenger = ScaffoldMessenger.of(context);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: Text(t('pageDeleted')),
          action: SnackBarAction(label: t('undo'), onPressed: _undo),
        ),
      );
    } finally {
      _deleting = false;
    }
  }

  Future<void> _load(List<PageSave> saved) async {
    for (final s in saved) {
      final prev = await makeFastPreview(s.base);
      final shown = await applyFilter(prev, s.filter);
      _pages.add(
        _Page(
          s.base,
          prev,
          shown,
          await _aspectOf(shown),
          s.filter,
          s.overlays,
        ),
      );
    }
    _firstLoad = false;
    if (mounted) setState(() {});
    unawaited(_checkTilt());
  }

  /// Shows the Straighten tip when the text of the page is clearly tilted.
  Future<void> _checkTilt() async {
    if (_pages.isEmpty) return;
    final a = await tiltOf(_cur.prev);
    if (mounted && a.abs() >= 1.5) setState(() => _tiltTip = true);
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

  Future<void> _addJpgs(Future<List<Uint8List>> Function() job) =>
      _guard(() async {
        final jpgs = await job();
        if (jpgs.isEmpty) return;
        await _load([
          for (final b in jpgs) PageSave(b, filter: PageFilter.original),
        ]);
        setState(() => _sel = _pages.length - 1);
      });

  Future<List<Uint8List>> _normalizePaths(List<String> paths) async => [
    for (final p in paths) await normalizeImage(await File(p).readAsBytes()),
  ];

  Future<void> _scanMore() async {
    final r = await CunningDocumentScanner.scanDocuments(
      scannerSource: ScannerSource.cameraAndGallery,
    );
    if (r != null) await _addJpgs(() => _normalizePaths(r.images));
  }

  Future<void> _takePhoto() async {
    final paths = await Navigator.push<List<String>>(
      context,
      MaterialPageRoute(builder: (_) => const CameraPage()),
    );
    if (paths == null || paths.isEmpty || !mounted) return;
    await _addJpgs(() => _normalizePaths(paths));
  }

  Future<void> _gallery() async {
    final f = await ImagePicker().pickMultiImage();
    if (f.isEmpty || !mounted) return;
    await _addJpgs(() => _normalizePaths(f.map((x) => x.path).toList()));
  }

  Future<void> _files() => _addJpgs(() => pickFilesAsPages(context));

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

  Future<void> _acceptFilterMode() async {
    if (_navigating) return;
    if (_filterSnapshot != null) {
      _undoStack.add(_filterSnapshot!);
      if (_undoStack.length > 20) _undoStack.removeAt(0);
      _redoStack.clear();
      _filterSnapshot = null;
    }
    if (widget.returnPagesOnPop) {
      _navigating = true;
      Navigator.pop(context, _exportPreparedPages());
      return;
    }
    if (widget.proceedToReviewOnDone) {
      await _save();
      return;
    }
    if (widget.filtersLanding && _pages.length == 1) {
      // One page: Done goes straight to the save sheet. No second screen to press Save on.
      await _save();
      return;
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
    final pageKey = '${p.id}_${p.revision}';
    final allCached = PageFilter.values.every(
      (f) => _filterThumbs.containsKey('${pageKey}_${f.name}'),
    );
    if (allCached) return;
    final tiny = await makePreview(p.prev, 180);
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
      final turned = [
        for (final o in p.overlays) await rotateOverlay(o, before),
      ];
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

  TextStyle _lineStyle(double fontSize, Color color) => TextStyle(
    fontSize: fontSize,
    color: color,
    fontWeight: _tBold ? FontWeight.w700 : FontWeight.w400,
    fontFamily: _script == OcrScript.latin
        ? (_tSerif ? 'LibSerif' : 'LibSans')
        : null,
  );

  /// Picks Bold and Serif for the line [i] by drawing its text in all four Liberation styles and
  /// keeping the one that looks most like the dark and light pattern of the real line.
  Future<void> _matchFont(int i) async {
    if (_script != OcrScript.latin) return;
    final p = _textPage ?? _cur;
    final line = _lines[i];
    final text = line.words.map((x) => x.text).join(' ');
    if (text.trim().length < 3) return;
    final box = line.words.map((x) => x.box).reduce((a, b) => a.union(b));
    final (paper, ink) = await sampleLineColours(
      p.shown,
      box.left,
      box.top,
      box.right,
      box.bottom,
    );
    double lum(List<int> c) => 0.299 * c[0] + 0.587 * c[1] + 0.114 * c[2];
    final pl = lum(paper), il = lum(ink);
    if (pl - il < 40) return; // too faint to compare
    final bw = box.width.round().clamp(16, 1600),
        bh = box.height.round().clamp(8, 300);
    const gw = 80, gh = 12;

    // Average darkness (0 paper, 1 ink) of the box in a small gw x gh grid.
    List<double> grid(
      Uint8List rgba,
      int w,
      int h,
      int ox,
      int oy,
      double Function(int r, int g, int b) dark,
    ) {
      final sum = List<double>.filled(gw * gh, 0),
          n = List<int>.filled(gw * gh, 0);
      for (var y = 0; y < bh; y++) {
        for (var x = 0; x < bw; x++) {
          final px = ox + x, py = oy + y;
          if (px < 0 || py < 0 || px >= w || py >= h) continue;
          final k = (py * w + px) * 4;
          final c = (y * gh ~/ bh) * gw + (x * gw ~/ bw);
          sum[c] += dark(rgba[k], rgba[k + 1], rgba[k + 2]);
          n[c]++;
        }
      }
      return [
        for (var c = 0; c < sum.length; c++) n[c] == 0 ? 0 : sum[c] / n[c],
      ];
    }

    final shown = await decodeImageFromList(p.shown);
    final sd = await shown.toByteData(format: ui.ImageByteFormat.rawRgba);
    final sw = shown.width, sh = shown.height;
    shown.dispose();
    if (sd == null) return;
    final real = grid(
      sd.buffer.asUint8List(),
      sw,
      sh,
      box.left.round(),
      box.top.round(),
      (r, g, b) => ((pl - (0.299 * r + 0.587 * g + 0.114 * b)) / (pl - il))
          .clamp(0.0, 1.0),
    );

    var best = double.infinity;
    var bestBold = false, bestSerif = false;
    for (final bold in [false, true]) {
      for (final serif in [false, true]) {
        final tp = TextPainter(
          text: TextSpan(
            text: text,
            style: TextStyle(
              fontSize: bh * 0.8,
              color: const Color(0xFF000000),
              fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
              fontFamily: serif ? 'LibSerif' : 'LibSans',
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        if (tp.width < 1) continue;
        final rec = ui.PictureRecorder();
        final cv = ui.Canvas(rec);
        cv.drawRect(
          Rect.fromLTWH(0, 0, bw.toDouble(), bh.toDouble()),
          Paint()..color = const Color(0xFFFFFFFF),
        );
        cv.scale(bw / tp.width, 1); // same width as the real line
        tp.paint(cv, Offset(0, (bh - tp.height) / 2));
        final pic = rec.endRecording();
        final im = await pic.toImage(bw, bh);
        final cd = await im.toByteData(format: ui.ImageByteFormat.rawRgba);
        im.dispose();
        if (cd == null) continue;
        final cand = grid(
          cd.buffer.asUint8List(),
          bw,
          bh,
          0,
          0,
          (r, g, b) => 1 - (0.299 * r + 0.587 * g + 0.114 * b) / 255,
        );
        var diff = 0.0;
        for (var c = 0; c < cand.length; c++) {
          diff += (cand[c] - real[c]).abs();
        }
        if (diff < best) {
          best = diff;
          bestBold = bold;
          bestSerif = serif;
        }
      }
    }
    if (!mounted || _lineEditing != i) return;
    setState(() {
      _tBold = bestBold;
      _tSerif = bestSerif;
    });
  }

  /// Changes a line of text on the page: the old line is covered with the paper colour and the
  /// new text is drawn in the same place, size and ink colour. Works on printed text.
  Future<void> _editText() => _guard(() async {
    final p = _cur;
    final (w, h, lines) =
        _linesCache[_linesKey(p)] ?? await recognizeWordLines(p.shown, _script);
    if (lines.isEmpty) {
      _msg(t('noLines'));
      return;
    }
    if (!mounted) return;
    setState(() {
      _textMode = true;
      _signMode = false;
      _textPage = p;
      _lines = lines;
      _linesW = w;
      _linesH = h;
      _lineEditing = null;
      _lineEdits.clear();
      _selOverlay = null;
      _tSize = 1.0;
      _tColor = null;
      _tBold = false;
      _tSerif = false;
      _tAlign = 0;
    });
    _msg(t('tapLine'));
  });

  /// Puts [replacement] on the page in place of OCR line [i]: the old line is covered with the
  /// paper colour and the new text is drawn in the same place, size and ink colour.
  Future<void> _applyLineEdit(int i, String replacement) => _guard(() async {
    final p = _textPage ?? _cur;
    final line = _lines[i];
    final w = _linesW, h = _linesH;
    final box = line.words.map((x) => x.box).reduce((a, b) => a.union(b));
    final old = _lineEdits[i] ?? line.words.map((x) => x.text).join(' ');
    if (replacement == old) return;
    _pushUndo();
    _lineEdits[i] = replacement;
    final (paper, ink) = await sampleLineColours(
      p.shown,
      box.left,
      box.top,
      box.right,
      box.bottom,
    );
    const pad = 3.0;
    final cw = box.width + 2 * pad, ch = box.height + 2 * pad;
    p.overlays.add(
      PageOverlay(
        solidPng(paper[0], paper[1], paper[2]),
        (box.left - pad) / w,
        (box.top - pad) / h,
        cw / w,
        ch / cw,
      ),
    );
    final fontSize = box.height * 0.8 * _tSize;
    final tp = TextPainter(
      text: TextSpan(
        text: replacement,
        style: _lineStyle(
          fontSize,
          _tColor ?? Color.fromARGB(255, ink[0], ink[1], ink[2]),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final tw = math.max(1, tp.width.ceil()),
        th = math.max(1, math.max(box.height, tp.height).ceil());
    final rec = ui.PictureRecorder();
    tp.paint(ui.Canvas(rec), Offset(0, (th - tp.height) / 2));
    final png = await _pngOf(rec.endRecording(), tw, th);
    final left = switch (_tAlign) {
      1 => box.left + (box.width - tw) / 2,
      2 => box.right - tw,
      _ => box.left,
    }.clamp(0.0, w - 10.0);
    final top = box.top - (th - box.height) / 2;
    final maxW = w - left;
    final fw = (tw > maxW ? maxW : tw.toDouble()) / w;
    p.overlays.add(
      PageOverlay(png, left / w, math.max(0.0, top) / h, fw, th / tw),
    );
    p.revision++;
    setState(() {});
  });

  List<Widget> _textLayer(double w, double h) {
    final sx = w / _linesW, sy = h / _linesH;
    Rect rectOf(int i) {
      final b = _lines[i].words.map((x) => x.box).reduce((a, c) => a.union(c));
      return Rect.fromLTRB(
        b.left * sx,
        b.top * sy,
        b.right * sx,
        b.bottom * sy,
      );
    }

    final out = <Widget>[];
    for (var i = 0; i < _lines.length; i++) {
      if (_lineEditing == i) continue;
      out.add(
        Positioned.fromRect(
          rect: rectOf(i).inflate(2),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              _inlineCtrl.text =
                  _lineEdits[i] ?? _lines[i].words.map((x) => x.text).join(' ');
              setState(() => _lineEditing = i);
              _inlineFocus.requestFocus();
              _matchFont(i);
            },
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: _accent.withValues(alpha: 0.10),
                border: Border.all(color: _accent.withValues(alpha: 0.7)),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
        ),
      );
    }
    final e = _lineEditing;
    if (e != null) {
      final r = rectOf(e);
      final width = math.min(
        math.max(r.width + 60, 160.0),
        w - math.max(r.left - 4, 0),
      );
      out.add(
        Positioned(
          left: math.max(r.left - 4, 0),
          top: math.max(r.top - 4, 0),
          width: width,
          child: Material(
            color: Colors.white,
            elevation: 4,
            child: TextField(
              controller: _inlineCtrl,
              focusNode: _inlineFocus,
              autofocus: true,
              textAlign: switch (_tAlign) {
                1 => TextAlign.center,
                2 => TextAlign.right,
                _ => TextAlign.left,
              },
              style: _lineStyle(
                (r.height * 0.8 * _tSize).clamp(10.0, 60.0),
                _tColor ?? Colors.black,
              ),
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 4,
                  vertical: 4,
                ),
                border: OutlineInputBorder(
                  borderSide: BorderSide(color: _accent, width: 1.5),
                ),
              ),
              textInputAction: TextInputAction.done,
              onSubmitted: (v) {
                setState(() => _lineEditing = null);
                _applyLineEdit(e, v);
              },
            ),
          ),
        ),
      );
    }
    return out;
  }

  Widget _signLayer(double w, double h) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onPanStart: (d) => setState(
      () => _sigStrokes.add([
        Offset(d.localPosition.dx / w, d.localPosition.dy / h),
      ]),
    ),
    onPanUpdate: (d) => setState(
      () => _sigStrokes.last.add(
        Offset(d.localPosition.dx / w, d.localPosition.dy / h),
      ),
    ),
    child: CustomPaint(
      painter: _StrokesPainter(_sigStrokes, w, h, _penColor, _penFrac),
      size: Size(w, h),
    ),
  );

  /// Turns the strokes drawn on the page into a signature picture that can be moved and resized.
  Future<void> _finishSign() => _guard(() async {
    final strokes = _sigStrokes.where((s) => s.length > 1).toList();
    setState(() => _signMode = false);
    if (strokes.isEmpty) {
      _sigStrokes.clear();
      return;
    }
    final p = _cur;
    var minX = 1.0, minY = 1.0, maxX = 0.0, maxY = 0.0;
    for (final st in strokes) {
      for (final o in st) {
        minX = math.min(minX, o.dx);
        minY = math.min(minY, o.dy);
        maxX = math.max(maxX, o.dx);
        maxY = math.max(maxY, o.dy);
      }
    }
    const pad = 0.01;
    final l = (minX - pad).clamp(0.0, 1.0), tp = (minY - pad).clamp(0.0, 1.0);
    final r = (maxX + pad).clamp(0.0, 1.0), b = (maxY + pad).clamp(0.0, 1.0);
    const pw = 1000.0; // the page is drawn 1000 units wide
    final wpx = ((r - l) * pw).ceil().clamp(2, 4000);
    final hpx = ((b - tp) * pw * p.aspect).ceil().clamp(2, 4000);
    final rec = ui.PictureRecorder();
    final canvas = ui.Canvas(rec);
    final pen = Paint()
      ..color = _penColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = _penFrac * pw
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final st in strokes) {
      canvas.drawPath(
        _smoothPath(
          st,
          (o) => Offset((o.dx - l) * pw, (o.dy - tp) * pw * p.aspect),
        ),
        pen,
      );
    }
    final png = await _pngOf(rec.endRecording(), wpx, hpx);
    SignatureLibrary.save(png);
    _pushUndo();
    p.overlays.add(PageOverlay(png, l, tp, r - l, hpx / wpx));
    _selOverlay = p.overlays.length - 1;
    _sigStrokes.clear();
    p.revision++;
    setState(() {});
  });

  static const _penColors = [
    Colors.black,
    Color(0xFF1B2A6B),
    Color(0xFF1E6FD9),
    Color(0xFFD32F2F),
  ];

  /// Puts a saved or imported signature picture on the page, low on the right, ready to move.
  Future<void> _placeSignature(Uint8List png) async {
    final im = await decodeImageFromList(png);
    final aspect = im.height / im.width;
    im.dispose();
    final p = _cur;
    const fw = 0.36;
    final fy = (0.82 - fw * aspect * p.aspect).clamp(0.02, 0.9);
    _pushUndo();
    p.overlays.add(PageOverlay(png, 0.58, fy, fw, aspect));
    _selOverlay = p.overlays.length - 1;
    p.revision++;
    setState(() {
      _signMode = false;
      _sigStrokes.clear();
    });
  }

  Future<void> _pickSavedSignature() async {
    final files = await SignatureLibrary.list();
    if (!mounted) return;
    if (files.isEmpty) {
      _msg(t('sigNone'));
      return;
    }
    final picked = await showGlassSheet<File>(
      context: context,
      backgroundColor: _surface,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => GridView.count(
          crossAxisCount: 2,
          padding: const EdgeInsets.all(14),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 2,
          children: [
            for (final f in files)
              GestureDetector(
                onTap: () => Navigator.pop(ctx, f),
                onLongPress: () async {
                  await SignatureLibrary.delete(f);
                  files.remove(f);
                  setSheet(() {});
                  if (files.isEmpty && ctx.mounted) Navigator.pop(ctx);
                },
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  padding: const EdgeInsets.all(6),
                  child: Image.file(f, fit: BoxFit.contain),
                ),
              ),
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;
    await _guard(() async => _placeSignature(await picked.readAsBytes()));
  }

  Future<void> _signatureFromPhoto() async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (x == null || !mounted) return;
    await _guard(() async {
      final png = await signatureFromPhoto(
        await x.readAsBytes(),
        _penColor.toARGB32() & 0xFFFFFF,
      );
      if (png == null) {
        _msg(t('sigNoInk'));
        return;
      }
      await SignatureLibrary.save(png);
      await _placeSignature(png);
    });
  }

  /// Pen colour and thickness, saved signatures and a signature from a photo. Sits at the top of
  /// the page because signatures are usually drawn low on it.
  Widget _signPanel() => Positioned(
    left: 8,
    right: 8,
    top: 4,
    child: Material(
      color: _surface,
      borderRadius: BorderRadius.circular(14),
      elevation: 6,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 6, 8, 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                for (final c in _penColors)
                  GestureDetector(
                    onTap: () => setState(() => _penColor = c),
                    child: Container(
                      width: 26,
                      height: 26,
                      margin: const EdgeInsets.only(right: 8),
                      decoration: BoxDecoration(
                        color: c,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: _penColor == c ? _accent : Colors.white38,
                          width: _penColor == c ? 2.5 : 1,
                        ),
                      ),
                    ),
                  ),
                Expanded(
                  child: Slider(
                    value: _penFrac,
                    min: 0.003,
                    max: 0.014,
                    activeColor: _accent,
                    onChanged: (v) => setState(() => _penFrac = v),
                  ),
                ),
              ],
            ),
            Row(
              children: [
                IconButton(
                  tooltip: t('sigSaved'),
                  onPressed: _pickSavedSignature,
                  icon: SfIcon('sign', color: _fg),
                ),
                IconButton(
                  tooltip: t('sigPhoto'),
                  onPressed: _signatureFromPhoto,
                  icon: SfIcon('photos', color: _fg),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () => setState(_sigStrokes.clear),
                  child: Text(t('clear')),
                ),
                TextButton(
                  onPressed: () => setState(() {
                    _signMode = false;
                    _sigStrokes.clear();
                  }),
                  child: Text(t('cancel')),
                ),
                FilledButton(onPressed: _finishSign, child: Text(t('add'))),
              ],
            ),
          ],
        ),
      ),
    ),
  );

  /// Size, colour, bold, serif and alignment of the line being typed. Sits at the top of the page
  /// when the line is in the lower half, so it never covers the line.
  Widget _textPanel(int line) {
    final box = _lines[line].words
        .map((x) => x.box)
        .reduce((a, b) => a.union(b));
    final lowerHalf = (((box.top + box.bottom) / 2) / _linesH) > 0.5;
    const dots = [
      Color(0xFF111111),
      Color(0xFF1B2A6B),
      Color(0xFF1E6FD9),
      Color(0xFFD32F2F),
      Color(0xFF2E7D32),
      Color(0xFF616161),
    ];
    Widget dot(Color? c) => GestureDetector(
      onTap: () => setState(() => _tColor = c),
      child: Container(
        width: 26,
        height: 26,
        margin: const EdgeInsets.only(right: 8),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: c ?? _surface,
          shape: BoxShape.circle,
          border: Border.all(
            color: _tColor == c ? _accent : Colors.white38,
            width: _tColor == c ? 2.5 : 1,
          ),
        ),
        child: c == null
            ? Text(
                'A',
                style: TextStyle(
                  color: _fg,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              )
            : null,
      ),
    );
    Widget align(int v, IconData icon) => IconButton(
      visualDensity: VisualDensity.compact,
      onPressed: () => setState(() => _tAlign = v),
      icon: Icon(icon, size: 20, color: _tAlign == v ? _accent : _fg),
    );
    return Positioned(
      left: 8,
      right: 8,
      top: lowerHalf ? 4 : null,
      bottom: lowerHalf ? null : 4,
      child: NGlass(
        radius: 24,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Text(
                    t('textSize'),
                    style: TextStyle(color: _fg, fontSize: 12.5),
                  ),
                  Expanded(
                    child: Slider(
                      value: _tSize,
                      min: 0.6,
                      max: 2.0,
                      activeColor: _accent,
                      onChanged: (v) => setState(() => _tSize = v),
                    ),
                  ),
                  FilledButton(
                    onPressed: () {
                      final e = _lineEditing;
                      if (e == null) return;
                      setState(() => _lineEditing = null);
                      _applyLineEdit(e, _inlineCtrl.text);
                    },
                    child: Text(t('apply')),
                  ),
                ],
              ),
              Row(children: [dot(null), for (final c in dots) dot(c)]),
              Row(
                children: [
                  FilterChip(
                    label: Text(t('textBold')),
                    selected: _tBold,
                    onSelected: (v) => setState(() => _tBold = v),
                  ),
                  const SizedBox(width: 8),
                  FilterChip(
                    label: Text(t('textSerif')),
                    selected: _tSerif,
                    onSelected: (v) => setState(() => _tSerif = v),
                  ),
                  const Spacer(),
                  align(0, Icons.format_align_left_rounded),
                  align(1, Icons.format_align_center_rounded),
                  align(2, Icons.format_align_right_rounded),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _modeBar(String hint, List<Widget> actions) => Positioned(
    left: 12,
    right: 12,
    bottom: 4,
    child: Row(
      children: [
        Expanded(
          child: Text(
            hint,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white70, fontSize: 13),
          ),
        ),
        ...actions,
      ],
    ),
  );

  /// Crops the current page. Warns before discarding overlays if any exist.
  Future<void> _cropPage() async {
    final p = _cur;
    if (p.overlays.isNotEmpty) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(t('crop')),
          content: Text(t('cropClearsMarksWarn')),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(t('cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(t('continueBtn')),
            ),
          ],
        ),
      );
      if (proceed != true || !mounted) return;
    }
    final r = await Navigator.push<CropDecision>(
      context,
      MaterialPageRoute(builder: (_) => CropPage(image: p.prev)),
    );
    final q = r?.quad;
    if (q == null || r?.back == true) return;
    await _guard(() async {
      _pushUndo();
      p.overlays.clear();
      _selOverlay = null;
      var src = p.base;
      if (src.isEmpty && p.sourcePath != null) {
        src = await File(p.sourcePath!).readAsBytes();
      }
      if (src.isEmpty) src = p.prev;
      src = await normalizeImage(src);
      if (p.turns % 4 != 0) {
        src = await rotateTurns(src, p.turns % 4);
      }
      if (p.cropQuad != null && !p.cropQuad!.isFull) {
        src = await cropToQuad(src, p.cropQuad!);
      }
      p.base = await cropToQuad(src, q);
      p.cropQuad = null;
      p.turns = 0;
      p.prev = await makeFastPreview(p.base);
      p.shown = await applyFilterAndAdjust(
        p.prev,
        p.filter,
        brightness: p.brightness,
        contrast: p.contrast,
      );
      p.aspect = await _aspectOf(p.shown);
      p.revision++;
      if (_filterMode) _warmFilterThumbs(p);
      setState(() {});
    });
  }

  Future<void> _rotate([int times = 1]) => _guard(() async {
    await _turn(_cur, times);
    _selOverlay = null;
    setState(() {});
  });

  void _addOverlay(
    Uint8List png,
    double aspect,
    double fw, {
    bool mask = false,
  }) {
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
        _cur.overlays.add(
          PageOverlay(
            maskPng(),
            (r.left - pad) / w,
            (r.top - pad) / h,
            bw / w,
            bh / bw,
            mask: true,
          ),
        );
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
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final p in MaskPreset.values)
                  CheckboxListTile(
                    dense: true,
                    title: Text(t('mp${p.index + 1}')),
                    value: presets.contains(p),
                    onChanged: (v) =>
                        set(() => v! ? presets.add(p) : presets.remove(p)),
                  ),
                TextField(
                  controller: custom,
                  decoration: InputDecoration(
                    labelText: t('alsoHide'),
                    helperText: t('separateCommas'),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(child: Text(t('keepDigits'))),
                    DropdownButton<int>(
                      value: keep,
                      items: [
                        for (final n in [0, 2, 4])
                          DropdownMenuItem(value: n, child: Text('$n')),
                      ],
                      onChanged: (v) => set(() => keep = v!),
                    ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(t('cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(t('findAndMask')),
            ),
          ],
        ),
      ),
    );
    final words = custom.text.split(',');
    custom.dispose();
    if (ok != true) return;
    await _guard(() async {
      final (w, h, lines) = await recognizeWordLines(_cur.shown, _script);
      final boxes = findMaskBoxes(
        lines,
        rulesFor(presets, keepLast: keep, custom: words),
      );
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
        builder: (_) => PickWordsPage(
          image: _cur.shown,
          imageWidth: w,
          imageHeight: h,
          words: words,
        ),
      ),
    );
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
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SegmentedButton<bool>(
                  segments: [
                    ButtonSegment(value: false, label: Text(t('textTool'))),
                    ButtonSegment(value: true, label: Text(t('logoPicture'))),
                  ],
                  selected: {useLogo},
                  onSelectionChanged: (v) => set(() => useLogo = v.first),
                ),
                if (!useLogo) ...[
                  TextField(
                    controller: text,
                    decoration: InputDecoration(labelText: t('textTool')),
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final c in [
                        Colors.grey,
                        Colors.red,
                        Colors.blue,
                        Colors.black,
                      ])
                        ChoiceChip(
                          label: const SizedBox(width: 12),
                          backgroundColor: c,
                          selectedColor: c,
                          shape: CircleBorder(
                            side: BorderSide(width: color == c ? 3 : 0),
                          ),
                          selected: color == c,
                          onSelected: (_) => set(() => color = c),
                        ),
                    ],
                  ),
                ],
                Row(
                  children: [
                    Text(t('strength')),
                    Expanded(
                      child: Slider(
                        min: 0.1,
                        max: 0.6,
                        value: opacity,
                        onChanged: (v) => set(() => opacity = v),
                      ),
                    ),
                  ],
                ),
                SwitchListTile(
                  dense: true,
                  title: Text(t('allPages')),
                  value: allPages,
                  onChanged: (v) => set(() => allPages = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(t('cancel')),
            ),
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
        final logo = await decodeImageFromList(
          await File(f.path).readAsBytes(),
        );
        final rec = ui.PictureRecorder();
        ui.Canvas(rec).drawImage(
          logo,
          Offset.zero,
          Paint()..color = Colors.white.withValues(alpha: opacity),
        );
        png = await _pngOf(rec.endRecording(), logo.width, logo.height);
        aspect = logo.height / logo.width;
      } else {
        final tp = TextPainter(
          text: TextSpan(
            text: label,
            style: TextStyle(
              color: color.withValues(alpha: opacity),
              fontSize: 120,
              fontWeight: FontWeight.bold,
            ),
          ),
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
        var h =
            fw * aspect / p.aspect; // overlay height as a fraction of the page
        if (h > 0.9) {
          fw *= 0.9 / h;
          h = 0.9;
        }
        p.overlays.add(
          PageOverlay(
            png,
            (1 - fw) / 2,
            (1 - h) / 2,
            fw,
            aspect,
            watermark: true,
          ),
        );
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
    _msg(
      n == 0
          ? 'No watermark to remove'
          : 'Removed $n watermark(s) from all pages',
    );
  }

  Future<void> _sign() async {
    setState(() {
      _signMode = true;
      _textMode = false;
      _lineEditing = null;
      _selOverlay = null;
      _sigStrokes.clear();
    });
    _msg(t('drawSignature'));
  }

  static const _stamps = [
    ('PAID', Color(0xFF0E8A5F)),
    ('APPROVED', Color(0xFF2A55D6)),
    ('DRAFT', Color(0xFFC25E00)),
    ('CONFIDENTIAL', Color(0xFFC0392B)),
    ('COPY', Color(0xFF6B3FD0)),
    ('RECEIVED', Color(0xFF0E8A5F)),
    ('REJECTED', Color(0xFFC0392B)),
    ('URGENT', Color(0xFFC0392B)),
    ('VOID', Color(0xFF555555)),
  ];

  /// A stamp is a text box with a thick border, turned a little. After it is placed, the pencil button opens the
  /// same editor as Add text, so colour, size and turn can be changed.
  Future<void> _addStamp() async {
    var withDate = false;
    final picked = await showGlassSheet<(String, Color, bool)>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                NSheetTitle(t('stampTool')),
                GridView.count(
                  crossAxisCount: 3,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: 1.5,
                  children: [
                    for (final (name, color) in _stamps)
                      InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => Navigator.pop(ctx, (name, color, withDate)),
                        child: Container(
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: const Color(0xFFF6F8FE),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0xFFE3E9F7)),
                          ),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              border: Border.all(color: color, width: 2),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              name,
                              style: TextStyle(color: color, fontWeight: FontWeight.w900, fontSize: 11, letterSpacing: 0.5),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(t('stampAddDate')),
                  value: withDate,
                  onChanged: (v) => setSheet(() => withDate = v),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (picked == null || !mounted) return;
    final (name, color, date) = picked;
    final now = DateTime.now();
    final day = '${now.day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')}/${now.year}';
    final spec = TextBoxSpec(
      text: date ? '$name\n$day' : name,
      font: 'Bold',
      size: 44,
      color: color,
      border: TextBoxBorder.thick,
      borderColor: color,
      radius: 8,
      padding: 12,
      rotation: -8,
      opacity: 0.92,
    );
    final r = await renderTextBox(spec);
    if (!mounted) return;
    _pushUndo();
    setState(() {
      _cur.overlays.add(PageOverlay(r.png, 0.3, 0.4, r.pageFraction, r.aspect, text: spec, renderW: r.width));
      _selOverlay = _cur.overlays.length - 1;
    });
  }

  bool _textSheetOpen = false;

  Future<void> _addText({int? replaceIndex}) async {
    if (_textSheetOpen) return;
    _textSheetOpen = true;
    final TextBoxResult? res;
    try {
      res = await showTextBoxEditor(context, initial: _initialTextFor(replaceIndex), editing: _isEditingText(replaceIndex));
    } finally {
      _textSheetOpen = false;
    }
    await _applyText(res, replaceIndex);
  }

  TextBoxSpec? _initialTextFor(int? i) => _isEditingText(i) ? _cur.overlays[i!].text : null;

  bool _isEditingText(int? i) => i != null && i < _cur.overlays.length;

  Future<void> _applyText(TextBoxResult? res, int? replaceIndex) async {
    final editing = replaceIndex != null && replaceIndex < _cur.overlays.length;
    final prev = editing ? _cur.overlays[replaceIndex] : null;
    if (res == null || !mounted) return;
    final list = _cur.overlays;
    if (editing && prev != null) {
      switch (res.action) {
        case TextBoxAction.delete:
          _pushUndo();
          setState(() {
            list.removeAt(replaceIndex);
            _selOverlay = null;
          });
          return;
        case TextBoxAction.front:
          _pushUndo();
          setState(() {
            list.add(list.removeAt(replaceIndex));
            _selOverlay = list.length - 1;
          });
          return;
        case TextBoxAction.back:
          _pushUndo();
          setState(() {
            list.insert(0, list.removeAt(replaceIndex));
            _selOverlay = 0;
          });
          return;
        case TextBoxAction.copy:
          _pushUndo();
          setState(() {
            list.add(
              PageOverlay(
                prev.png,
                (prev.fx + 0.04).clamp(0.0, 1 - prev.fw),
                prev.fy + 0.03,
                prev.fw,
                prev.aspect,
                text: prev.text,
                renderW: prev.renderW,
              ),
            );
            _selOverlay = list.length - 1;
          });
          return;
        case TextBoxAction.save:
          break;
      }
    }
    if (res.spec.text.trim().isEmpty) return;
    final r = await renderTextBox(res.spec);
    if (!mounted) return;
    if (editing && prev != null) {
      _pushUndo();
      // The box keeps the size it has on the page, scaled by how much the picture grew or shrank.
      final fw = ((prev.renderW == null ? prev.fw : prev.fw * r.width / prev.renderW!)).clamp(0.05, 1.0).toDouble();
      setState(() {
        list[replaceIndex] = PageOverlay(
          r.png,
          prev.fx.clamp(0.0, 1 - fw),
          prev.fy,
          fw,
          r.aspect,
          mask: prev.mask,
          watermark: prev.watermark,
          text: res.spec,
          renderW: r.width,
        );
      });
    } else {
      setState(() {
        list.add(PageOverlay(r.png, 0.3, 0.4, r.pageFraction, r.aspect, text: res.spec, renderW: r.width));
        _selOverlay = list.length - 1;
      });
    }
  }

  Future<void> _highlight() async {
    final rec = ui.PictureRecorder();
    ui.Canvas(rec).drawRect(
      const Rect.fromLTWH(0, 0, 600, 80),
      Paint()..color = const Color(0x66FFEB3B),
    );
    _addOverlay(await _pngOf(rec.endRecording(), 600, 80), 80 / 600, 0.5);
  }

  Future<void> _save() async {
    if (_busy) return;
    if (_pages.isEmpty) {
      _msg('Add at least one page');
      return;
    }

    final isNew = widget.doc == null;
    SavePdfOptions? opts;
    DoneChoice? choice;
    if (isNew) {
      choice = await showDonePage(
        context,
        initialName: _name.text.trim().isEmpty ? 'Scan' : _name.text.trim(),
        thumbs: [for (final p in _pages) p.prev],
      );
      if (choice == null || !mounted) return;
      Store.freshIds.clear();
      opts = choice.toPdfOptions(_runOcr);
    }

    await _guard(() async {
      final docName =
          opts?.name ??
          (_name.text.trim().isEmpty ? 'Scan' : _name.text.trim());
      final docFolder = widget.doc?.folder ?? widget.folder;
      final useOcr = opts?.runOcr ?? _runOcr;

      final pdfBacked = widget.doc != null && widget.doc!.isPdfBacked;
      var pixelsChanged =
          widget.doc == null || _pages.length != widget.doc!.pages;
      for (final p in _pages) {
        if (p.turns != 0 ||
            (p.cropQuad != null && !p.cropQuad!.isFull) ||
            p.filter != PageFilter.original ||
            p.brightness.abs() >= 0.005 ||
            (p.contrast - 1.0).abs() >= 0.005 ||
            p.overlays.isNotEmpty) {
          pixelsChanged = true;
        }
      }

      // No-op save on a PDF-backed document: preserve original PDF bytes and hash intact.
      if (pdfBacked && !pixelsChanged && _undoStack.isEmpty && !useOcr) {
        final rawBytes = await widget.doc!.pdf.readAsBytes();
        final existingOcr = Store.loadOcr(widget.doc!);
        final savedDoc = await Store.save(
          existing: widget.doc,
          name: docName,
          folder: docFolder,
          pages: Store.loadPages(widget.doc!),
          ocr: existingOcr,
          text:
              existingOcr?.map((p) => p.text).join('\n\n') ?? widget.doc!.text,
          rawPdfBytes: rawBytes,
          sourceKind: 'pdf',
        );
        if (!mounted) return;
        Navigator.pop(context, savedDoc);
        return;
      }

      // If pixel/overlay edits were applied to a PDF-backed document, save a
      // separate flattened copy so the original selectable-text PDF stays intact.
      final saveTarget = pdfBacked ? null : widget.doc;
      final saveName = pdfBacked ? '$docName (edited)' : docName;

      final jpgs = <Uint8List>[];
      final saves = <PageSave>[];
      for (final p in _pages) {
        var base = p.base;
        if (base.isEmpty && p.sourcePath != null) {
          base = await File(p.sourcePath!).readAsBytes();
        }
        if (base.isEmpty) base = p.prev;
        base = await normalizeImage(base);
        if (p.turns % 4 != 0) {
          base = await rotateTurns(base, p.turns % 4);
        }
        if (p.cropQuad != null && !p.cropQuad!.isFull) {
          base = await cropToQuad(base, p.cropQuad!);
        }
        p.base = base;
        p.cropQuad = null;
        p.turns = 0;
        final full = await applyFilterAndAdjust(
          p.base,
          p.filter,
          brightness: p.brightness,
          contrast: p.contrast,
        );
        final jpg = p.overlays.isEmpty
            ? full
            : await bakeOverlays(full, p.overlays);
        final outJpg = switch (opts?.quality) {
          null || PdfQualityMode.original => jpg,
          PdfQualityMode.recommended => await compressForPdf(
            jpg,
            maxSide: 1800,
            quality: 84,
          ),
          PdfQualityMode.small => await compressForPdf(
            jpg,
            maxSide: 1300,
            quality: 72,
          ),
          PdfQualityMode.custom => await compressForPdf(
            jpg,
            maxSide: (opts!.customMaxBytes ?? 500000) < 300000 ? 1200 : 1600,
            quality: (opts.customMaxBytes ?? 500000) < 300000 ? 68 : 80,
          ),
        };
        jpgs.add(outJpg);
        saves.add(
          PageSave(
            outJpg,
            base: p.base,
            filter: p.filter,
            overlays: p.overlays,
          ),
        );
      }

      // Reuse existing OCR only when editing an existing doc with no pixel/mask changes.
      final existingOcr = (!pixelsChanged && saveTarget != null)
          ? Store.loadOcr(saveTarget)
          : null;

      // 1. Always persist the edited document safely BEFORE running optional OCR.
      var savedDoc = await Store.save(
        existing: saveTarget,
        name: saveName,
        folder: docFolder,
        pages: saves,
        ocr: existingOcr,
        text: existingOcr?.map((p) => p.text).join('\n\n') ?? '',
        pageSize: opts?.pageSize ?? PdfPageSizeMode.fit,
        marginMode: opts?.marginMode ?? PdfMarginMode.none,
        password: (opts != null && opts.password.isNotEmpty)
            ? opts.password
            : null,
      );

      if (useOcr) {
        if (!mounted) return;
        savedDoc = await _runOcrAndUpdate(
          savedDoc,
          docName,
          docFolder,
          saves,
          jpgs,
        );
      }

      if (!mounted) return;
      final c = choice;
      if (isNew && c != null) {
        final others = c.formats.difference({'pdf'});
        for (final f in others) {
          if (!mounted) return;
          switch (f) {
            case 'word':
              await convertScanPages(context, jpgs, docName, word: true);
            case 'text':
              await convertScanPages(context, jpgs, docName, word: false);
            case 'excel':
              await convertScanPagesToOffice(context, jpgs, docName, excel: true);
            case 'ppt':
              await convertScanPagesToOffice(context, jpgs, docName, excel: false);
            case 'jpg':
              final tmp = await getTemporaryDirectory();
              final files = <File>[];
              for (var i = 0; i < jpgs.length; i++) {
                final n = jpgs.length == 1 ? docName : '$docName page ${i + 1}';
                files.add(await File('${tmp.path}/${n.replaceAll(RegExp(r'[^A-Za-z0-9 _.-]'), '_')}.jpg').writeAsBytes(jpgs[i]));
              }
              await deliverFiles(context, files);
          }
        }
        if (!mounted) return;
        if (c.lock) {
          final problem = await deviceAuth('Lock $docName');
          if (problem == null) await Store.setLocked(savedDoc, true);
        }
        if (c.share) {
          await SharePlus.instance.share(ShareParams(files: [XFile(savedDoc.pdf.path, mimeType: 'application/pdf')]));
        }
        if (!c.pdf && !c.share) await Store.delete(savedDoc);
        if (!mounted) return;
        Navigator.of(context).popUntil((route) => route.isFirst);
        Store.showMyFiles.value++;
      } else {
        Navigator.pop(context, savedDoc);
      }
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
        t('ocrProgress')
            .replaceAll('{current}', '1')
            .replaceAll('{total}', '${jpgs.length}'),
      );
      final progress = ValueNotifier<double?>(null);
      var cancelled = false;

      if (!mounted) break;
      showGlassSheet<void>(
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

  AppTokens get _tk => AppTokens.of(context);
  Color get _surface => _tk.panel;
  Color get _accent => _tk.primary;
  Color get _fg => _tk.textPrimary;
  Color get _fgMuted => _tk.textSupporting;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop:
          !widget.returnPagesOnPop &&
          !widget.returnToCropOnBack &&
          (!_filterMode || widget.filtersLanding),
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (widget.returnToCropOnBack) {
          Navigator.pop(context, _exportPreparedPages());
        } else if (_filterMode && !widget.filtersLanding) {
          _cancelFilterMode();
        } else if (widget.returnPagesOnPop) {
          Navigator.pop(context, _exportPreparedPages());
        }
      },
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: PreferredSize(
          preferredSize: const Size.fromHeight(70),
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
              child: Row(
                children: [
                  NChipButton(
                    icon: Icons.arrow_back_rounded,
                    tooltip: t('close'),
                    onTap: () {
                      if (widget.returnToCropOnBack) {
                        Navigator.pop(context, _exportPreparedPages());
                      } else if (_filterMode && !widget.filtersLanding) {
                        _cancelFilterMode();
                      } else if (widget.returnPagesOnPop) {
                        Navigator.pop(context, _exportPreparedPages());
                      } else {
                        Navigator.pop(context);
                      }
                    },
                  ),
                  Expanded(child: _headerTitle()),
                  if (_pages.isNotEmpty) ...[
                  ],
                  if (_pages.isNotEmpty) ...[
                    NChipButton(
                      sf: 'swap',
                      tooltip: t('convertToTitle'),
                      onTap: _busy ? null : _openConvertSheet,
                    ),
                    const SizedBox(width: 8),
                  ],
                  NGradientButton(
                    label: _filterMode || widget.returnPagesOnPop
                        ? t('done')
                        : t('savePdf'),
                    onTap: _busy || _pages.isEmpty
                        ? null
                        : () {
                            if (_filterMode) {
                              _acceptFilterMode();
                            } else if (widget.returnPagesOnPop) {
                              Navigator.pop(context, _exportPreparedPages());
                            } else {
                              _save();
                            }
                          },
                  ),
                ],
              ),
            ),
          ),
        ),
        body: _pages.isEmpty
            ? Center(
                child: _busy || _firstLoad
                    ? CircularProgressIndicator(color: _accent)
                    : Text(t('noPages'), style: TextStyle(color: _fgMuted)),
              )
            : Column(
                children: [
                  if (_busy)
                    LinearProgressIndicator(
                      minHeight: 2,
                      backgroundColor: _surface,
                      valueColor: AlwaysStoppedAnimation(_accent),
                    ),
                  if (_undoStack.isNotEmpty || _redoStack.isNotEmpty)
                    Container(
                      height: 40,
                      color: _surface.withValues(alpha: 0.7),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          if (!widget.returnPagesOnPop && _pages.length == 1)
                            TextButton.icon(
                              onPressed: _busy
                                  ? null
                                  : _switchToReviewWithAddedPage,
                              icon: Icon(
                                Icons.add_photo_alternate_outlined,
                                size: 17,
                                color: _accent,
                              ),
                              label: Text(
                                t('addPage'),
                                style: TextStyle(color: _accent, fontSize: 13),
                              ),
                            ),
                          const Spacer(),
                          IconButton(
                            tooltip: t('undo'),
                            iconSize: 20,
                            color: _undoStack.isNotEmpty
                                ? _fg
                                : _fgMuted.withValues(alpha: 0.4),
                            icon: const Icon(Icons.undo_rounded),
                            onPressed: _busy || _undoStack.isEmpty
                                ? null
                                : _undo,
                          ),
                          IconButton(
                            tooltip: t('redo'),
                            iconSize: 20,
                            color: _redoStack.isNotEmpty
                                ? _fg
                                : _fgMuted.withValues(alpha: 0.4),
                            icon: const Icon(Icons.redo_rounded),
                            onPressed: _busy || _redoStack.isEmpty
                                ? null
                                : _redo,
                          ),
                        ],
                      ),
                    )
                  else if (!widget.returnPagesOnPop && _pages.length == 1)
                    Container(
                      height: 40,
                      color: _surface.withValues(alpha: 0.7),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Row(
                        children: [
                          TextButton.icon(
                            onPressed: _busy
                                ? null
                                : _switchToReviewWithAddedPage,
                            icon: Icon(
                              Icons.add_photo_alternate_outlined,
                              size: 17,
                              color: _accent,
                            ),
                            label: Text(
                              t('addPage'),
                              style: TextStyle(color: _accent, fontSize: 13),
                            ),
                          ),
                        ],
                      ),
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
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.72),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                t('pOriginal'),
                                style: TextStyle(
                                  color: _fg,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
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
      ),
    );
  }

  /// Document name over 'Page n of N', with arrows to move between pages.
  Widget _headerTitle() {
    final name = widget.doc?.name ?? widget.initialName ?? t('edit');
    if (_pages.isEmpty) {
      return Center(
        child: Text(
          name,
          style: TextStyle(
            color: _fg,
            fontSize: 17,
            fontWeight: FontWeight.w800,
          ),
        ),
      );
    }
    void go(int d) {
      setState(() {
        _sel += d;
        _selOverlay = null;
        _resetZoom();
      });
      if (_filterMode) _warmFilterThumbs(_cur);
    }

    final sub = t('pageNOfM')
        .replaceAll('{n}', '${_sel + 1}')
        .replaceAll('{m}', '${_pages.length}');
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: _fg,
            fontSize: 17,
            fontWeight: FontWeight.w800,
          ),
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_pages.length > 1)
              GestureDetector(
                onTap: _sel > 0 ? () => go(-1) : null,
                child: Icon(
                  Icons.chevron_left_rounded,
                  size: 20,
                  color: _sel > 0 ? _fg : _fgMuted.withValues(alpha: 0.4),
                ),
              ),
            GestureDetector(
              onTap: _openPageTray,
              child: Text(
                sub,
                style: TextStyle(color: _fgMuted, fontSize: 12.5),
              ),
            ),
            if (_pages.length > 1)
              GestureDetector(
                onTap: _sel + 1 < _pages.length ? () => go(1) : null,
                child: Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: _sel + 1 < _pages.length
                      ? _fg
                      : _fgMuted.withValues(alpha: 0.4),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _preview() {
    final p = _cur;
    final displayBytes = _comparingOriginal ? p.prev : p.shown;
    final reduceMotion = shouldReduceMotion(context);
    final page = Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 42),
      child: LayoutBuilder(
        builder: (_, box) {
          var w = box.maxWidth;
          var h = w * p.aspect;
          if (h > box.maxHeight) {
            h = box.maxHeight;
            w = h / p.aspect;
          }
          final isZoomed = _zoomCtrl.value.getMaxScaleOnAxis() > 1.02;
          return GestureDetector(
            behavior: HitTestBehavior.translucent,
            onDoubleTapDown: (d) => _doubleTapPos = d.localPosition,
            onDoubleTap: _toggleDoubleTapZoom,
            onLongPressStart: (_) => setState(() => _comparingOriginal = true),
            onLongPressEnd: (_) => setState(() => _comparingOriginal = false),
            onHorizontalDragEnd: isZoomed
                ? null
                : (d) {
                    if (_selOverlay != null) return;
                    final v = d.primaryVelocity ?? 0;
                    final n = v < -300 ? _sel + 1 : (v > 300 ? _sel - 1 : _sel);
                    if (n != _sel && n >= 0 && n < _pages.length) {
                      setState(() {
                        _sel = n;
                        _selOverlay = null;
                        _resetZoom();
                      });
                      if (_filterMode) _warmFilterThumbs(_cur);
                    }
                  },
            child: InteractiveViewer(
              transformationController: _zoomCtrl,
              minScale: 1.0,
              maxScale: 5.0,
              onInteractionEnd: (_) => setState(() {}),
              child: Center(
                child: AnimatedSwitcher(
                  duration: reduceMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 160),
                  child: Container(
                    key: ValueKey('${identityHashCode(p)}_${p.revision}_$_sel'),
                    width: w,
                    height: h,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x40141E46),
                          blurRadius: 36,
                          offset: Offset(0, 16),
                        ),
                      ],
                    ),
                    child: Stack(
                      clipBehavior: Clip.hardEdge,
                      children: [
                        Positioned.fill(
                          child: Image.memory(
                            displayBytes,
                            fit: BoxFit.fill,
                            gaplessPlayback: true,
                          ),
                        ),
                        if (_reveal &&
                            !reduceMotion &&
                            _sel == widget.initialIndex &&
                            p.filter != PageFilter.original)
                          Positioned.fill(
                            child: IgnorePointer(
                              child: TweenAnimationBuilder<double>(
                                tween: Tween(begin: 0, end: 1),
                                duration: const Duration(milliseconds: 1800),
                                curve: Curves.easeInOut,
                                onEnd: () {
                                  if (mounted) setState(() => _reveal = false);
                                },
                                builder: (_, v, _) => Stack(
                                  children: [
                                    // The photo as scanned stays below the line, the clean page is above it.
                                    Positioned.fill(
                                      child: ClipRect(
                                        child: Align(
                                          alignment: Alignment.bottomCenter,
                                          heightFactor: 1 - v,
                                          child: SizedBox(
                                            width: w,
                                            height: h,
                                            child: Image.memory(
                                              p.prev,
                                              fit: BoxFit.fill,
                                              gaplessPlayback: true,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    Positioned(
                                      left: 0,
                                      right: 0,
                                      top: v * h - 1.5,
                                      height: 3,
                                      child: DecoratedBox(
                                        decoration: BoxDecoration(
                                          color: _accent,
                                          boxShadow: [
                                            BoxShadow(
                                              color: _accent.withValues(
                                                alpha: 0.7,
                                              ),
                                              blurRadius: 10,
                                              spreadRadius: 1,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        if (!_comparingOriginal)
                          for (var i = 0; i < p.overlays.length; i++)
                            Positioned(
                              left: p.overlays[i].fx * w,
                              top: p.overlays[i].fy * h,
                              width: p.overlays[i].fw * w,
                              height:
                                  p.overlays[i].fw * w * p.overlays[i].aspect,
                              child: Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  Positioned.fill(
                                    child: GestureDetector(
                                      onTap: () =>
                                          setState(() => _selOverlay = i),
                                      onDoubleTap: () {
                                        setState(() => _selOverlay = i);
                                        if (!p.overlays[i].mask &&
                                            !p.overlays[i].watermark) {
                                          _addText(replaceIndex: i);
                                        }
                                      },
                                      onPanUpdate: (d) => setState(() {
                                        final o = p.overlays[i];
                                        if (o.text?.locked == true) {
                                          _selOverlay = i;
                                          return;
                                        }
                                        o.fx = (o.fx + d.delta.dx / w).clamp(
                                          0.0,
                                          1 - o.fw,
                                        );
                                        o.fy = (o.fy + d.delta.dy / h).clamp(
                                          0.0,
                                          (1 - o.fw * o.aspect * w / h).clamp(
                                            0.0,
                                            1.0,
                                          ),
                                        );
                                        _selOverlay = i;
                                      }),
                                      child: Container(
                                        decoration: _selOverlay == i
                                            ? BoxDecoration(
                                                border: Border.all(
                                                  color: _accent,
                                                  width: 1.5,
                                                ),
                                              )
                                            : null,
                                        child: Image.memory(
                                          p.overlays[i].png,
                                          fit: BoxFit.fill,
                                        ),
                                      ),
                                    ),
                                  ),
                                  if (_selOverlay == i && p.overlays[i].text?.locked != true)
                                    Positioned(
                                      right: -10,
                                      bottom: -10,
                                      child: GestureDetector(
                                        behavior: HitTestBehavior.opaque,
                                        onPanUpdate: (d) => setState(() {
                                          final o = p.overlays[i];
                                          o.fw = (o.fw + d.delta.dx / w).clamp(
                                            0.05,
                                            1.0 - o.fx,
                                          );
                                          if (o.mask) {
                                            o.aspect =
                                                (o.aspect +
                                                        d.delta.dy / (o.fw * w))
                                                    .clamp(0.02, 3.0);
                                          }
                                        }),
                                        child: Container(
                                          width: 24,
                                          height: 24,
                                          decoration: BoxDecoration(
                                            color: _accent,
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: Colors.white,
                                              width: 2,
                                            ),
                                          ),
                                          child: const Icon(
                                            Icons.open_in_full_rounded,
                                            size: 13,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                        if (_textMode &&
                            identical(_textPage, p) &&
                            !_comparingOriginal)
                          ..._textLayer(w, h),
                        if (_signMode) Positioned.fill(child: _signLayer(w, h)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
    return Stack(
      children: [
        Positioned.fill(child: page),
        if (_textMode && identical(_textPage, p) && _lineEditing != null)
          _textPanel(_lineEditing!),
        if (_textMode && identical(_textPage, p) && _lineEditing == null)
          _modeBar(t('tapLine'), [
            FilledButton(
              onPressed: () => setState(() {
                _textMode = false;
                _lineEditing = null;
              }),
              child: Text(t('apply')),
            ),
          ]),
        if (_signMode) _signPanel(),
      ],
    );
  }

  Widget _normalBar() {
    final p = _cur;
    final o = _selOverlay != null && _selOverlay! < p.overlays.length
        ? p.overlays[_selOverlay!]
        : null;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        child: NGlass(
          radius: 28,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (o != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color: Colors.white.withValues(alpha: 0.08),
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.photo_size_select_small_rounded,
                        size: 16,
                        color: Colors.white70,
                      ),
                      Expanded(
                        child: Slider(
                          value: o.fw.clamp(0.05, 1.0 - o.fx),
                          min: 0.05,
                          max: (1.0 - o.fx).clamp(0.06, 1.0),
                          activeColor: _accent,
                          onChanged: (v) => setState(() => o.fw = v),
                        ),
                      ),
                      if (o.mask)
                        Expanded(
                          child: Slider(
                            value: o.aspect.clamp(0.02, 3.0),
                            min: 0.02,
                            max: 3.0,
                            activeColor: Colors.amber,
                            onChanged: (v) => setState(() => o.aspect = v),
                          ),
                        ),
                      if (o.text != null)
                        IconButton(
                          tooltip: t('edit'),
                          icon: const Icon(Icons.edit_rounded, color: Colors.white70),
                          onPressed: () => _addText(replaceIndex: p.overlays.indexOf(o)),
                        ),
                      IconButton(
                        tooltip: t('remove'),
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          color: Colors.redAccent,
                        ),
                        onPressed: () {
                          _pushUndo();
                          setState(() {
                            p.overlays.remove(o);
                            _selOverlay = null;
                          });
                        },
                      ),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 10, 6, 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    Expanded(child: NToolItem(
                      sf: 'crop',
                      hue: NHue.blue,
                      label: t('crop'),
                      onTap: _busy ? null : _cropPage,
                    )),
                    Expanded(child: NToolItem(
                      sf: 'filter',
                      hue: NHue.pink,
                      label: t('toolFilter'),
                      onTap: _busy ? null : _enterFilterMode,
                    )),
                    Expanded(child: NToolItem(
                      sf: 'atext',
                      hue: NHue.yellow,
                      label: t('toolText'),
                      onTap: _busy ? null : _addText,
                    )),
                    Expanded(child: NToolItem(
                      sf: 'sign',
                      hue: NHue.violet,
                      label: t('sign'),
                      onTap: _busy ? null : _sign,
                    )),
                    Expanded(child: NToolItem(
                      sf: 'rotate',
                      hue: NHue.green,
                      label: t('toolRotate'),
                      onTap: _busy
                          ? null
                          : () {
                              _pushUndo();
                              _rotate();
                            },
                    )),
                    Expanded(child: NToolItem(
                      sf: 'erase',
                      hue: NHue.orange,
                      label: t('toolErase'),
                      onTap: _busy ? null : _addMask,
                    )),
                    Expanded(child: NToolItem(
                      icon: Icons.more_horiz_rounded,
                      hue: NHue.blue,
                      label: t('toolMore'),
                      onTap: _busy ? null : _openMarkupSheet,
                    )),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _filterTray() {
    final p = _cur;
    final pageKey = '${p.id}_${p.revision}';
    final filterLabels = {
      PageFilter.original: t('pOriginal'),
      PageFilter.magic: t('filterEnhance'),
      PageFilter.grayscale: t('pGray'),
      PageFilter.blackWhite: t('filterBW'),
      PageFilter.clean: t('filterClean'),
      PageFilter.smart: t('filterAuto'),
      PageFilter.sharp: t('filterSharp'),
    };

    return SafeArea(
      top: false,
      child: Container(
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        decoration: BoxDecoration(
          color: _tk.glassFill,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: _tk.glassBorder),
        ),
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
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
                      PopupMenuItem(
                        value: false,
                        child: Text(t('thisPageOnly')),
                      ),
                      PopupMenuItem(
                        value: true,
                        child: Text('${t('allPages')} (${_pages.length})'),
                      ),
                    ],
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _filterAll
                                ? '${t('allPages')} (${_pages.length})'
                                : t('thisPageOnly'),
                            style: TextStyle(
                              color: _fg,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.arrow_drop_down_rounded,
                            size: 18,
                            color: _fg,
                          ),
                        ],
                      ),
                    ),
                  ),
                const Spacer(),
                TextButton.icon(
                  onPressed: () => setState(() => _showAdjust = !_showAdjust),
                  icon: Icon(
                    Icons.tune_rounded,
                    size: 16,
                    color: _showAdjust ? _accent : _fgMuted,
                  ),
                  label: Text(
                    t('adjust'),
                    style: TextStyle(
                      color: _showAdjust ? _accent : _fg,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),

            if (_showAdjust) ...[
              Row(
                children: [
                  SizedBox(
                    width: 82,
                    child: Text(
                      t('brightness'),
                      style: TextStyle(color: _fg, fontSize: 12),
                    ),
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
                    child: Text(
                      t('contrast'),
                      style: TextStyle(color: _fg, fontSize: 12),
                    ),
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
                      p.brightness = 0.0;
                      p.contrast = 1.0;
                      await _refreshShown(p);
                      if (mounted) setState(() {});
                    }),
                    child: Text(t('reset')),
                  ),
                ],
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton(
                    onPressed: () => _guard(() async {
                      p.brightness = 0.0;
                      p.contrast = 1.0;
                      await _refreshShown(p);
                      if (mounted) setState(() => _showAdjust = false);
                    }),
                    child: Text(t('cancel')),
                  ),
                  if (_pages.length > 1)
                    TextButton(
                      onPressed: () => _guard(() async {
                        for (final target in _pages) {
                          target.brightness = p.brightness;
                          target.contrast = p.contrast;
                          await _refreshShown(target);
                        }
                        if (mounted) setState(() => _showAdjust = false);
                      }),
                      child: Text(t('applyToAll')),
                    ),
                  FilledButton(
                    onPressed: () => setState(() => _showAdjust = false),
                    style: FilledButton.styleFrom(
                      backgroundColor: _tk.primary,
                      foregroundColor: _tk.onPrimary,
                      minimumSize: const Size(76, 36),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                    child: Text(t('apply')),
                  ),
                ],
              ),
            ] else
              SizedBox(
                height: 118,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: PageFilter.values.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (_, i) {
                    final f = PageFilter.values[i];
                    final selected = p.filter == f;
                    final thumb = f == PageFilter.original
                        ? p.prev
                        : _filterThumbs['${pageKey}_${f.name}'];
                    final ringBlue = _tk.primary;
                    return Semantics(
                      selected: selected,
                      button: true,
                      label: filterLabels[f],
                      child: InkWell(
                        onTap: _busy ? null : () => _setFilter(f),
                        borderRadius: BorderRadius.circular(10),
                        child: SizedBox(
                          width: 76,
                          child: Column(
                            children: [
                              Stack(
                                alignment: Alignment.topRight,
                                children: [
                                  Container(
                                    width: 74,
                                    height: 90,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: selected
                                            ? ringBlue
                                            : _tk.glassBorder,
                                        width: selected ? 2.5 : 1,
                                      ),
                                    ),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(8),
                                      child: thumb == null
                                          ? ColoredBox(
                                              color: _tk.raised,
                                              child: Center(
                                                child: Icon(
                                                  Icons.auto_awesome_outlined,
                                                  size: 18,
                                                  color: _fgMuted,
                                                ),
                                              ),
                                            )
                                          : Image.memory(
                                              thumb,
                                              fit: BoxFit.cover,
                                              cacheWidth: 180,
                                              gaplessPlayback: true,
                                            ),
                                    ),
                                  ),
                                  if (selected)
                                    Container(
                                      margin: const EdgeInsets.all(5),
                                      width: 20,
                                      height: 20,
                                      decoration: BoxDecoration(
                                        color: ringBlue,
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Icons.check_rounded,
                                        size: 13,
                                        color: Colors.white,
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 5),
                              Text(
                                filterLabels[f]!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: selected ? Colors.white : _fgMuted,
                                  fontSize: 12.5,
                                  fontWeight: selected
                                      ? FontWeight.w600
                                      : FontWeight.w400,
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

            if (_tiltTip)
              Container(
                key: const Key('tilt_tip'),
                margin: const EdgeInsets.only(top: 6),
                padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
                decoration: BoxDecoration(color: _accent.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(14)),
                child: Row(
                  children: [
                    Expanded(child: Text(t('tiltTip'), style: TextStyle(color: _fg, fontSize: 12.5, fontWeight: FontWeight.w600))),
                    TextButton(
                      onPressed: () {
                        setState(() => _tiltTip = false);
                        _refineStep(RefineStep.straighten, all: false, geometry: true);
                      },
                      child: Text(t('refStraighten')),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: Icon(Icons.close_rounded, size: 18, color: _fgMuted),
                      onPressed: () => setState(() => _tiltTip = false),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final it in [
                    ('crop', t('crop'), _cropPage, false),
                    ('rotate', t('rotateLeft'), () { _pushUndo(); _rotate(3); }, false),
                    ('rotate', t('rotateRight'), () { _pushUndo(); _rotate(); }, false),
                    ('filter', t('filters'), () => setState(() => _showAdjust = !_showAdjust), true),
                    ('filter', t('refine'), _openRefineSheet, false),
                    ('crop', t('pageSize'), _openSizeSheet, false),
                    ('sign', t('markUp'), _openMarkupSheet, false),
                    ('scan', t('smart'), _openSmartSheet, false),
                    ('delete', t('delete'), _deleteCurrentPage, false),
                  ])
                    SizedBox(width: 74, child: _barAction(it.$1, it.$2, it.$3, active: it.$4)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Every page as a finished picture, for the formats that read or share the pictures.
  Future<List<Uint8List>> _renderPages() async => [
    for (final p in _pages)
      await compressForPdf(
        await applyFilterAndAdjust(await _fullBase(p), p.filter, brightness: p.brightness, contrast: p.contrast),
        maxSide: 2000,
        quality: 88,
      ),
  ];

  void _openConvertSheet() {
    showGlassSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
          children: [
            NSheetTitle(t('convertToTitle'), subtitle: t('convertToSub')),
            for (final r in [
              ('pdf', 'd2pdf', NHue.blue, 'PDF'),
              ('jpg', 'p2img', NHue.pink, t('fmtJpg')),
              ('word', 'i2doc', NHue.violet, t('fmtWordTitle')),
              ('excel', 'p2xls', NHue.green, 'Excel'),
              ('text', 'p2doc', NHue.yellow, t('fmtTextTitle')),
              ('ppt', 'p2ppt', NHue.orange, 'PowerPoint'),
            ])
              _EditRow(
                sf: r.$2,
                hue: r.$3,
                title: r.$4,
                onTap: () {
                  Navigator.pop(ctx);
                  _convertAs(r.$1);
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _convertAs(String kind) async {
    if (_busy || _pages.isEmpty) return;
    if (kind == 'pdf') {
      await _save();
      return;
    }
    List<Uint8List> imgs = const [];
    await _guard(() async => imgs = await _renderPages());
    if (!mounted || imgs.isEmpty) return;
    final name = _name.text.trim().isEmpty ? 'Scan' : _name.text.trim();
    switch (kind) {
      case 'word':
        await convertScanPages(context, imgs, name, word: true);
      case 'text':
        await convertScanPages(context, imgs, name, word: false);
      case 'excel':
        await convertScanPagesToOffice(context, imgs, name, excel: true);
      case 'ppt':
        await convertScanPagesToOffice(context, imgs, name, excel: false);
      case 'jpg':
        final dir = await getTemporaryDirectory();
        final files = <XFile>[];
        for (final (i, b) in imgs.indexed) {
          final f = File('${dir.path}/$name-${i + 1}.jpg');
          await f.writeAsBytes(b);
          files.add(XFile(f.path, mimeType: 'image/jpeg'));
        }
        await SharePlus.instance.share(ShareParams(files: files));
    }
  }

  /// The full size picture with the pending turns and crop applied, ready to be cleaned.
  Future<Uint8List> _fullBase(_Page p) async {
    var src = p.base;
    if (src.isEmpty && p.sourcePath != null) src = await File(p.sourcePath!).readAsBytes();
    if (src.isEmpty) src = p.prev;
    src = await normalizeImage(src);
    if (p.turns % 4 != 0) src = await rotateTurns(src, p.turns % 4);
    if (p.cropQuad != null && !p.cropQuad!.isFull) src = await cropToQuad(src, p.cropQuad!);
    return src;
  }

  Future<void> _rebuild(_Page p, Uint8List base) async {
    p.base = base;
    p.cropQuad = null;
    p.turns = 0;
    p.prev = await makeFastPreview(base);
    p.shown = await applyFilterAndAdjust(p.prev, p.filter, brightness: p.brightness, contrast: p.contrast);
    p.aspect = await _aspectOf(p.shown);
    p.revision++;
  }

  /// One clean-up step on this page or on every page. Marks are cleared when the picture changes shape.
  Future<void> _refineStep(RefineStep step, {required bool all, bool geometry = false}) => _guard(() async {
    _pushUndo();
    for (final p in all ? List.of(_pages) : [_cur]) {
      if (geometry) p.overlays.clear();
      final src = await _fullBase(p);
      p.origin ??= src;
      await _rebuild(p, await refine(src, step));
    }
    _selOverlay = null;
    if (_filterMode) _warmFilterThumbs(_cur);
    setState(() {});
  });

  Future<void> _sizeStep(double? heightOverWidth, {required bool all}) => _guard(() async {
    _pushUndo();
    for (final p in all ? List.of(_pages) : [_cur]) {
      if (heightOverWidth == null) {
        final o = p.origin;
        if (o == null) continue;
        p.overlays.clear();
        p.origin = null;
        await _rebuild(p, o);
      } else {
        p.overlays.clear();
        final src = await _fullBase(p);
        p.origin ??= src;
        await _rebuild(p, await fitToPage(src, heightOverWidth));
      }
    }
    _selOverlay = null;
    setState(() {});
  });

  Future<void> _revertRefine({required bool all}) => _sizeStep(null, all: all);

  void _openRefineSheet() {
    var all = false;
    showGlassSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
            children: [
              if (_pages.length > 1)
                SwitchListTile(
                  key: const Key('refine_all'),
                  dense: true,
                  title: Text(t('applyAllPages')),
                  value: all,
                  onChanged: (v) => setSheet(() => all = v),
                ),
              for (final r in [
                (RefineStep.straighten, 'rotate', NHue.blue, 'refStraighten', true),
                (RefineStep.edges, 'crop', NHue.green, 'refEdges', true),
                (RefineStep.background, 'filter', NHue.yellow, 'refBackground', false),
                (RefineStep.noFingers, 'mask', NHue.pink, 'refNoFingers', false),
                (RefineStep.sharpen, 'filter', NHue.violet, 'refSharpen', false),
                (RefineStep.polish, 'filter', NHue.orange, 'refPolish', false),
              ])
                _EditRow(
                  sf: r.$2,
                  hue: r.$3,
                  title: t(r.$4),
                  onTap: () {
                    Navigator.pop(ctx);
                    _refineStep(r.$1, all: all, geometry: r.$5);
                  },
                ),
              _EditRow(
                sf: 'rotate',
                hue: NHue.blue,
                title: t('refRevert'),
                onTap: () {
                  Navigator.pop(ctx);
                  _revertRefine(all: all);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openSizeSheet() {
    var all = false;
    showGlassSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
            children: [
              if (_pages.length > 1)
                SwitchListTile(
                  key: const Key('size_all'),
                  dense: true,
                  title: Text(t('applyAllPages')),
                  value: all,
                  onChanged: (v) => setSheet(() => all = v),
                ),
              for (final z in [
                ('sizeOriginal', null),
                ('sizeA4', 1.4142),
                ('sizeLetter', 1.2941),
                ('sizeCard', 0.6306),
                ('sizeSquare', 1.0),
              ])
                _EditRow(
                  sf: 'crop',
                  hue: NHue.blue,
                  title: t(z.$1),
                  onTap: () {
                    Navigator.pop(ctx);
                    _sizeStep(z.$2, all: all);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<String> _pageText() async {
    final src = await _fullBase(_cur);
    final r = await recognizePages([src], _script);
    return r.map((e) => e.text).join('\n').trim();
  }

  void _showTextSheet(String title, String text) {
    showGlassSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              Flexible(child: SingleChildScrollView(child: SelectableText(text, key: const Key('text_sheet_body')))),
              const SizedBox(height: 12),
              NGradientButton(
                label: t('copy'),
                onTap: () async {
                  await Clipboard.setData(ClipboardData(text: text));
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (mounted) _msg(t('copied'));
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _smart(String what) => _guard(() async {
    final text = await _pageText();
    if (!mounted) return;
    if (text.isEmpty) {
      _msg(t('noTextOnPage'));
      return;
    }
    switch (what) {
      case 'read':
        _showTextSheet(t('smartRead'), text);
      case 'summary':
        final sum = summarize(text);
        if (sum.isEmpty) {
          _msg(t('noTextOnPage'));
        } else {
          _showTextSheet(t('smartSummary'), sum);
        }
      case 'translate':
        await Navigator.push(context, MaterialPageRoute(builder: (_) => TranslatePage(text: text)));
      case 'name':
        final line = text.split('\n').map((l) => l.trim()).firstWhere((l) => l.length >= 3, orElse: () => '');
        if (line.isEmpty) {
          _msg(t('noTextOnPage'));
        } else {
          final clean = line.replaceAll(RegExp(r'[\\/:*?"<>|]'), ' ').trim();
          setState(() => _name.text = clean.length > 40 ? clean.substring(0, 40).trim() : clean);
          _msg('${t('smartNamed')}: ${_name.text}');
        }
    }
  });

  void _openSmartSheet() {
    showGlassSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
          children: [
            for (final r in [
              ('translate', 'etext', NHue.violet, 'smartTranslate'),
              ('summary', 'atext', NHue.blue, 'smartSummary'),
              ('read', 'scan', NHue.green, 'smartRead'),
              ('name', 'edit', NHue.orange, 'smartName'),
            ])
              _EditRow(
                sf: r.$2,
                hue: r.$3,
                title: t(r.$4),
                onTap: () {
                  Navigator.pop(ctx);
                  _smart(r.$1);
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _barAction(
    String icon,
    String label,
    VoidCallback? onTap, {
    bool active = false,
  }) {
    final color = onTap == null
        ? const Color(0xFF6B78A8)
        : (active ? _accent : _fg);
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
              SfIcon(icon, size: 22, color: color),
              const SizedBox(height: 3),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    color: color,
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openMarkupSheet() {
    showGlassSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
          children: [
            _EditRow(
              sf: 'sign',
              hue: NHue.violet,
              title: t('sign'),
              onTap: () {
                Navigator.pop(ctx);
                _pushUndo();
                _sign();
              },
            ),
            _EditRow(
              sf: 'atext',
              hue: NHue.yellow,
              title: t('addText'),
              onTap: () {
                Navigator.pop(ctx);
                _pushUndo();
                _addText();
              },
            ),
            _EditRow(
              sf: 'stamp',
              hue: NHue.yellow,
              title: t('stampTool'),
              onTap: () {
                Navigator.pop(ctx);
                _pushUndo();
                _addStamp();
              },
            ),
            _EditRow(
              sf: 'hl',
              hue: NHue.orange,
              title: t('highlight'),
              onTap: () {
                Navigator.pop(ctx);
                _pushUndo();
                _highlight();
              },
            ),
            _EditRow(
              sf: 'mask',
              hue: NHue.orange,
              title: t('maskBox'),
              onTap: () {
                Navigator.pop(ctx);
                _pushUndo();
                _addMask();
              },
            ),
            _EditRow(
              sf: 'filter',
              hue: NHue.pink,
              title: t('smartMask'),
              onTap: () {
                Navigator.pop(ctx);
                _pushUndo();
                _smartMask();
              },
            ),
            _EditRow(
              sf: 'etext',
              hue: NHue.green,
              title: t('pickWords'),
              onTap: () {
                Navigator.pop(ctx);
                _pushUndo();
                _pickWords();
              },
            ),
            _EditRow(
              sf: 'edit',
              hue: NHue.blue,
              title: t('editText'),
              onTap: () {
                Navigator.pop(ctx);
                _pushUndo();
                _editText();
              },
            ),
            _EditRow(
              sf: 'wm',
              hue: NHue.blue,
              title: t('addWatermark'),
              onTap: () {
                Navigator.pop(ctx);
                _pushUndo();
                _watermark();
              },
            ),
            if (_pages.any((p) => p.overlays.any((o) => o.watermark)))
              _EditRow(
                sf: 'nowm',
                hue: NHue.pink,
                title: t('removeWatermark'),
                onTap: () {
                  Navigator.pop(ctx);
                  _pushUndo();
                  _removeWatermarks();
                },
              ),
          ],
        ),
      ),
    );
  }

  void _openPageTray() {
    showGlassSheet<void>(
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
                    Text(
                      '${_pages.length} ${t('pagesWord')}',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    PopupMenuButton<VoidCallback>(
                      icon: const Icon(Icons.add_photo_alternate_outlined),
                      tooltip: t('addPages'),
                      onSelected: (f) {
                        Navigator.pop(ctx);
                        f();
                      },
                      itemBuilder: (_) => [
                        PopupMenuItem(
                          value: _scanMore,
                          child: MenuRow('scan', t('scanCamera')),
                        ),
                        PopupMenuItem(
                          value: _takePhoto,
                          child: MenuRow('camera', t('camera')),
                        ),
                        PopupMenuItem(
                          value: _gallery,
                          child: MenuRow('gallery', t('fromGallery')),
                        ),
                        PopupMenuItem(
                          value: _files,
                          child: MenuRow('files', t('fromDrive')),
                        ),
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
                            color: i == _sel
                                ? _accent
                                : Colors.grey.withValues(alpha: 0.4),
                            width: i == _sel ? 2.5 : 1,
                          ),
                        ),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: Image.memory(
                                _pages[i].shown,
                                fit: BoxFit.cover,
                                cacheWidth: 148,
                              ),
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
                                    decoration: const BoxDecoration(
                                      color: Colors.black54,
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.close_rounded,
                                      size: 14,
                                      color: Colors.white,
                                    ),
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

/// A smooth line through the points: each point is a control point and the line passes through
/// the middle of each pair, so a shaky finger stroke comes out as a clean curve.
Path _smoothPath(List<Offset> pts, Offset Function(Offset) at) {
  final path = Path();
  final first = at(pts.first);
  path.moveTo(first.dx, first.dy);
  if (pts.length == 2) {
    final l = at(pts.last);
    path.lineTo(l.dx, l.dy);
    return path;
  }
  for (var i = 1; i < pts.length - 1; i++) {
    final c = at(pts[i]), n = at(pts[i + 1]);
    path.quadraticBezierTo(c.dx, c.dy, (c.dx + n.dx) / 2, (c.dy + n.dy) / 2);
  }
  final l = at(pts.last);
  path.lineTo(l.dx, l.dy);
  return path;
}

class _StrokesPainter extends CustomPainter {
  _StrokesPainter(this.strokes, this.w, this.h, this.color, this.frac);

  final List<List<Offset>> strokes;
  final double w, h;
  final Color color;
  final double frac;

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = frac * w
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final st in strokes) {
      if (st.length < 2) continue;
      canvas.drawPath(_smoothPath(st, (o) => Offset(o.dx * w, o.dy * h)), pen);
    }
  }

  @override
  bool shouldRepaint(_StrokesPainter old) => true;
}

/// One row of the edit sheets: pastel icon tile, bold title, chevron, in a glass card.
class _EditRow extends StatelessWidget {
  const _EditRow({required this.sf, required this.hue, required this.title, required this.onTap});

  final String sf;
  final NHue hue;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: NGlass(
        radius: 20,
        onTap: onTap,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(children: [
          NIconTile(sf: sf, hue: hue, size: 38),
          const SizedBox(width: 14),
          Expanded(
            child: Text(title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: tk.textPrimary)),
          ),
          Icon(Icons.chevron_right_rounded, size: 20, color: tk.textSupporting),
        ]),
      ),
    );
  }
}
