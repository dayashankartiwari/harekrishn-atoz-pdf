import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'l10n.dart';
import 'design/glass_surface.dart' show showGlassSheet;
import 'design/platform_icons.dart';

/// Reads QR codes and barcodes with the camera or from a picture in the gallery.
class QrPage extends StatefulWidget {
  const QrPage({super.key, this.source = 'camera'});

  /// camera, gallery or files: gallery and files open the picture chooser at once.
  final String source;

  @override
  State<QrPage> createState() => _QrPageState();
}

class _QrPageState extends State<QrPage> {
  final _controller = MobileScannerController();
  bool _showing = false;

  @override
  void initState() {
    super.initState();
    if (widget.source == 'gallery') {
      WidgetsBinding.instance.addPostFrameCallback((_) => _fromGallery());
    } else if (widget.source == 'files') {
      WidgetsBinding.instance.addPostFrameCallback((_) => _fromFiles());
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _result(String value) async {
    if (_showing) return;
    _showing = true;
    await _controller.stop();
    if (!mounted) return;
    final uri = Uri.tryParse(value);
    final isLink = uri != null && (uri.scheme == 'http' || uri.scheme == 'https');
    await showGlassSheet<void>(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Flexible(child: SingleChildScrollView(child: SelectableText(value))),
          const SizedBox(height: 12),
          Wrap(spacing: 8, children: [
            OutlinedButton.icon(
              icon: const Icon(Icons.copy),
              label: Text(t('copy')),
              onPressed: () => Clipboard.setData(ClipboardData(text: value)),
            ),
            OutlinedButton.icon(
              icon: const Icon(Icons.share),
              label: Text(t('shareBtn')),
              onPressed: () => SharePlus.instance.share(ShareParams(text: value)),
            ),
            if (isLink)
              FilledButton.icon(
                icon: const Icon(Icons.open_in_browser),
                label: Text(t('openLink')),
                onPressed: () async {
                  if (!await launchUrl(uri, mode: LaunchMode.externalApplication) && ctx.mounted) {
                    ScaffoldMessenger.of(ctx)
                        .showSnackBar(const SnackBar(content: Text('Could not open the link')));
                  }
                },
              ),
          ]),
        ]),
      ),
    );
    _showing = false;
    if (mounted) await _controller.start();
  }

  Future<void> _fromFiles() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['jpg', 'jpeg', 'png'],
    );
    final path = files.isEmpty ? null : files.first.path;
    if (path != null) await _readPicture(path);
  }

  Future<void> _fromGallery() async {
    final f = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (f == null) return;
    await _readPicture(f.path);
  }

  Future<void> _readPicture(String path) async {
    final r = await _controller.analyzeImage(path);
    final v = r?.barcodes.map((b) => b.rawValue).whereType<String>().firstOrNull;
    if (!mounted) return;
    if (v == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('No QR code or barcode found in that picture')));
    } else {
      await _result(v);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(t('qr')), actions: [
          IconButton(
              tooltip: t('torch'), icon: const Icon(Icons.flashlight_on), onPressed: _controller.toggleTorch),
          IconButton(
              tooltip: t('readGallery'),
              icon: Icon(photosIcon),
              onPressed: _fromGallery),
        ]),
        body: MobileScanner(
          controller: _controller,
          onDetect: (c) {
            final v = c.barcodes.map((b) => b.rawValue).whereType<String>().firstOrNull;
            if (v != null) _result(v);
          },
          errorBuilder: (_, e) => Center(child: Text('Camera error: ${e.errorCode.name}')),
        ),
      );
}
