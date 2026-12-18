import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../design/document_row.dart';
import '../design/tokens.dart';
import '../l10n.dart';
import '../store.dart';
import '../viewer_page.dart';

/// Revision 04 PDF creation confirmation screen ("Saved in My Files").
/// Displays an animated checkmark, real PDF thumbnail, filename, page count,
/// actual file size, Share / Open PDF / Save to device actions, and one Done button.
class PdfSuccessScreen extends StatefulWidget {
  const PdfSuccessScreen({
    super.key,
    required this.doc,
  });

  final ScanDoc doc;

  @override
  State<PdfSuccessScreen> createState() => _PdfSuccessScreenState();
}

class _PdfSuccessScreenState extends State<PdfSuccessScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
  );
  bool _savingToDevice = false;

  @override
  void initState() {
    super.initState();
    _ctrl.forward();
    HapticFeedback.mediumImpact();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _share() async {
    final box = context.findRenderObject() as RenderBox?;
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(widget.doc.pdf.path, mimeType: 'application/pdf')],
        sharePositionOrigin: box == null ? null : box.localToGlobal(Offset.zero) & box.size,
      ),
    );
  }

  Future<void> _openPdf() async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => ViewerPage(doc: widget.doc)),
    );
  }

  Future<void> _saveToDevice() async {
    if (_savingToDevice) return;
    setState(() => _savingToDevice = true);
    try {
      final bytes = await widget.doc.pdf.readAsBytes();
      final out = await FilePicker.saveFile(
        dialogTitle: t('savePhone'),
        fileName: '${widget.doc.name}.pdf',
        bytes: bytes,
      );
      if (out != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(t('savedToDevice'))),
        );
      }
    } finally {
      if (mounted) setState(() => _savingToDevice = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final reduce = shouldReduceMotion(context);
    final doc = widget.doc;
    final sizeLabel = formatBytes(doc.pdfSizeBytes);
    final meta = [
      formatPagesCount(doc.pages),
      if (sizeLabel.isNotEmpty) sizeLabel,
    ].join(' · ');

    Widget checkBadge = Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        color: tk.capture.withValues(alpha: 0.16),
        shape: BoxShape.circle,
      ),
      child: Icon(Icons.check_circle_rounded, size: 36, color: tk.capture),
    );

    if (!reduce) {
      checkBadge = FadeTransition(
        opacity: CurvedAnimation(parent: _ctrl, curve: Curves.easeOut),
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.72, end: 1.0).animate(
            CurvedAnimation(parent: _ctrl, curve: Curves.easeOutBack),
          ),
          child: checkBadge,
        ),
      );
    }

    return Scaffold(
      backgroundColor: tk.canvas,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: (box.maxHeight - 44).clamp(0, double.infinity)),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(child: checkBadge),
                      const SizedBox(height: 16),
                      Text(
                        t('savedInMyFiles'),
                        textAlign: TextAlign.center,
                        style: AppType.pageTitle(context).copyWith(fontSize: 22),
                      ),
                      const SizedBox(height: 24),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: tk.panel,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: tk.glassBorder),
                        ),
                        child: Column(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                width: 124,
                                height: 164,
                                color: tk.raised,
                                child: doc.thumb.existsSync()
                                    ? Image.file(
                                        doc.thumb,
                                        fit: BoxFit.contain,
                                        cacheWidth: 320,
                                      )
                                    : Icon(
                                        Icons.picture_as_pdf_rounded,
                                        size: 48,
                                        color: tk.textSupporting,
                                      ),
                              ),
                            ),
                            const SizedBox(height: 14),
                            Text(
                              '${doc.name}.pdf',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: AppType.toolTitle(context).copyWith(fontSize: 16),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              meta,
                              textAlign: TextAlign.center,
                              style: AppType.metadata(context),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _share,
                              icon: const Icon(Icons.ios_share_rounded, size: 18),
                              label: Text(t('shareBtn')),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _openPdf,
                              icon: const Icon(Icons.open_in_new_rounded, size: 18),
                              label: Text(t('openPdf')),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextButton.icon(
                        onPressed: _savingToDevice ? null : _saveToDevice,
                        icon: const Icon(Icons.download_rounded, size: 18),
                        label: Text(t('savePhone')),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(t('done')),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
