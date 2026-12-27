import 'dart:io';

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';

import 'camera_page.dart' show CameraMode, CameraPage;
import 'ink_page.dart';
import 'convert/convert_tools.dart' show convertTextToPdf;
import 'math_solve.dart' show MathError;
import 'math_steps.dart';
import 'ocr.dart' show OcrScript, recognizePages;
import 'l10n.dart';
import 'design/add_sheet.dart' show galleryName;
import 'design/n_widgets.dart';

/// Type, write or photograph a sum or an equation and get the answer.
/// Always check the text box: reading handwriting and print is not perfect.
class MathPage extends StatefulWidget {
  const MathPage({super.key, this.initialText});

  /// Text already read from a photo. It is put in the box and solved at once.
  final String? initialText;

  @override
  State<MathPage> createState() => _MathPageState();
}

class _MathPageState extends State<MathPage> {
  final _text = TextEditingController();
  MathSolution? _sol;
  String _error = '';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final t0 = widget.initialText;
    if (t0 != null && t0.isNotEmpty) {
      _text.text = t0;
      WidgetsBinding.instance.addPostFrameCallback((_) => _solve());
    }
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _write() async {
    final t = await Navigator.push<String>(
        context, MaterialPageRoute(builder: (_) => const InkPage(title: 'write')));
    if (t != null) setState(() => _text.text = t);
  }

  Future<void> _photo(ImageSource source) async {
    if (source == ImageSource.camera) {
      // The same camera screen as everywhere else in the app.
      final shots = await Navigator.push<List<String>>(
        context,
        MaterialPageRoute(builder: (_) => const CameraPage(maxShots: 1, lockedMode: CameraMode.math)),
      );
      final path = shots?.firstOrNull;
      if (path != null) await _readPath(path);
      return;
    }
    final f = await ImagePicker().pickImage(source: source);
    if (f == null) return;
    await _readPath(f.path);
  }

  Future<void> _fromFiles() async {
    final r = await FilePicker.pickFiles(type: FileType.image);
    final path = r.firstOrNull?.path;
    if (path == null) return;
    await _readPath(path);
  }

  Future<void> _readPath(String path) async {
    setState(() => _busy = true);
    try {
      final text = await readMathFromBytes(await File(path).readAsBytes());
      if (!mounted) return;
      _text.text = text;
      _solve();
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not read text: $e'), persist: false));
      }
    }
  }

  void _solve() {
    try {
      final r = solveWithSteps(_text.text);
      setState(() {
        _sol = r;
        _error = '';
        _busy = false;
      });
    } on MathError catch (e) {
      setState(() {
        _sol = null;
        _error = e.message;
        _busy = false;
      });
    }
  }

  void _insert(String piece) {
    final v = _text.value;
    final sel = v.selection.isValid ? v.selection : TextSelection.collapsed(offset: v.text.length);
    final text = v.text.replaceRange(sel.start, sel.end, piece);
    _text.value = TextEditingValue(text: text, selection: TextSelection.collapsed(offset: sel.start + piece.length));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(t('math'))),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          TextField(
            controller: _text,
            decoration: const InputDecoration(
                labelText: 'Sum or equation', helperText: 'Examples: 12 x 4 + 3    2x + 3 = 11    x^2 - 5x + 6 = 0'),
            onSubmitted: (_) => _solve(),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              for (final k in const ['x', 'x²', '√', '^', '(', ')', '=', '×', '÷', '+', '−'])
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ActionChip(
                    key: Key('math_key_$k'),
                    label: Text(k, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                    onPressed: () => _insert(k == 'x²' ? '^2' : k),
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 12),
          Row(children: [
            for (final o in [
              ('sign', NHue.orange, t('write'), _write),
              ('camera', NHue.blue, t('camera'), () => _photo(ImageSource.camera)),
              ('gallery', NHue.pink, galleryName(), () => _photo(ImageSource.gallery)),
              ('files', NHue.green, t('files'), _fromFiles),
            ])
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: NGlass(
                    onTap: o.$4,
                    radius: 18,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      NIconTile(sf: o.$1, hue: o.$2, size: 38),
                      const SizedBox(height: 6),
                      Text(o.$3,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    ]),
                  ),
                ),
              ),
          ]),
          const SizedBox(height: 12),
          FilledButton(onPressed: _solve, child: Text(t('solve'))),
          if (_busy)
            Padding(
              padding: const EdgeInsets.only(top: 20),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5)),
                const SizedBox(width: 12),
                Text(t('mathSolving'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              ]),
            )
          else if (_error.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(_error, key: const Key('math_error'), style: TextStyle(fontSize: 18, color: Theme.of(context).colorScheme.error)),
            )
          else if (_sol != null)
            _solutionCard(_sol!),
          const SizedBox(height: 24),
          Text(t('mathNote')),
        ]),
      );

  Widget _solutionCard(MathSolution r) {
    final primary = Theme.of(context).colorScheme.primary;
    return Container(
      key: const Key('math_solution'),
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.7), borderRadius: BorderRadius.circular(18), border: Border.all(color: Colors.black12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(t('mathSolution'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1, color: Colors.grey)),
        const SizedBox(height: 6),
        Text(r.problem, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        for (var i = 0; i < r.steps.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              CircleAvatar(radius: 11, backgroundColor: primary.withValues(alpha: 0.12), child: Text('${i + 1}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: primary))),
              const SizedBox(width: 10),
              Expanded(child: Text(r.steps[i], style: const TextStyle(fontSize: 15.5))),
            ]),
          ),
        const SizedBox(height: 6),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
          decoration: BoxDecoration(color: const Color(0xFF2E9E5B), borderRadius: BorderRadius.circular(14)),
          child: Text('${t('mathAnswer')}: ${r.answer}', key: const Key('math_answer'), style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 4, children: [
          OutlinedButton.icon(
            key: const Key('math_copy'),
            icon: const Icon(Icons.copy, size: 18),
            label: Text(t('copy')),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: r.asText));
              if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('qCopied')), persist: false, duration: const Duration(seconds: 2)));
            },
          ),
          OutlinedButton.icon(
            key: const Key('math_share'),
            icon: const Icon(Icons.share, size: 18),
            label: Text(t('shareBtn')),
            onPressed: () => SharePlus.instance.share(ShareParams(text: r.asText)),
          ),
          FilledButton.icon(
            key: const Key('math_pdf'),
            icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
            label: Text(t('mathSavePdf')),
            onPressed: () => convertTextToPdf(context, folder: '', givenText: r.asText),
          ),
        ]),
      ]),
    );
  }
}

/// Makes a photo easier to read: grey, stretched contrast, and big enough for the text reader.
/// Reads the problem from a photo. The picture is read three ways (plain, sharpened, black and white) and
/// the reading that can really be solved is used.
Future<String> readMathFromBytes(Uint8List raw) async {
  final variants = await compute(_variants, raw);
  final pages = await recognizePages(variants, OcrScript.latin, caller: 'math_page');
  return pickMathText([
    for (final p in pages) [for (final l in p.lines) l.$1.replaceAll('\n', ' ').trim()],
  ]);
}

List<Uint8List> _variants(Uint8List raw) {
  final plain = _prepare(raw);
  final im = img.decodeImage(plain);
  if (im == null) return [plain];
  final sharp = img.copyResize(img.convolution(img.Image.from(im), filter: [0, -1, 0, -1, 5, -1, 0, -1, 0], div: 1), width: (im.width * 1.5).round(), interpolation: img.Interpolation.cubic);
  // Black and white: each pixel against the average of the area around it, so uneven light does not matter.
  final blur = img.gaussianBlur(img.Image.from(im), radius: 18);
  final bw = img.Image.from(im);
  for (final px in bw) {
    final b = blur.getPixel(px.x, px.y).r;
    final v = px.r > b - 12 ? 255 : 0;
    px.setRgb(v, v, v);
  }
  return [plain, Uint8List.fromList(img.encodeJpg(sharp, quality: 92)), Uint8List.fromList(img.encodeJpg(bw, quality: 92))];
}

Uint8List _prepare(Uint8List raw) {
  var im = img.decodeImage(raw);
  if (im == null) return raw;
  final small = im.width < im.height ? im.width : im.height;
  if (small < 1100) {
    final k = 1100 / small;
    im = img.copyResize(im, width: (im.width * k).round(), height: (im.height * k).round(), interpolation: img.Interpolation.cubic);
  }
  im = img.grayscale(im);
  im = img.normalize(im, min: 0, max: 255);
  return Uint8List.fromList(img.encodeJpg(im, quality: 92));
}
