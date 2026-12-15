import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_language_id/google_mlkit_language_id.dart';
import 'package:google_mlkit_translation/google_mlkit_translation.dart';
import 'package:share_plus/share_plus.dart';

String _name(TranslateLanguage l) => l.name[0].toUpperCase() + l.name.substring(1);

/// Translates text on the phone. The first use of a language downloads a small
/// model (needs internet once), after that it works offline.
class TranslatePage extends StatefulWidget {
  const TranslatePage({super.key, required this.text});

  final String text;

  @override
  State<TranslatePage> createState() => _TranslatePageState();
}

class _TranslatePageState extends State<TranslatePage> {
  TranslateLanguage? _source; // null = detect
  TranslateLanguage _target = TranslateLanguage.hindi;
  String _status = '';
  String _result = '';
  bool _busy = false;

  Future<TranslateLanguage> _detect() async {
    final id = LanguageIdentifier(confidenceThreshold: 0.4);
    try {
      final code = await id.identifyLanguage(widget.text.length > 600 ? widget.text.substring(0, 600) : widget.text);
      return TranslateLanguage.values.firstWhere((l) => l.bcpCode == code,
          orElse: () => throw StateError('Could not tell the language of this text. Pick it yourself.'));
    } finally {
      await id.close();
    }
  }

  Future<void> _ensureModel(TranslateLanguage l) async {
    final mm = OnDeviceTranslatorModelManager();
    if (await mm.isModelDownloaded(l.bcpCode)) return;
    setState(() => _status = 'Downloading ${_name(l)} (first time only)...');
    if (!await mm.downloadModel(l.bcpCode, isWifiRequired: false)) {
      throw StateError('Could not download ${_name(l)}. Check the internet connection.');
    }
  }

  Future<void> _translate() async {
    setState(() {
      _busy = true;
      _result = '';
    });
    OnDeviceTranslator? t;
    try {
      final src = _source ?? await _detect();
      if (src == _target) throw StateError('The text is already in ${_name(_target)}');
      await _ensureModel(src);
      await _ensureModel(_target);
      setState(() => _status = 'Translating from ${_name(src)}...');
      t = OnDeviceTranslator(sourceLanguage: src, targetLanguage: _target);
      final out = <String>[];
      for (final para in widget.text.split('\n')) {
        out.add(para.trim().isEmpty ? '' : await t.translateText(para));
      }
      setState(() {
        _result = out.join('\n');
        _status = '';
      });
    } catch (e) {
      setState(() => _status = 'Failed: ${e is StateError ? e.message : e}');
    } finally {
      await t?.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  DropdownButton<TranslateLanguage?> _drop(TranslateLanguage? v, void Function(TranslateLanguage?) on,
          {bool detect = false}) =>
      DropdownButton<TranslateLanguage?>(
        isExpanded: true,
        value: v,
        items: [
          if (detect) const DropdownMenuItem(value: null, child: Text('Detect automatically')),
          for (final l in TranslateLanguage.values) DropdownMenuItem(value: l, child: Text(_name(l))),
        ],
        onChanged: _busy ? null : on,
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Translate')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          const Text('From'),
          _drop(_source, (v) => setState(() => _source = v), detect: true),
          const Text('To'),
          _drop(_target, (v) => setState(() => _target = v!)),
          const SizedBox(height: 8),
          FilledButton.icon(
              onPressed: _busy ? null : _translate, icon: const Icon(Icons.translate), label: const Text('Translate')),
          if (_busy) const Padding(padding: EdgeInsets.only(top: 12), child: LinearProgressIndicator()),
          if (_status.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_status)),
          if (_result.isNotEmpty) ...[
            const Divider(height: 32),
            SelectableText(_result),
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [
              OutlinedButton.icon(
                icon: const Icon(Icons.copy),
                label: const Text('Copy'),
                onPressed: () => Clipboard.setData(ClipboardData(text: _result)),
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.share),
                label: const Text('Share'),
                onPressed: () => SharePlus.instance.share(ShareParams(text: _result)),
              ),
            ]),
          ],
        ]),
      );
}
