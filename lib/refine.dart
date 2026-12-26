import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import 'imaging.dart' show PageFilter, applyFilter;
import 'smart_scan.dart';

/// The clean-up steps of the Edit page. Each takes a picture and gives the cleaned one back (JPEG).
/// They run in a background isolate, so the screen stays smooth.
enum RefineStep { straighten, edges, background, noFingers, sharpen, polish }

Future<Uint8List> refine(Uint8List bytes, RefineStep step) async {
  if (step == RefineStep.sharpen) return applyFilter(bytes, PageFilter.sharp);
  final out = await compute(_run, (bytes, step.index));
  if (step == RefineStep.polish) return applyFilter(out, PageFilter.sharp);
  return out;
}

Uint8List _run((Uint8List, int) a) {
  var im = img.decodeImage(a.$1)!;
  if (im.numChannels != 3) im = im.convert(numChannels: 3);
  switch (RefineStep.values[a.$2]) {
    case RefineStep.straighten:
      final angle = skewAngle(im);
      if (angle != 0) im = rotateSmall(im, angle);
    case RefineStep.edges:
      im = trimBorder(im);
    case RefineStep.background:
      im = flattenShading(im);
    case RefineStep.noFingers:
      im = removeFingers(im);
    case RefineStep.polish:
      im = autoEnhance(im);
    case RefineStep.sharpen:
      break;
  }
  return img.encodeJpg(im, quality: 92);
}

/// Puts the picture on a white page of the shape [heightOverWidth], so nothing is cut off.
/// A picture that is wider than tall gets the same shape turned on its side.
Future<Uint8List> fitToPage(Uint8List bytes, double heightOverWidth) => compute(_fit, (bytes, heightOverWidth));

Uint8List _fit((Uint8List, double) a) {
  final im = img.decodeImage(a.$1)!.convert(numChannels: 3);
  final ratio = im.width > im.height ? 1 / a.$2 : a.$2; // height over width
  var w = im.width, h = im.height;
  if (h / w < ratio) {
    h = (w * ratio).round();
  } else {
    w = (h / ratio).round();
  }
  final page = img.Image(width: w, height: h, numChannels: 3);
  img.fill(page, color: img.ColorRgb8(255, 255, 255));
  img.compositeImage(page, im, dstX: (w - im.width) ~/ 2, dstY: (h - im.height) ~/ 2);
  return img.encodeJpg(page, quality: 92);
}

/// How many degrees the page text is tilted, from a small copy of the picture. 0 when it looks straight.
Future<double> tiltOf(Uint8List bytes) => compute(_tilt, bytes);

double _tilt(Uint8List bytes) {
  final im = img.decodeImage(bytes);
  return im == null ? 0 : skewAngle(im);
}
