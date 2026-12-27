import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import 'design/glass_surface.dart' show showGlassSheet;
import 'l10n.dart';
import 'signatures.dart';

const _inks = [(0x111111, 'sigInkBlack'), (0x1B3FA8, 'sigInkBlue'), (0xB3261E, 'sigInkRed')];

/// After a signature photo: shows the extracted ink on a paper-like card, lets the user pick the ink colour,
/// and keeps it only when they tap Save. Returns true when saved.
Future<bool> showSignatureResult(BuildContext context, Uint8List png) async {
  final saved = await showGlassSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) {
      var ink = 0;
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
                      shown = recolorSignature(png, _inks[i].$1);
                    }),
                  ),
              ]),
              const SizedBox(height: 14),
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
