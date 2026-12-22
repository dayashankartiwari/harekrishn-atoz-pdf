import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_language_id/google_mlkit_language_id.dart';
import 'package:google_mlkit_translation/google_mlkit_translation.dart';
import 'package:share_plus/share_plus.dart';
import 'l10n.dart';
import 'design/n_sheet.dart';
import 'design/n_widgets.dart';
import 'design/sf_icons.dart';
import 'design/tokens.dart';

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
        underline: const SizedBox(),
        borderRadius: BorderRadius.circular(18),
        value: v,
        items: [
          if (detect) DropdownMenuItem(value: null, child: Text(t('detectAuto'))),
          for (final l in TranslateLanguage.values) DropdownMenuItem(value: l, child: Text(_name(l))),
        ],
        onChanged: _busy ? null : on,
      );

  Widget _langCard(String sf, NHue hue, String label, Widget drop) => NGlass(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        child: Row(children: [
          NIconTile(sf: sf, hue: hue, size: 38),
          const SizedBox(width: 14),
          Text(label, style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(width: 14),
          Expanded(child: drop),
        ]),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(t('translate'))),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          _langCard('globe', NHue.blue, t('from'), _drop(_source, (v) => setState(() => _source = v), detect: true)),
          const SizedBox(height: 12),
          _langCard('swap', NHue.violet, t('to'), _drop(_target, (v) => setState(() => _target = v!))),
          const SizedBox(height: 16),
          NGradientButton(label: t('translate'), height: 52, onTap: _busy ? null : _translate),
          if (_busy) const Padding(padding: EdgeInsets.only(top: 12), child: LinearProgressIndicator()),
          if (_status.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_status)),
          if (_result.isNotEmpty) ...[
            const SizedBox(height: 16),
            NGlass(padding: const EdgeInsets.all(16), child: SelectableText(_result)),
            const SizedBox(height: 12),
            Wrap(spacing: 8, children: [
              OutlinedButton.icon(
                icon: SfIcon('doc', size: 18, color: AppTokens.of(context).primary),
                label: Text(t('copy')),
                onPressed: () => Clipboard.setData(ClipboardData(text: _result)),
              ),
              OutlinedButton.icon(
                icon: SfIcon('share', size: 18, color: AppTokens.of(context).primary),
                label: Text(t('shareBtn')),
                onPressed: () => SharePlus.instance.share(ShareParams(text: _result)),
              ),
            ]),
          ],
        ]),
      );
}
