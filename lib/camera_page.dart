import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import 'design/empty_state.dart';
import 'design/tokens.dart';
import 'l10n.dart';

/// Camera that keeps taking photos until Done. Full quality, nothing is resized.
/// Returns the file paths of the photos taken.
class CameraPage extends StatefulWidget {
  const CameraPage({super.key});

  @override
  State<CameraPage> createState() => _CameraPageState();
}

class _CameraPageState extends State<CameraPage> with WidgetsBindingObserver {
  CameraController? _c;
  final List<String> _shots = [];
  String? _error;
  bool _busy = false;
  FlashMode _flash = FlashMode.off;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  Future<void> _start() async {
    try {
      final cams = await availableCameras();
      if (cams.isEmpty) throw StateError('No camera found on this phone');
      final back = cams.firstWhere((c) => c.lensDirection == CameraLensDirection.back, orElse: () => cams.first);
      final c = CameraController(back, ResolutionPreset.max, enableAudio: false, imageFormatGroup: ImageFormatGroup.jpeg);
      await c.initialize();
      await c.setFlashMode(_flash);
      if (!mounted) {
        await c.dispose();
        return;
      }
      setState(() => _c = c);
    } on CameraException catch (e) {
      setState(() => _error = e.code == 'CameraAccessDenied'
          ? 'Camera permission is off. Allow it in the phone Settings, Apps, Harekrishn AtoZ PDF, Permissions.'
          : 'Camera error: ${e.code} ${e.description ?? ''}');
    } catch (e) {
      setState(() => _error = '$e');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    final c = _c;
    if (c == null || !c.value.isInitialized) return;
    if (s == AppLifecycleState.inactive) {
      c.dispose();
      setState(() => _c = null);
    } else if (s == AppLifecycleState.resumed) {
      _start();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _c?.dispose();
    super.dispose();
  }

  Future<void> _shoot() async {
    final c = _c;
    if (c == null || _busy) return;
    setState(() => _busy = true);
    try {
      final f = await c.takePicture();
      HapticFeedback.lightImpact();
      setState(() => _shots.add(f.path));
    } on CameraException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not take the photo: ${e.code}')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggleFlash() async {
    final next = _flash == FlashMode.off ? FlashMode.auto : (_flash == FlashMode.auto ? FlashMode.torch : FlashMode.off);
    await _c?.setFlashMode(next);
    setState(() => _flash = next);
  }

  Future<void> _pickPhotosFallback() async {
    final files = await ImagePicker().pickMultiImage();
    if (!mounted || files.isEmpty) return;
    Navigator.pop(context, [for (final f in files) f.path]);
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    final tk = AppTokens.of(context);
    return PopScope(
      canPop: false,
      // Back is the same as Done: keep what was taken.
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _shots);
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpace.s24),
                    child: EmptyState(
                      icon: Icons.no_photography_outlined,
                      title: t('camera'),
                      subtitle: _error!,
                      primaryLabel: t('photos'),
                      onPrimary: _pickPhotosFallback,
                      secondaryLabel: t('close'),
                      onSecondary: () => Navigator.pop(context, _shots),
                    ),
                  ),
                )
              : c == null || !c.value.isInitialized
                  ? const Center(child: CircularProgressIndicator())
                  : Column(children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: AppSpace.s8, vertical: AppSpace.s4),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            IconButton(
                              color: Colors.white,
                              tooltip: t('close'),
                              icon: const Icon(Icons.close_rounded),
                              onPressed: () => Navigator.pop(context, _shots),
                            ),
                            IconButton(
                              color: Colors.white,
                              tooltip: t('flash'),
                              icon: Icon(_flash == FlashMode.off
                                  ? Icons.flash_off_rounded
                                  : _flash == FlashMode.auto
                                      ? Icons.flash_auto_rounded
                                      : Icons.flash_on_rounded),
                              onPressed: _toggleFlash,
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Center(child: CameraPreview(c)),
                            IgnorePointer(
                              child: Padding(
                                padding: const EdgeInsets.all(AppSpace.s24),
                                child: Container(
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(color: tk.capture.withValues(alpha: 0.45), width: 1.5),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        color: Colors.black,
                        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          if (_shots.isNotEmpty)
                            SizedBox(
                              height: 56,
                              child: ListView(scrollDirection: Axis.horizontal, children: [
                                for (final p in _shots)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 6),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(6),
                                      child: Image.file(File(p), width: 44, height: 56, fit: BoxFit.cover, cacheWidth: 120),
                                    ),
                                  ),
                              ]),
                            ),
                          const SizedBox(height: 8),
                          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                            IconButton(
                              color: Colors.white,
                              tooltip: t('photos'),
                              icon: const Icon(Icons.photo_library_outlined),
                              onPressed: _pickPhotosFallback,
                            ),
                            GestureDetector(
                              onTap: _shoot,
                              child: Container(
                                width: 72,
                                height: 72,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: _busy ? Colors.grey : Colors.white,
                                  border: Border.all(color: Colors.white54, width: 4),
                                ),
                              ),
                            ),
                            FilledButton(
                              onPressed: () => Navigator.pop(context, _shots),
                              child: Text(_shots.isEmpty ? t('close') : '${t('done')} (${_shots.length})'),
                            ),
                          ]),
                        ]),
                      ),
                    ]),
        ),
      ),
    );
  }
}
