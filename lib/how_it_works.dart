import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import 'ar_support.dart';
import 'camera_page.dart' show CameraMode;
import 'l10n.dart';

String _clipName(CameraMode m, bool ar) => switch (m) {
  CameraMode.count => 'count',
  CameraMode.area => ar ? 'area_ar' : 'area_flat',
  CameraMode.math => 'math',
  CameraMode.qr => 'qr',
  CameraMode.document => 'document',
  CameraMode.idCard => 'id_card',
  CameraMode.passport => 'passport',
  CameraMode.signature => 'signature',
  CameraMode.receipt => 'receipt',
};

/// The path of the short clip that shows [mode] working, in the set made for this phone (Android or iPhone).
String howItWorksAsset(CameraMode mode, {required bool ios, bool ar = false}) =>
    'assets/howto/${ios ? 'ios' : 'android'}/${_clipName(mode, ar)}.mp4';

/// "How it works": a short clip of the mode in use. If the clip cannot play, the three written steps are shown instead
/// (Count and Area) so the button is never empty.
Future<void> showHowItWorks(BuildContext context, CameraMode mode) async {
  final ar = mode == CameraMode.area && await ArSupport.available();
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF14161C),
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (_) => _HowSheet(mode: mode, asset: howItWorksAsset(mode, ios: Platform.isIOS, ar: ar)),
  );
}

class _HowSheet extends StatefulWidget {
  const _HowSheet({required this.mode, required this.asset});

  final CameraMode mode;
  final String asset;

  @override
  State<_HowSheet> createState() => _HowSheetState();
}

class _HowSheetState extends State<_HowSheet> {
  VideoPlayerController? _c;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      // Fail early when the clip is not in the app, instead of showing a black box.
      await rootBundle.load(widget.asset);
      final c = VideoPlayerController.asset(widget.asset);
      await c.initialize();
      await c.setLooping(false);
      if (!mounted) {
        await c.dispose();
        return;
      }
      setState(() => _c = c);
      await c.play();
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  void _toggle() {
    final c = _c;
    if (c == null) return;
    if (c.value.position >= c.value.duration) {
      c.seekTo(Duration.zero);
      c.play();
    } else {
      c.value.isPlaying ? c.pause() : c.play();
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height * 0.78;
    if (_failed) return _StepsCard(mode: widget.mode);
    final c = _c;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Text(t('howItWorks'), style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: height - 120,
            child: c == null
                ? const Center(child: CircularProgressIndicator())
                : GestureDetector(
                    key: const Key('how_video'),
                    onTap: _toggle,
                    child: Stack(alignment: Alignment.center, children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: AspectRatio(aspectRatio: c.value.aspectRatio, child: VideoPlayer(c)),
                      ),
                      ValueListenableBuilder<VideoPlayerValue>(
                        valueListenable: c,
                        builder: (_, v, _) => v.isPlaying
                            ? const SizedBox.shrink()
                            : const Icon(Icons.play_circle_fill, size: 64, color: Colors.white70),
                      ),
                    ]),
                  ),
          ),
          if (c != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: VideoProgressIndicator(c, allowScrubbing: true, colors: const VideoProgressColors(playedColor: Color(0xFF6EA8FF))),
            ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(key: const Key('cam_how_close'), onPressed: () => Navigator.pop(context), child: Text(t('gotIt'))),
          ),
        ]),
      ),
    );
  }
}

class _StepsCard extends StatelessWidget {
  const _StepsCard({required this.mode});

  final CameraMode mode;

  @override
  Widget build(BuildContext context) {
    final count = mode == CameraMode.count;
    final steps = count ? ['howCount1', 'howCount2', 'howCount3'] : ['howArea1', 'howArea2', 'howArea3'];
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t(count ? 'howCountTitle' : 'howAreaTitle'), style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 14),
          for (var i = 0; i < steps.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                CircleAvatar(
                  radius: 13,
                  backgroundColor: const Color(0xFF6EA8FF),
                  child: Text('${i + 1}', style: const TextStyle(color: Colors.black, fontWeight: FontWeight.w800)),
                ),
                const SizedBox(width: 12),
                Expanded(child: Text(t(steps[i]), style: const TextStyle(color: Colors.white, fontSize: 15))),
              ]),
            ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(key: const Key('cam_how_close'), onPressed: () => Navigator.pop(context), child: Text(t('gotIt'))),
          ),
        ]),
      ),
    );
  }
}
