/// Finds a document in a photo and straightens it. Plain Dart (package:image only).
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'edge_detect.dart';

/// Four corners as fractions (0 to 1) of the picture width and height.
class Quad {
  const Quad(this.tl, this.tr, this.br, this.bl);

  final (double, double) tl, tr, br, bl;

  static const full = Quad((0, 0), (1, 0), (1, 1), (0, 1));

  List<(double, double)> get points => [tl, tr, br, bl];

  bool get isFull => points.every((p) =>
      (p.$1 < 0.003 || p.$1 > 0.997) && (p.$2 < 0.003 || p.$2 > 0.997));

  Quad withPoint(int i, (double, double) p) => Quad(i == 0 ? p : tl, i == 1 ? p : tr, i == 2 ? p : br, i == 3 ? p : bl);
}

/// Returns the document corners, or null when no clear document is found.
/// Straight page edges first (works on shadows and low contrast), then a light/dark blob.
Quad? detectDocument(img.Image src) {
  final scale = 400 / math.max(src.width, src.height);
  final w = math.max(16, (src.width * scale).round()), h = math.max(16, (src.height * scale).round());
  final small = img.copyResize(src, width: w, height: h, interpolation: img.Interpolation.average);
  final all = candidates(edgeMap(small));
  (double, double) f((double, double) p) => ((p.$1 / w).clamp(0.0, 1.0), (p.$2 / h).clamp(0.0, 1.0));
  // Clear straight edges first. A crumpled or shadowed page gets a second, looser pass.
  for (final (minE, avgE, minArea) in const [(0.6, 0.8, 0.22), (0.45, 0.65, 0.2)]) {
    final cs = all
        .where((c) => c.min >= minE && c.avg >= avgE && c.area >= minArea && c.area < 0.95)
        .toList()
      ..sort((a, b) => (b.area * b.avg).compareTo(a.area * a.avg));
    for (final c in cs) {
      final q = c.pts;
      final quad = Quad(f(q[0]), f(q[1]), f(q[2]), f(q[3]));
      if (isValidQuad(quad) && _paperLike(small, quad)) return quad;
    }
  }
  final blob = _detectBlob(src);
  return (blob != null && isValidQuad(blob) && _paperLike(small, blob)) ? blob : null;
}

/// A photo of a street or a room is not a page: the inside of a page is bright and nearly colourless.
bool _paperLike(img.Image im, Quad q) {
  var n = 0, bright = 0, grey = 0;
  const k = 20;
  for (var i = 0; i < k; i++) {
    for (var j = 0; j < k; j++) {
      final u = (i + 0.5) / k, v = (j + 0.5) / k;
      final tx = q.tl.$1 + (q.tr.$1 - q.tl.$1) * u, ty = q.tl.$2 + (q.tr.$2 - q.tl.$2) * u;
      final bx = q.bl.$1 + (q.br.$1 - q.bl.$1) * u, by = q.bl.$2 + (q.br.$2 - q.bl.$2) * u;
      final x = ((tx + (bx - tx) * v) * (im.width - 1)).round().clamp(0, im.width - 1);
      final y = ((ty + (by - ty) * v) * (im.height - 1)).round().clamp(0, im.height - 1);
      final p = im.getPixel(x, y);
      final mx = math.max(p.r, math.max(p.g, p.b)).toDouble(), mn = math.min(p.r, math.min(p.g, p.b)).toDouble();
      n++;
      if (mx > 110) bright++;
      if (mx == 0 || (mx - mn) / mx < 0.3) grey++;
    }
  }
  return bright / n >= 0.6 && grey / n >= 0.6;
}

/// Validates convexity, non-crossing edges, minimum area (>= 22%), and edge lengths.
bool isValidQuad(Quad q) {
  final pts = q.points;
  double? sign;
  var area2 = 0.0;
  for (var i = 0; i < 4; i++) {
    final a = pts[i];
    final b = pts[(i + 1) % 4];
    final c = pts[(i + 2) % 4];
    final dx1 = b.$1 - a.$1, dy1 = b.$2 - a.$2;
    final dx2 = c.$1 - b.$1, dy2 = c.$2 - b.$2;
    if (dx1 * dx1 + dy1 * dy1 < 0.04) return false; // edge < 0.20
    final cross = dx1 * dy2 - dy1 * dx2;
    if (cross.abs() < 1e-4) return false;
    sign ??= cross > 0 ? 1.0 : -1.0;
    if ((cross > 0 ? 1.0 : -1.0) != sign) return false;
    area2 += a.$1 * b.$2 - b.$1 * a.$2;
  }
  return (area2.abs() * 0.5) >= 0.22;
}

Quad? _detectBlob(img.Image src) {
  final scale = 320 / math.max(src.width, src.height);
  final w = math.max(16, (src.width * scale).round()), h = math.max(16, (src.height * scale).round());
  final small = img.gaussianBlur(
      img.copyResize(src, width: w, height: h, interpolation: img.Interpolation.average), radius: 2);
  final g = Uint8List(w * h);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final p = small.getPixel(x, y);
      g[y * w + x] = (0.299 * p.r + 0.587 * p.g + 0.114 * p.b).round().clamp(0, 255);
    }
  }
  final t = _otsu(g);
  Quad? best;
  var bestScore = 0.0;
  for (final bright in [true, false]) {
    final mask = Uint8List(w * h);
    for (var i = 0; i < g.length; i++) {
      mask[i] = (bright ? g[i] > t : g[i] <= t) ? 1 : 0;
    }
    final c = _largestComponent(mask, w, h);
    if (c == null) continue;
    final quadArea = _area([c.tl, c.tr, c.br, c.bl]);
    if (quadArea <= 0) continue;
    final frac = quadArea / (w * h), fill = c.area / quadArea;
    final touches = [c.left, c.right, c.top, c.bottom].where((b) => b).length;
    if (frac < 0.12 || frac > 0.97 || fill < 0.78 || touches >= 3) continue;
    final score = frac * fill;
    if (score > bestScore) {
      bestScore = score;
      (double, double) f((int, int) p) => ((p.$1 + 0.5) / w, (p.$2 + 0.5) / h);
      best = Quad(f(c.tl), f(c.tr), f(c.br), f(c.bl));
    }
  }
  return best;
}

int _otsu(Uint8List g) {
  final hist = List<int>.filled(256, 0);
  for (final v in g) {
    hist[v]++;
  }
  final total = g.length;
  var sum = 0.0;
  for (var i = 0; i < 256; i++) {
    sum += i * hist[i];
  }
  var wb = 0, sumB = 0.0, best = 0.0, thr = 128;
  for (var i = 0; i < 256; i++) {
    wb += hist[i];
    if (wb == 0) continue;
    final wf = total - wb;
    if (wf == 0) break;
    sumB += i * hist[i];
    final mb = sumB / wb, mf = (sum - sumB) / wf;
    final between = wb * wf * (mb - mf) * (mb - mf);
    if (between > best) {
      best = between;
      thr = i;
    }
  }
  return thr;
}

class _Comp {
  _Comp(this.area, this.tl, this.tr, this.br, this.bl, this.left, this.right, this.top, this.bottom);

  final int area;
  final (int, int) tl, tr, br, bl;
  final bool left, right, top, bottom;
}

_Comp? _largestComponent(Uint8List mask, int w, int h) {
  final label = Int32List(w * h);
  final stack = Int32List(w * h);
  var bestArea = 0, bestLabel = 0, next = 0;
  for (var s = 0; s < mask.length; s++) {
    if (mask[s] == 0 || label[s] != 0) continue;
    next++;
    var sp = 0, area = 0;
    stack[sp++] = s;
    label[s] = next;
    while (sp > 0) {
      final i = stack[--sp];
      area++;
      final x = i % w, y = i ~/ w;
      if (x > 0 && mask[i - 1] == 1 && label[i - 1] == 0) { label[i - 1] = next; stack[sp++] = i - 1; }
      if (x < w - 1 && mask[i + 1] == 1 && label[i + 1] == 0) { label[i + 1] = next; stack[sp++] = i + 1; }
      if (y > 0 && mask[i - w] == 1 && label[i - w] == 0) { label[i - w] = next; stack[sp++] = i - w; }
      if (y < h - 1 && mask[i + w] == 1 && label[i + w] == 0) { label[i + w] = next; stack[sp++] = i + w; }
    }
    if (area > bestArea) {
      bestArea = area;
      bestLabel = next;
    }
  }
  if (bestArea < w * h * 0.05) return null;
  // Extreme points of the shape: the corners of its outline.
  (int, int)? tl, tr, br, bl;
  var minS = 1 << 30, maxS = -(1 << 30), minD = 1 << 30, maxD = -(1 << 30);
  var left = false, right = false, top = false, bottom = false;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      if (label[y * w + x] != bestLabel) continue;
      if (x == 0) left = true;
      if (x == w - 1) right = true;
      if (y == 0) top = true;
      if (y == h - 1) bottom = true;
      final s = x + y, d = x - y;
      if (s < minS) { minS = s; tl = (x, y); }
      if (s > maxS) { maxS = s; br = (x, y); }
      if (d > maxD) { maxD = d; tr = (x, y); }
      if (d < minD) { minD = d; bl = (x, y); }
    }
  }
  return _Comp(bestArea, tl!, tr!, br!, bl!, left, right, top, bottom);
}

double _area(List<(int, int)> p) {
  var a = 0.0;
  for (var i = 0; i < p.length; i++) {
    final j = (i + 1) % p.length;
    a += p[i].$1 * p[j].$2 - p[j].$1 * p[i].$2;
  }
  return a / 2; // positive when the corners run top-left, top-right, bottom-right, bottom-left
}

/// Cuts out the quad. A straight rectangle is copied pixel for pixel, anything
/// tilted is straightened with bilinear sampling at full resolution.
img.Image warpQuad(img.Image src, Quad q) {
  final w = src.width, h = src.height;
  final p = [for (final c in q.points) (c.$1 * w, c.$2 * h)];
  double dist((double, double) a, (double, double) b) => math.sqrt(math.pow(a.$1 - b.$1, 2) + math.pow(a.$2 - b.$2, 2));
  final outW = math.max(dist(p[0], p[1]), dist(p[3], p[2])).round().clamp(1, 20000);
  final outH = math.max(dist(p[0], p[3]), dist(p[1], p[2])).round().clamp(1, 20000);

  final straight = (p[0].$2 - p[1].$2).abs() < 2 && (p[3].$2 - p[2].$2).abs() < 2 &&
      (p[0].$1 - p[3].$1).abs() < 2 && (p[1].$1 - p[2].$1).abs() < 2;
  if (straight) {
    final x = p.map((e) => e.$1).reduce(math.min).round().clamp(0, w - 1);
    final y = p.map((e) => e.$2).reduce(math.min).round().clamp(0, h - 1);
    return img.copyCrop(src, x: x, y: y, width: math.min(outW, w - x), height: math.min(outH, h - y));
  }

  // Square to quad mapping (Heckbert).
  final x0 = p[0].$1, y0 = p[0].$2, x1 = p[1].$1, y1 = p[1].$2;
  final x2 = p[2].$1, y2 = p[2].$2, x3 = p[3].$1, y3 = p[3].$2;
  final sx = x0 - x1 + x2 - x3, sy = y0 - y1 + y2 - y3;
  double a, b, c = x0, d, e, f = y0, gg, hh;
  if (sx.abs() < 1e-9 && sy.abs() < 1e-9) {
    a = x1 - x0; b = x3 - x0; d = y1 - y0; e = y3 - y0; gg = 0; hh = 0;
  } else {
    final dx1 = x1 - x2, dx2 = x3 - x2, dy1 = y1 - y2, dy2 = y3 - y2;
    final den = dx1 * dy2 - dx2 * dy1;
    gg = (sx * dy2 - dx2 * sy) / den;
    hh = (dx1 * sy - sx * dy1) / den;
    a = x1 - x0 + gg * x1; b = x3 - x0 + hh * x3;
    d = y1 - y0 + gg * y1; e = y3 - y0 + hh * y3;
  }

  final rgb = src.getBytes(order: img.ChannelOrder.rgb);
  final out = Uint8List(outW * outH * 3);
  var o = 0;
  for (var j = 0; j < outH; j++) {
    final v = (j + 0.5) / outH;
    for (var i = 0; i < outW; i++) {
      final u = (i + 0.5) / outW;
      final k = gg * u + hh * v + 1;
      final X = ((a * u + b * v + c) / k).clamp(0.0, w - 1.001);
      final Y = ((d * u + e * v + f) / k).clamp(0.0, h - 1.001);
      final xi = X.floor(), yi = Y.floor();
      final fx = X - xi, fy = Y - yi;
      final i00 = (yi * w + xi) * 3, i10 = i00 + 3, i01 = i00 + w * 3, i11 = i01 + 3;
      for (var ch = 0; ch < 3; ch++) {
        final top = rgb[i00 + ch] * (1 - fx) + rgb[i10 + ch] * fx;
        final bot = rgb[i01 + ch] * (1 - fx) + rgb[i11 + ch] * fx;
        out[o++] = (top * (1 - fy) + bot * fy).round();
      }
    }
  }
  return img.Image.fromBytes(width: outW, height: outH, bytes: out.buffer, numChannels: 3);
}
