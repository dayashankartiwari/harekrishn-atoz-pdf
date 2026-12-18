import 'dart:io';
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';
import '../l10n.dart';
import '../pdf_ops/pdf_engine.dart';
import '../pdf_ops/pdf_save_helper.dart';
import '../viewer_page.dart';

enum _WatermarkPageScope { all, current, selected }

class _PageScopeSelector extends StatelessWidget {
  const _PageScopeSelector({
    required this.scope,
    required this.pageCount,
    required this.currentPage,
    required this.selectedPages,
    required this.actionVerb,
    this.affectedCountOverride,
    required this.onScopeChanged,
    required this.onTogglePage,
  });

  final _WatermarkPageScope scope;
  final int pageCount;
  final int currentPage;
  final Set<int> selectedPages;
  final String actionVerb;
  final int? affectedCountOverride;
  final ValueChanged<_WatermarkPageScope> onScopeChanged;
  final ValueChanged<int> onTogglePage;

  int get affectedCount =>
      affectedCountOverride ??
      switch (scope) {
        _WatermarkPageScope.all => pageCount,
        _WatermarkPageScope.current => pageCount > 0 ? 1 : 0,
        _WatermarkPageScope.selected => selectedPages.length,
      };

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentedButton<_WatermarkPageScope>(
          showSelectedIcon: false,
          segments: [
            const ButtonSegment(
              value: _WatermarkPageScope.all,
              label: Text('All'),
            ),
            ButtonSegment(
              value: _WatermarkPageScope.current,
              label: Text('Current (${currentPage + 1})'),
            ),
            const ButtonSegment(
              value: _WatermarkPageScope.selected,
              label: Text('Selected'),
            ),
          ],
          selected: {scope},
          onSelectionChanged: (s) => onScopeChanged(s.first),
        ),
        if (scope == _WatermarkPageScope.selected && pageCount > 0) ...[
          const SizedBox(height: AppSpace.s8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (var i = 0; i < pageCount; i++)
                FilterChip(
                  label: Text('${i + 1}'),
                  selected: selectedPages.contains(i),
                  onSelected: (_) => onTogglePage(i),
                ),
            ],
          ),
        ],
        const SizedBox(height: 6),
        Text(
          '$actionVerb $affectedCount of $pageCount ${pageCount == 1 ? 'page' : 'pages'}',
          style: AppType.metadata(context).copyWith(
            color: affectedCount == 0 ? tk.destructive : tk.textSupporting,
          ),
        ),
      ],
    );
  }
}

class AddWatermarkScreen extends StatefulWidget {
  const AddWatermarkScreen({
    super.key,
    required this.sourceBytes,
    required this.sourceName,
    this.folder = '',
  });

  final Uint8List sourceBytes;
  final String sourceName;
  final String folder;

  @override
  State<AddWatermarkScreen> createState() => _AddWatermarkScreenState();
}

class _AddWatermarkScreenState extends State<AddWatermarkScreen> {
  PdfInspectInfo? _info;
  List<Uint8List> _thumbs = const [];
  bool _loading = true;
  bool _saving = false;
  String? _error;

  final _textCtrl = TextEditingController(text: 'CONFIDENTIAL');
  Uint8List? _logoPng;
  Color _color = const Color(0xFF4338E0);
  double _fontSize = 36;
  double _opacity = 0.28;
  double _angle = -32;
  WatermarkPlacement _placement = WatermarkPlacement.center;
  bool _tiled = false;
  _WatermarkPageScope _pageScope = _WatermarkPageScope.all;
  final Set<int> _selectedPages = {0};
  int _previewPage = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _textCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final info = await inspectPdfAsync(widget.sourceBytes);
      final thumbs = await renderPdfThumbnails(
        widget.sourceBytes,
        maxSide: 420,
      );
      if (!mounted) return;
      setState(() {
        _info = info;
        _thumbs = thumbs;
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '$e';
          _loading = false;
        });
      }
    }
  }

  Future<void> _pickLogo() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (picked == null) return;
    final bytes = await File(picked.path).readAsBytes();
    if (mounted) setState(() => _logoPng = bytes);
  }

  Set<int>? _targetPages() => switch (_pageScope) {
    _WatermarkPageScope.all => null,
    _WatermarkPageScope.current => {_previewPage},
    _WatermarkPageScope.selected => Set<int>.from(_selectedPages),
  };

  Future<void> _save() async {
    final info = _info;
    if (info == null || _saving) return;
    final targets = _targetPages();
    if (targets != null && targets.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select at least one page.')),
      );
      return;
    }
    if (!await confirmSignedPdfModification(context, info)) return;
    if (!mounted) return;
    setState(() => _saving = true);
    try {
      final spec = WatermarkSpec(
        text: _textCtrl.text.trim(),
        logoPng: _logoPng,
        color: _color,
        fontSize: _fontSize,
        opacity: _opacity,
        angleDeg: _angle,
        placement: _placement,
        tiled: _tiled,
      );
      final outBytes = await addWatermarkToPdfAsync(
        widget.sourceBytes,
        spec,
        targetPages: targets,
      );
      final saved = await savePdfCopyToStore(
        name: '${widget.sourceName} (watermarked)',
        folder: widget.folder,
        pdfBytes: outBytes,
      );
      if (!mounted) return;
      await Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) =>
              ViewerPage(doc: saved, confirmationMessage: t('pdfSavedSuccess')),
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final thumb = _previewPage < _thumbs.length ? _thumbs[_previewPage] : null;
    return Scaffold(
      backgroundColor: tk.canvas,
      appBar: AppBar(
        backgroundColor: tk.canvas,
        title: Text(t('addWatermarkTitle')),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(_error!),
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(AppSpace.s16),
              children: [
                if (thumb != null)
                  Container(
                    height: 220,
                    decoration: BoxDecoration(
                      color: tk.panel,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: tk.glassBorder),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Image.memory(thumb, fit: BoxFit.contain),
                        IgnorePointer(
                          child: Opacity(
                            opacity: _opacity,
                            child: Transform.rotate(
                              angle: _angle * 3.14159 / 180,
                              child: _logoPng != null
                                  ? Image.memory(
                                      _logoPng!,
                                      width: 96,
                                      height: 96,
                                    )
                                  : Text(
                                      _textCtrl.text,
                                      style: TextStyle(
                                        color: _color,
                                        fontSize: (_fontSize * 0.5).clamp(
                                          12,
                                          32,
                                        ),
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: AppSpace.s12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _textCtrl,
                        onChanged: (_) => setState(() => _logoPng = null),
                        decoration: const InputDecoration(
                          labelText: 'Watermark text',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: _pickLogo,
                      icon: const Icon(Icons.image_outlined, size: 18),
                      label: const Text('Logo'),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.s12),
                Row(
                  children: [
                    for (final c in const [
                      Color(0xFF4338E0),
                      Color(0xFFC82333),
                      Color(0xFF151522),
                      Color(0xFF0F766E),
                    ])
                      Padding(
                        padding: const EdgeInsets.only(right: 10),
                        child: InkWell(
                          onTap: () => setState(() => _color = c),
                          child: CircleAvatar(
                            radius: 14,
                            backgroundColor: c,
                            child: _color == c
                                ? const Icon(
                                    Icons.check,
                                    size: 15,
                                    color: Colors.white,
                                  )
                                : null,
                          ),
                        ),
                      ),
                    const Spacer(),
                    ChoiceChip(
                      label: const Text('Tiled'),
                      selected: _tiled,
                      onSelected: (v) => setState(() => _tiled = v),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.s8),
                Text(
                  'Opacity (${(_opacity * 100).round()}%)',
                  style: AppType.metadata(context),
                ),
                Slider(
                  value: _opacity,
                  min: 0.1,
                  max: 0.85,
                  onChanged: (v) => setState(() => _opacity = v),
                ),
                Text(
                  'Angle (${_angle.round()}°)',
                  style: AppType.metadata(context),
                ),
                Slider(
                  value: _angle,
                  min: -60,
                  max: 60,
                  onChanged: (v) => setState(() => _angle = v),
                ),
                Text(
                  'Size (${_fontSize.round()} pt)',
                  style: AppType.metadata(context),
                ),
                Slider(
                  value: _fontSize,
                  min: 18,
                  max: 64,
                  onChanged: (v) => setState(() => _fontSize = v),
                ),
                SegmentedButton<WatermarkPlacement>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                      value: WatermarkPlacement.top,
                      label: Text('Top'),
                    ),
                    ButtonSegment(
                      value: WatermarkPlacement.center,
                      label: Text('Center'),
                    ),
                    ButtonSegment(
                      value: WatermarkPlacement.bottom,
                      label: Text('Bottom'),
                    ),
                  ],
                  selected: {_placement},
                  onSelectionChanged: (s) =>
                      setState(() => _placement = s.first),
                ),
                const SizedBox(height: AppSpace.s12),
                if (_info != null && _info!.pageCount > 1) ...[
                  Row(
                    children: [
                      Text(
                        'Preview page ${_previewPage + 1} of ${_info!.pageCount}',
                        style: AppType.metadata(context),
                      ),
                      const Spacer(),
                      IconButton(
                        icon: const Icon(Icons.chevron_left_rounded),
                        onPressed: _previewPage > 0
                            ? () => setState(() => _previewPage--)
                            : null,
                      ),
                      IconButton(
                        icon: const Icon(Icons.chevron_right_rounded),
                        onPressed: _previewPage < _info!.pageCount - 1
                            ? () => setState(() => _previewPage++)
                            : null,
                      ),
                    ],
                  ),
                ],
                _PageScopeSelector(
                  scope: _pageScope,
                  pageCount: _info?.pageCount ?? 1,
                  currentPage: _previewPage,
                  selectedPages: _selectedPages,
                  actionVerb: 'Applies to',
                  onScopeChanged: (s) => setState(() => _pageScope = s),
                  onTogglePage: (idx) => setState(() {
                    if (!_selectedPages.remove(idx)) {
                      _selectedPages.add(idx);
                    }
                  }),
                ),
              ],
            ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.s16),
          child: FilledButton(
            onPressed:
                _saving ||
                    _loading ||
                    _error != null ||
                    (_pageScope == _WatermarkPageScope.selected &&
                        _selectedPages.isEmpty)
                ? null
                : _save,
            child: _saving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text('Save a copy'),
          ),
        ),
      ),
    );
  }
}

class RemoveWatermarkScreen extends StatefulWidget {
  const RemoveWatermarkScreen({
    super.key,
    required this.sourceBytes,
    required this.sourceName,
    this.folder = '',
  });

  final Uint8List sourceBytes;
  final String sourceName;
  final String folder;

  @override
  State<RemoveWatermarkScreen> createState() => _RemoveWatermarkScreenState();
}

class _RemoveWatermarkScreenState extends State<RemoveWatermarkScreen> {
  PdfInspectInfo? _info;
  final Set<String> _selectedIds = {};
  _WatermarkPageScope _pageScope = _WatermarkPageScope.all;
  final Set<int> _selectedPages = {0};
  final int _currentPage = 0;
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final info = await inspectPdfAsync(widget.sourceBytes);
      if (!mounted) return;
      setState(() {
        _info = info;
        _selectedIds.addAll(info.watermarks.map((w) => w.id));
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '$e';
          _loading = false;
        });
      }
    }
  }

  Set<int>? _targetPages() => switch (_pageScope) {
    _WatermarkPageScope.all => null,
    _WatermarkPageScope.current => {_currentPage},
    _WatermarkPageScope.selected => Set<int>.from(_selectedPages),
  };

  int _affectedRemoveCount(List<DetectedWatermark> wms) {
    final wmPages = <int>{};
    for (final wm in wms) {
      if (_selectedIds.contains(wm.id)) {
        wmPages.addAll(wm.pages);
      }
    }
    final scopePages = _targetPages();
    if (scopePages == null) return wmPages.length;
    return wmPages.where(scopePages.contains).length;
  }

  Future<void> _remove() async {
    final info = _info;
    if (info == null || _saving || _selectedIds.isEmpty) return;
    final targets = _targetPages();
    if (targets != null && targets.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select at least one page.')),
      );
      return;
    }
    if (!await confirmSignedPdfModification(context, info)) return;
    if (!mounted) return;
    setState(() => _saving = true);
    try {
      final outBytes = await removeWatermarkFromPdfAsync(
        widget.sourceBytes,
        watermarkIds: _selectedIds.toList(),
        targetPages: targets,
      );
      final saved = await savePdfCopyToStore(
        name: '${widget.sourceName} (cleaned)',
        folder: widget.folder,
        pdfBytes: outBytes,
      );
      if (!mounted) return;
      await Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) =>
              ViewerPage(doc: saved, confirmationMessage: t('pdfSavedSuccess')),
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final wms = _info?.watermarks ?? const <DetectedWatermark>[];
    return Scaffold(
      backgroundColor: tk.canvas,
      appBar: AppBar(
        backgroundColor: tk.canvas,
        title: Text(t('removeWatermarkTitle')),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(_error!),
              ),
            )
          : wms.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'No removable watermark found. Try the original document.',
                  textAlign: TextAlign.center,
                  style: AppType.body(context),
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(AppSpace.s16),
              children: [
                Text(
                  'Detected watermark objects',
                  style: AppType.section(context),
                ),
                const SizedBox(height: AppSpace.s8),
                for (final wm in wms)
                  CheckboxListTile(
                    value: _selectedIds.contains(wm.id),
                    title: Text(wm.label),
                    subtitle: Text(
                      'Pages: ${(wm.pages.toList()..sort()).map((p) => p + 1).join(', ')}',
                    ),
                    onChanged: (v) => setState(() {
                      v == true
                          ? _selectedIds.add(wm.id)
                          : _selectedIds.remove(wm.id);
                    }),
                  ),
                const SizedBox(height: AppSpace.s16),
                Text('Pages to clean', style: AppType.section(context)),
                const SizedBox(height: AppSpace.s8),
                _PageScopeSelector(
                  scope: _pageScope,
                  pageCount: _info?.pageCount ?? 1,
                  currentPage: _currentPage,
                  selectedPages: _selectedPages,
                  actionVerb: 'Removes from',
                  affectedCountOverride: _affectedRemoveCount(wms),
                  onScopeChanged: (s) => setState(() => _pageScope = s),
                  onTogglePage: (idx) => setState(() {
                    if (!_selectedPages.remove(idx)) {
                      _selectedPages.add(idx);
                    }
                  }),
                ),
              ],
            ),
      bottomNavigationBar: wms.isNotEmpty
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(AppSpace.s16),
                child: FilledButton(
                  onPressed:
                      _saving ||
                          _selectedIds.isEmpty ||
                          (_pageScope == _WatermarkPageScope.selected &&
                              _selectedPages.isEmpty)
                      ? null
                      : _remove,
                  child: _saving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(t('removeWatermarkTitle')),
                ),
              ),
            )
          : null,
    );
  }
}
