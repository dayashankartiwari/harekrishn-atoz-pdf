import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'l10n.dart';
import 'design/glass_surface.dart' show showGlassSheet;
import 'design/add_sheet.dart' show galleryName;
import 'design/sf_icons.dart';

/// Reads QR codes and barcodes with the camera or from a picture in the gallery.
class QrPage extends StatefulWidget {
  const QrPage({super.key, this.source = 'camera'});

  /// camera, gallery or files: gallery and files open the picture chooser at once.
  final String source;

  @override
  State<QrPage> createState() => _QrPageState();
}

class _QrPageState extends State<QrPage> {
  late MobileScannerController _controller = _newController();
  bool _showing = false;
  bool _auto = true;
  bool _highRes = true;
  bool _torch = false;
  double _zoom = 0;
  String? _lastSeen;

  MobileScannerController _newController() =>
      MobileScannerController(cameraResolution: _highRes ? const Size(1920, 1080) : const Size(1280, 720));

  Future<void> _toggleResolution() async {
    final old = _controller;
    setState(() {
      _highRes = !_highRes;
      _torch = false;
      _zoom = 0;
      _controller = _newController();
    });
    await old.dispose();
  }

  void _toggleTorch() {
    _controller.toggleTorch();
    setState(() => _torch = !_torch);
  }

  void _cycleZoom() {
    _zoom = _zoom == 0 ? 0.3 : (_zoom == 0.3 ? 0.6 : 0);
    _controller.setZoomScale(_zoom);
    setState(() {});
  }

  String get _zoomLabel => _zoom == 0 ? '1x' : (_zoom == 0.3 ? '2x' : '4x');

  void _shutter() {
    final v = _lastSeen;
    if (v == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('No QR code or barcode in view')));
    } else {
      _result(v);
    }
  }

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

  Widget _pill(Widget child, {VoidCallback? onTap, bool on = false, double? w}) => GestureDetector(
        onTap: onTap,
        child: Container(
          width: w,
          height: 46,
          padding: w == null ? const EdgeInsets.symmetric(horizontal: 14) : null,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? const Color(0xD96E96FF) : const Color(0xA6141E3C),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0x2EFFFFFF)),
          ),
          child: DefaultTextStyle(
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14),
            child: IconTheme(data: const IconThemeData(color: Colors.white, size: 22), child: child),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(fit: StackFit.expand, children: [
        MobileScanner(
          controller: _controller,
          onDetect: (c) {
            final v = c.barcodes.map((b) => b.rawValue).whereType<String>().firstOrNull;
            if (v == null) return;
            _lastSeen = v;
            if (_auto) _result(v);
          },
          errorBuilder: (_, e) => Center(
              child: Text('Camera error: ${e.errorCode.name}', style: const TextStyle(color: Colors.white))),
        ),
        Positioned(
          top: pad.top + 10,
          left: 16,
          right: 16,
          child: Row(children: [
            _pill(const Icon(Icons.close_rounded), w: 46, onTap: () => Navigator.maybePop(context)),
            const Spacer(),
            _pill(Text(_auto ? 'Auto' : 'Manual'), onTap: () => setState(() => _auto = !_auto)),
            const SizedBox(width: 8),
            _pill(Icon(_torch ? Icons.flash_on_rounded : Icons.flash_off_rounded),
                w: 46, onTap: _toggleTorch, on: _torch),
          ]),
        ),
        Positioned(
          left: 20,
          right: 20,
          bottom: pad.bottom + 140,
          child: Row(children: [
            _pill(Text(_zoomLabel), w: 56, onTap: _cycleZoom),
            const Spacer(),
            _pill(Text(_highRes ? 'High' : 'Standard'), onTap: _toggleResolution),
          ]),
        ),
        Positioned(
          left: 36,
          right: 36,
          bottom: pad.bottom + 36,
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Tooltip(
              message: galleryName(),
              child: _pill(const SfIcon('gallery', size: 24, color: Colors.white), w: 52, onTap: _fromGallery),
            ),
            GestureDetector(
              onTap: _shutter,
              child: Container(
                width: 84,
                height: 84,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0x59FFFFFF),
                  border: Border.all(color: const Color(0xCCFFFFFF), width: 2),
                ),
                child: Container(
                    width: 64, height: 64, decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white)),
              ),
            ),
            _pill(const Icon(Icons.check_rounded), w: 52, onTap: () => Navigator.maybePop(context)),
          ]),
        ),
      ]),
    );
  }
}
