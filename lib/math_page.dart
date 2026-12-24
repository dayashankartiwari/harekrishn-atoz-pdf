import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';

import 'camera_page.dart' show CameraMode, CameraPage;
import 'ink_page.dart';
import 'math_solve.dart';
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
  String _answer = '';
  bool _isError = false;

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
    try {
      final bytes = await File(path).readAsBytes();
      final pages = await recognizePages([bytes], OcrScript.latin, caller: 'math_page');
      final joined = pages
          .expand((p) => p.lines.map((l) => l.$1))
          .join(' ')
          .replaceAll('\n', ' ')
          .trim();
      if (mounted) setState(() => _text.text = joined);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not read text: $e')),
        );
      }
    }
  }

  void _solve() {
    try {
      setState(() {
        _answer = solveMath(_text.text);
        _isError = false;
      });
    } on MathError catch (e) {
      setState(() {
        _answer = e.message;
        _isError = true;
      });
    }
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
          if (_answer.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(_answer,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      color: _isError ? Theme.of(context).colorScheme.error : null)),
            ),
          const SizedBox(height: 24),
          const Text('Solves sums, brackets, powers, square roots, and equations in x up to x squared. '
              'It shows the answer only, not the steps.'),
        ]),
      );
}
