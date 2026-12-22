import 'package:flutter/material.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

import 'ink_page.dart';
import 'math_solve.dart';
import 'ocr.dart' show isNativeOcrAvailable;
import 'l10n.dart';
import 'design/platform_icons.dart';

/// Type, write or photograph a sum or an equation and get the answer.
/// Always check the text box: reading handwriting and print is not perfect.
class MathPage extends StatefulWidget {
  const MathPage({super.key});

  @override
  State<MathPage> createState() => _MathPageState();
}

class _MathPageState extends State<MathPage> {
  final _text = TextEditingController();
  String _answer = '';
  bool _isError = false;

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
    final f = await ImagePicker().pickImage(source: source);
    if (f == null) return;
    if (!isNativeOcrAvailable()) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('On-device OCR model resources are not bundled in this iOS SwiftPM build.'),
          ),
        );
      }
      return;
    }
    final r = TextRecognizer();
    try {
      final res = await r.processImage(InputImage.fromFilePath(f.path));
      setState(() => _text.text = res.text.replaceAll('\n', ' ').trim());
    } finally {
      await r.close();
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
          Wrap(spacing: 8, children: [
            OutlinedButton.icon(onPressed: _write, icon: const Icon(Icons.draw), label: Text(t('write'))),
            OutlinedButton.icon(
                onPressed: () => _photo(ImageSource.camera),
                icon: const Icon(Icons.photo_camera),
                label: Text(t('camera'))),
            OutlinedButton.icon(
                onPressed: () => _photo(ImageSource.gallery),
                icon: Icon(photosIcon),
                label: Text(t('photos'))),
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
