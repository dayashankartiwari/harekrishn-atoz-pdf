import 'dart:typed_data';

import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';
import '../l10n.dart';
import '../pdf_builder.dart';
import 'save_pdf_sheet.dart' show PdfQualityMode, SavePdfOptions;

/// What the user chose on the Done page.
class DoneChoice {
  const DoneChoice({
    required this.name,
    required this.formats,
    required this.smaller,
    required this.lock,
    required this.share,
  });

  final String name;
  final Set<String> formats; // pdf, word, excel, ppt, text, jpg
  final bool smaller;
  final bool lock;
  final bool share;

  bool get pdf => formats.contains('pdf');

  /// The PDF settings Store.save needs.
  SavePdfOptions toPdfOptions(bool runOcr) => SavePdfOptions(
    name: name,
    pageSize: PdfPageSizeMode.fit,
    marginMode: PdfMarginMode.none,
    quality: smaller ? PdfQualityMode.small : PdfQualityMode.recommended,
    customMaxBytes: null,
    password: '',
    runOcr: runOcr,
  );
}

/// The one Done page: name, every format as a tile, two options, Save and Share.
Future<DoneChoice?> showDonePage(
  BuildContext context, {
  required String initialName,
  required List<Uint8List> thumbs,
}) {
  return Navigator.push<DoneChoice>(
    context,
    MaterialPageRoute(builder: (_) => DonePage(initialName: initialName, thumbs: thumbs)),
  );
}

class DonePage extends StatefulWidget {
  const DonePage({super.key, required this.initialName, required this.thumbs});

  final String initialName;
  final List<Uint8List> thumbs;

  @override
  State<DonePage> createState() => _DonePageState();
}

class _DonePageState extends State<DonePage> {
  late final TextEditingController _name = TextEditingController(
    text: widget.initialName.replaceFirst(RegExp(r'\.pdf$', caseSensitive: false), ''),
  );
  final Set<String> _formats = {'pdf'};
  bool _smaller = false;
  bool _lock = false;

  static const _tiles = <(String, String, Color)>[
    ('pdf', 'PDF', Color(0xFFE6584A)),
    ('word', 'Word', Color(0xFF4C7FD5)),
    ('excel', 'Excel', Color(0xFF2E9E78)),
    ('ppt', 'PowerPoint', Color(0xFFD9822B)),
    ('text', 'Text', Color(0xFF7A4CD5)),
    ('jpg', 'JPG', Color(0xFFC9A21B)),
  ];

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _done({required bool share}) {
    final name = _name.text.trim().isEmpty ? 'Scan' : _name.text.trim();
    Navigator.pop(
      context,
      DoneChoice(name: name, formats: {..._formats}, smaller: _smaller, lock: _lock, share: share),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(t('doneTitle'), style: const TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            TextField(
              key: const Key('done_name'),
              controller: _name,
              decoration: InputDecoration(
                filled: true,
                fillColor: tk.panel,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 74,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: widget.thumbs.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, i) => ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: Image.memory(widget.thumbs[i], width: 54, height: 74, fit: BoxFit.cover, cacheWidth: 120),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(t('saveAsLabel'), style: TextStyle(fontSize: 12, letterSpacing: 1, color: tk.textSupporting)),
            const SizedBox(height: 8),
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 1.25,
              children: [
                for (final (key, label, color) in _tiles)
                  GestureDetector(
                    key: Key('done_fmt_$key'),
                    onTap: () => setState(() {
                      if (!_formats.remove(key)) _formats.add(key);
                    }),
                    child: Container(
                      decoration: BoxDecoration(
                        color: _formats.contains(key) ? tk.primary.withValues(alpha: .12) : tk.panel,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: _formats.contains(key) ? tk.primary : Colors.transparent, width: 2),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(9)),
                          ),
                          const SizedBox(height: 6),
                          Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            SwitchListTile(
              key: const Key('done_smaller'),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12),
              tileColor: tk.panel,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              title: Text(t('docSmaller')),
              value: _smaller,
              onChanged: (v) => setState(() => _smaller = v),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              key: const Key('done_lock'),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12),
              tileColor: tk.panel,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              title: Text(_isIos ? t('lockPinFaceId') : t('lockPinFaceLock')),
              value: _lock,
              onChanged: (v) => setState(() => _lock = v),
            ),
            const SizedBox(height: 18),
            FilledButton(
              key: const Key('done_save'),
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52), shape: const StadiumBorder()),
              onPressed: _formats.isEmpty ? null : () => _done(share: false),
              child: Text(t('saveToMyFiles')),
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              key: const Key('done_share'),
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52), shape: const StadiumBorder()),
              onPressed: _formats.isEmpty ? null : () => _done(share: true),
              child: Text(t('shareBtn')),
            ),
          ],
        ),
      ),
    );
  }
}

bool get _isIos => defaultTargetPlatform == TargetPlatform.iOS;
