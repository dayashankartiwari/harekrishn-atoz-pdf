import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import 'mask_match.dart';
import 'design/n_sheet.dart';
import 'l10n.dart';

/// Shows the page with every recognised word boxed. The user taps words to hide.
/// Returns the boxes (in image pixels) of the chosen words.
class PickWordsPage extends StatefulWidget {
  const PickWordsPage({
    super.key,
    required this.image,
    required this.imageWidth,
    required this.imageHeight,
    required this.words,
  });

  final Uint8List image;
  final int imageWidth, imageHeight;
  final List<Word> words;

  @override
  State<PickWordsPage> createState() => _PickWordsPageState();
}

class _PickWordsPageState extends State<PickWordsPage> {
  final Set<int> _chosen = {};

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_chosen.isEmpty ? t('tapWords') : '${_chosen.length} chosen'),
        actions: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 12),
            child: Center(
              child: NGradientButton(
                label: t('mask'),
                height: 36,
                onTap: _chosen.isEmpty
                    ? null
                    : () => Navigator.pop(context, [for (final i in _chosen) widget.words[i].box]),
              ),
            ),
          ),
        ],
      ),
      body: InteractiveViewer(
        maxScale: 6,
        child: Center(
          child: AspectRatio(
            aspectRatio: widget.imageWidth / widget.imageHeight,
            child: LayoutBuilder(builder: (_, box) {
              final sx = box.maxWidth / widget.imageWidth, sy = box.maxHeight / widget.imageHeight;
              return Stack(children: [
                Positioned.fill(child: Image.memory(widget.image, fit: BoxFit.fill)),
                for (var i = 0; i < widget.words.length; i++)
                  Positioned(
                    left: widget.words[i].box.left * sx,
                    top: widget.words[i].box.top * sy,
                    width: widget.words[i].box.width * sx,
                    height: widget.words[i].box.height * sy,
                    child: GestureDetector(
                      onTap: () => setState(() => _chosen.contains(i) ? _chosen.remove(i) : _chosen.add(i)),
                      child: Container(
                        decoration: BoxDecoration(
                          color: _chosen.contains(i) ? Colors.black : Colors.indigo.withValues(alpha: 0.12),
                          border: Border.all(color: Colors.indigo, width: 0.7),
                        ),
                      ),
                    ),
                  ),
              ]);
            }),
          ),
        ),
      ),
    );
  }
}
