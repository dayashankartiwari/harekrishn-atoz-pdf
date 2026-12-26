import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// One counted thing, as a position inside the picture. Both numbers run from 0 to 1.
class CountSpot {
  const CountSpot(this.x, this.y);

  final double x, y;
}

/// Counts small objects of one kind that lie apart on a plain background (pills, coins, rods, boxes).
/// [dark] is true for dark objects on a light surface. [sensitivity] runs from 0 (only clear objects)
/// to 1 (also faint ones). Objects that touch are split by their size against the typical object:
/// a piece [splitAt] times bigger than typical is cut in several, and pieces under [smallest] times typical are dust.
List<CountSpot> countObjects(
  img.Image src, {
  bool dark = true,
  double sensitivity = 0.5,
  double splitAt = 1.6,
  double smallest = 0.3,
}) {
  final scale = 420 / math.max(src.width, src.height);
  final w = math.max(16, (src.width * scale).round()), h = math.max(16, (src.height * scale).round());
  final small = img.gaussianBlur(
    img.copyResize(src, width: w, height: h, interpolation: img.Interpolation.average),
    radius: 1,
  );
  final g = Float32List(w * h);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final p = small.getPixel(x, y);
      g[y * w + x] = 0.299 * p.r + 0.587 * p.g + 0.114 * p.b;
    }
  }
  // Mean of the neighbourhood with an integral image, so shadows and uneven light do not matter.
  final integral = Float64List((w + 1) * (h + 1));
  for (var y = 0; y < h; y++) {
    var row = 0.0;
    for (var x = 0; x < w; x++) {
      row += g[y * w + x];
      integral[(y + 1) * (w + 1) + x + 1] = integral[y * (w + 1) + x + 1] + row;
    }
  }
  final r = math.max(8, math.min(w, h) ~/ 6);
  final c = 16 - sensitivity.clamp(0.0, 1.0) * 12;
  final mask = Uint8List(w * h);
  for (var y = 0; y < h; y++) {
    final y0 = math.max(0, y - r), y1 = math.min(h, y + r + 1);
    for (var x = 0; x < w; x++) {
      final x0 = math.max(0, x - r), x1 = math.min(w, x + r + 1);
      final sum = integral[y1 * (w + 1) + x1] - integral[y0 * (w + 1) + x1] - integral[y1 * (w + 1) + x0] + integral[y0 * (w + 1) + x0];
      final mean = sum / ((x1 - x0) * (y1 - y0));
      final v = g[y * w + x];
      mask[y * w + x] = (dark ? v < mean - c : v > mean + c) ? 1 : 0;
    }
  }
  // Connected pieces, 8 neighbours.
  final label = Int32List(w * h);
  final pieces = <List<int>>[];
  final stack = <int>[];
  for (var i = 0; i < mask.length; i++) {
    if (mask[i] == 0 || label[i] != 0) continue;
    final id = pieces.length + 1;
    final px = <int>[];
    stack.add(i);
    label[i] = id;
    while (stack.isNotEmpty) {
      final cur = stack.removeLast();
      px.add(cur);
      final cx = cur % w, cy = cur ~/ w;
      for (var dy = -1; dy <= 1; dy++) {
        for (var dx = -1; dx <= 1; dx++) {
          final nx = cx + dx, ny = cy + dy;
          if (nx < 0 || ny < 0 || nx >= w || ny >= h) continue;
          final n = ny * w + nx;
          if (mask[n] == 1 && label[n] == 0) {
            label[n] = id;
            stack.add(n);
          }
        }
      }
    }
    pieces.add(px);
  }
  final minArea = math.max(6, (w * h * 0.00012).round());
  final kept = pieces.where((p) => p.length >= minArea && p.length < w * h * 0.5).toList();
  if (kept.isEmpty) return const [];
  // Objects of one kind are all about the same size. A busy picture (keyboard, screen, texture) gives
  // hundreds of pieces of mixed sizes, and that is not a count, so nothing is shown.
  final ordered = kept.map((p) => p.length).toList()..sort();
  final median = ordered[ordered.length ~/ 2].toDouble();
  final alike = ordered.where((n) => n >= median * 0.35 && n <= median * 6).length;
  if (kept.length > 300 || alike < kept.length * 0.6) return const [];
  // The typical object is a single one, so it is taken from the smaller sizes: merged pieces are always bigger.
  final sizes = kept.map((p) => p.length).toList()..sort();
  final typical = sizes[(sizes.length * 0.3).floor().clamp(0, sizes.length - 1)].toDouble();
  final out = <CountSpot>[];
  for (final p in kept) {
    if (p.length < typical * smallest) continue;
    final n = p.length > typical * splitAt ? math.max(1, (p.length / typical).round()) : 1;
    if (n == 1) {
      var sx = 0.0, sy = 0.0;
      for (final i in p) {
        sx += i % w;
        sy += i ~/ w;
      }
      out.add(CountSpot((sx / p.length + 0.5) / w, (sy / p.length + 0.5) / h));
    } else {
      out.addAll(_split(p, n, w, h));
    }
  }
  return out;
}

/// Puts [n] centres inside one merged piece, with a few rounds of k-means on its pixels.
List<CountSpot> _split(List<int> px, int n, int w, int h) {
  final rnd = math.Random(7);
  final cx = List<double>.filled(n, 0), cy = List<double>.filled(n, 0);
  for (var k = 0; k < n; k++) {
    final i = px[(px.length * (k + rnd.nextDouble() * 0.5) / n).floor().clamp(0, px.length - 1)];
    cx[k] = (i % w).toDouble();
    cy[k] = (i ~/ w).toDouble();
  }
  for (var it = 0; it < 8; it++) {
    final sx = List<double>.filled(n, 0), sy = List<double>.filled(n, 0), cnt = List<int>.filled(n, 0);
    for (final i in px) {
      final x = (i % w).toDouble(), y = (i ~/ w).toDouble();
      var best = 0;
      var bd = double.infinity;
      for (var k = 0; k < n; k++) {
        final d = (x - cx[k]) * (x - cx[k]) + (y - cy[k]) * (y - cy[k]);
        if (d < bd) {
          bd = d;
          best = k;
        }
      }
      sx[best] += x;
      sy[best] += y;
      cnt[best]++;
    }
    for (var k = 0; k < n; k++) {
      if (cnt[k] > 0) {
        cx[k] = sx[k] / cnt[k];
        cy[k] = sy[k] / cnt[k];
      }
    }
  }
  return [for (var k = 0; k < n; k++) CountSpot((cx[k] + 0.5) / w, (cy[k] + 0.5) / h)];
}
