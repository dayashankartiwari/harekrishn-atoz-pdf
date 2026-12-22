import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import 'crop_page.dart';
import 'imaging.dart';

/// Walks through the photos one by one: the document edges are found for each,
/// the user can adjust the corners or keep the whole photo. Used for camera,
/// gallery and Drive pictures. Returns the cropped (or untouched) pictures.
Future<List<Uint8List>> cropFlow(BuildContext context, List<Uint8List> pictures) async {
  final out = <Uint8List>[];
  var autoRest = false;
  var i = 0;
  while (i < pictures.length) {
    final pic = pictures[i];
    if (autoRest) {
      i++;
      final q = await detectQuad(pic);
      out.add(q == null ? pic : await cropToQuad(pic, q));
      continue;
    }
    if (!context.mounted) throw StateError('The screen was closed while cropping');
    final r = await Navigator.push<CropDecision>(
        context, MaterialPageRoute(builder: (_) => CropPage(image: pic, index: i + 1, total: pictures.length)));
    if (r?.back == true) {
      if (i == 0) return pictures; // back on the first photo: keep all photos as they are
      i--;
      out.removeLast();
      continue;
    }
    out.add(r?.quad == null ? pic : await cropToQuad(pic, r!.quad!));
    if (r?.autoForRest == true) autoRest = true;
    i++;
  }
  return out;
}
