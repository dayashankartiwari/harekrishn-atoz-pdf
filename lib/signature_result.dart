import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'package:material_ui/material_ui.dart';

import 'design/glass_surface.dart' show showGlassSheet;
import 'l10n.dart';
import 'signatures.dart';

// The first choice keeps the colour the ink has in the photo.
const _inks = [(keepInkColour, 'sigInkNone'), (0x111111, 'sigInkBlack'), (0x1B3FA8, 'sigInkBlue'), (0xB3261E, 'sigInkRed')];

/// [png] with the given fractions cut from each side (the transparency is kept).
Uint8List trimSignature(Uint8List png, double left, double right, double top, double bottom) {
  final im = img.decodePng(png);
  if (im == null) return png;
  final x0 = (im.width * left).round().clamp(0, im.width - 2);
  final y0 = (im.height * top).round().clamp(0, im.height - 2);
  final x1 = (im.width * (1 - right)).round().clamp(x0 + 1, im.width);
  final y1 = (im.height * (1 - bottom)).round().clamp(y0 + 1, im.height);
  return img.encodePng(img.copyCrop(im, x: x0, y: y0, width: x1 - x0, height: y1 - y0));
}

/// Four sliders that cut the edges of the signature picture. Returns the trimmed picture, or null when closed.
Future<Uint8List?> _adjustCrop(BuildContext context, Uint8List png) {
  return showGlassSheet<Uint8List>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) {
      var l = 0.0, r = 0.0, tp = 0.0, b = 0.0;
      return StatefulBuilder(
        builder: (ctx, setS) {
          Widget slider(String key, String label, double v, ValueChanged<double> on) => Row(children: [
                SizedBox(width: 64, child: Text(t(label), style: const TextStyle(fontWeight: FontWeight.w700))),
                Expanded(child: Slider(key: Key(key), value: v, max: 0.4, onChanged: (x) => setS(() => on(x)))),
              ]);
          final shown = trimSignature(png, l, r, tp, b);
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Container(
                  height: 120,
                  width: double.infinity,
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.black12)),
                  padding: const EdgeInsets.all(12),
                  child: Image.memory(shown, fit: BoxFit.contain),
                ),
                slider('sig_trim_l', 'sigTrimLeft', l, (x) => l = x),
                slider('sig_trim_r', 'sigTrimRight', r, (x) => r = x),
                slider('sig_trim_t', 'sigTrimTop', tp, (x) => tp = x),
                slider('sig_trim_b', 'sigTrimBottom', b, (x) => b = x),
                SizedBox(width: double.infinity, child: FilledButton(key: const Key('sig_trim_apply'), onPressed: () => Navigator.pop(ctx, shown), child: Text(t('sigApply')))),
              ]),
            ),
          );
        },
      );
    },
  );
}

/// After a signature photo: shows the extracted ink on a paper-like card, lets the user pick the ink colour,
/// and keeps it only when they tap Save. Returns true when saved.
Future<bool> showSignatureResult(BuildContext context, Uint8List png) async {
  final saved = await showGlassSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) {
      var ink = 0;
      var base = png; // after Adjust crop, before the ink colour
      var shown = png;
      return StatefulBuilder(
        builder: (ctx, setS) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t('sigResultTitle'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              Container(
                key: const Key('sig_preview'),
                height: 130,
                width: double.infinity,
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.black12)),
                padding: const EdgeInsets.all(12),
                child: Image.memory(shown, fit: BoxFit.contain),
              ),
              const SizedBox(height: 12),
              Wrap(spacing: 8, children: [
                for (var i = 0; i < _inks.length; i++)
                  ChoiceChip(
                    key: Key('sig_ink_$i'),
                    avatar: CircleAvatar(backgroundColor: Color(0xFF000000 | _inks[i].$1), radius: 7),
                    label: Text(t(_inks[i].$2)),
                    selected: ink == i,
                    onSelected: (_) => setS(() {
                      ink = i;
                      shown = _inks[i].$1 == keepInkColour ? base : recolorSignature(base, _inks[i].$1);
                    }),
                  ),
              ]),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  key: const Key('sig_adjust'),
                  onPressed: () async {
                    final cut = await _adjustCrop(ctx, base);
                    if (cut == null) return;
                    setS(() {
                      base = cut;
                      shown = _inks[ink].$1 == keepInkColour ? base : recolorSignature(base, _inks[ink].$1);
                    });
                  },
                  child: Text(t('sigAdjust')),
                ),
              ),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: OutlinedButton(key: const Key('sig_retake'), onPressed: () => Navigator.pop(ctx, false), child: Text(t('sigRetake')))),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    key: const Key('sig_save'),
                    onPressed: () async {
                      await SignatureLibrary.save(shown);
                      if (ctx.mounted) Navigator.pop(ctx, true);
                    },
                    child: Text(t('save')),
                  ),
                ),
              ]),
              const SizedBox(height: 8),
              Text(t('sigWhereUsed'), style: const TextStyle(fontSize: 12, color: Colors.grey)),
            ]),
          ),
        ),
      );
    },
  );
  return saved ?? false;
}
