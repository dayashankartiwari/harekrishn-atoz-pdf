import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';
import '../l10n.dart';
import '../office_edit.dart';
import '../store.dart';

/// The Edit page for Word, Excel, PowerPoint and Text files saved in My Files.
/// Every paragraph, slide text or cell text is editable. Layout and pictures stay as they are.
class OfficeEditPage extends StatefulWidget {
  const OfficeEditPage({super.key, required this.doc});

  final ScanDoc doc;

  @override
  State<OfficeEditPage> createState() => _OfficeEditPageState();
}

class _OfficeEditPageState extends State<OfficeEditPage> {
  Uint8List? _bytes;
  OfficeText? _before;
  final List<List<TextEditingController>> _ctrls = [];
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final bytes = await widget.doc.file.readAsBytes();
      final read = readOfficeText(bytes, widget.doc.ext ?? '');
      if (!mounted) return;
      setState(() {
        _bytes = bytes;
        _before = read;
        for (final g in read.groups) {
          _ctrls.add([for (final s in g.texts) TextEditingController(text: s)]);
        }
      });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  @override
  void dispose() {
    for (final g in _ctrls) {
      for (final c in g) {
        c.dispose();
      }
    }
    super.dispose();
  }

  Future<void> _done() async {
    final before = _before;
    final bytes = _bytes;
    if (before == null || bytes == null || _saving) return;
    setState(() => _saving = true);
    try {
      final edited = OfficeText(before.ext, [
        for (var i = 0; i < before.groups.length; i++)
          OfficeGroup(before.groups[i].label, before.groups[i].part, [for (final c in _ctrls[i]) c.text]),
      ]);
      final out = writeOfficeText(bytes, edited, before);
      await widget.doc.file.writeAsBytes(out, flush: true);
      Store.revision.value++;
      if (!mounted) return;
      Navigator.pop(context);
      Store.showMyFiles.value++;
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text('${t('editWord')} · ${widget.doc.name}', maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(
              key: const Key('office_done'),
              onPressed: _before == null || _saving ? null : _done,
              child: Text(t('doneTitle')),
            ),
          ),
        ],
      ),
      body: _error != null
          ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!)))
          : _before == null
          ? Center(child: CircularProgressIndicator(color: tk.primary))
          : ListView(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
              children: [
                for (var gi = 0; gi < _ctrls.length; gi++) ...[
                  if (_before!.groups[gi].label.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
                      child: Text(_before!.groups[gi].label, style: const TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  for (var i = 0; i < _ctrls[gi].length; i++)
                    if (_before!.groups[gi].texts[i].trim().isNotEmpty || _before!.ext == 'txt')
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: TextField(
                          controller: _ctrls[gi][i],
                          minLines: 1,
                          maxLines: null,
                          decoration: InputDecoration(
                            filled: true,
                            fillColor: tk.panel,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                          ),
                        ),
                      ),
                ],
              ],
            ),
    );
  }
}
