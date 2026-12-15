import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

typedef Pt = (double, double);

class EdgeMap {
  EdgeMap(this.w, this.h, this.gx, this.gy, this.mag);

  final int w, h;
  final Float32List gx, gy, mag;
}

EdgeMap edgeMap(img.Image small) {
  final w = small.width, h = small.height;
  final blur = img.gaussianBlur(small, radius: 2);
  final g = Float32List(w * h);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final p = blur.getPixel(x, y);
      g[y * w + x] = (0.299 * p.r + 0.587 * p.g + 0.114 * p.b).toDouble();
    }
  }
  final gx = Float32List(w * h), gy = Float32List(w * h), mag = Float32List(w * h);
  for (var y = 1; y < h - 1; y++) {
    for (var x = 1; x < w - 1; x++) {
      final i = y * w + x;
      final a = g[i - w - 1], b = g[i - w], c = g[i - w + 1], d = g[i - 1], f = g[i + 1], j = g[i + w - 1], k = g[i + w], l = g[i + w + 1];
      final sx = (c + 2 * f + l) - (a + 2 * d + j), sy = (j + 2 * k + l) - (a + 2 * b + c);
      gx[i] = sx / 8;
      gy[i] = sy / 8;
      mag[i] = math.sqrt(sx * sx + sy * sy) / 8;
    }
  }
  return EdgeMap(w, h, gx, gy, mag);
}

double percentile(Float32List v, double p) {
  final s = Float32List.fromList(v)..sort();
  return s[(s.length * p).floor().clamp(0, s.length - 1)];
}

class Line {
  Line(this.theta, this.rho, this.votes);

  final double theta; // radians, direction of the normal
  final double rho;
  final double votes;
}

/// Strong straight lines as (angle, distance), the two families: near vertical and near horizontal.
(List<Line>, List<Line>) findLines(EdgeMap e, double edgeThr) {
  final diag = math.sqrt(e.w * e.w + e.h * e.h).ceil();
  final nR = 2 * diag + 1;
  final acc = Float32List(180 * nR);
  final cosT = List<double>.generate(180, (t) => math.cos(t * math.pi / 180));
  final sinT = List<double>.generate(180, (t) => math.sin(t * math.pi / 180));
  for (var y = 1; y < e.h - 1; y++) {
    for (var x = 1; x < e.w - 1; x++) {
      final i = y * e.w + x;
      final m = e.mag[i];
      if (m < edgeThr) continue;
      var phi = (math.atan2(e.gy[i], e.gx[i]) * 180 / math.pi).round();
      for (var dt = -4; dt <= 4; dt++) {
        final t = ((phi + dt) % 180 + 180) % 180;
        final rho = (x * cosT[t] + y * sinT[t]).round() + diag;
        acc[t * nR + rho] += m;
      }
    }
  }
  List<Line> peaks(bool vertical) {
    final out = <Line>[];
    double top = 0;
    final ts = vertical ? [for (var t = 0; t <= 28; t++) t, for (var t = 152; t < 180; t++) t] : [for (var t = 62; t <= 118; t++) t];
    for (final t in ts) {
      for (var r = 0; r < nR; r++) {
        top = math.max(top, acc[t * nR + r].toDouble());
      }
    }
    for (final t in ts) {
      for (var r = 6; r < nR - 6; r++) {
        final v = acc[t * nR + r];
        if (v < top * 0.12) continue;
        var isMax = true;
        for (var dt = -5; dt <= 5 && isMax; dt++) {
          final t2 = ((t + dt) % 180 + 180) % 180;
          for (var dr = -6; dr <= 6; dr++) {
            if (dt == 0 && dr == 0) continue;
            final o = acc[t2 * nR + r + dr];
            if (o > v || (o == v && (dt < 0 || (dt == 0 && dr < 0)))) {
              isMax = false;
              break;
            }
          }
        }
        if (isMax) out.add(Line(t * math.pi / 180, (r - diag).toDouble(), v.toDouble()));
      }
    }
    out.sort((a, b) => b.votes.compareTo(a.votes));
    return out.take(8).toList();
  }
  return (peaks(true), peaks(false));
}

Pt? intersect(Line a, Line b) {
  final ca = math.cos(a.theta), sa = math.sin(a.theta), cb = math.cos(b.theta), sb = math.sin(b.theta);
  final det = ca * sb - sa * cb;
  if (det.abs() < 1e-6) return null;
  return ((a.rho * sb - sa * b.rho) / det, (ca * b.rho - a.rho * cb) / det);
}

/// Share of points along the four sides that sit on a clear edge, as (average, weakest side).
(double, double) support(EdgeMap e, List<Pt> q, double thr) {
  final sides = <double>[];
  for (var s = 0; s < 4; s++) {
    final a = q[s], b = q[(s + 1) % 4];
    final dx = b.$1 - a.$1, dy = b.$2 - a.$2, len = math.sqrt(dx * dx + dy * dy);
    if (len < 4) return (0, 0);
    final nx = -dy / len, ny = dx / len;
    var ok = 0, n = 0;
    final steps = math.max(20, (len / 3).round());
    for (var t = 0; t < steps; t++) {
      final px = a.$1 + dx * (t + 0.5) / steps, py = a.$2 + dy * (t + 0.5) / steps;
      n++;
      if (px < 3 || py < 3 || px > e.w - 4 || py > e.h - 4) { ok++; continue; } // cut off by the photo edge
      var best = 0.0;
      for (var o = -3; o <= 3; o++) {
        final x = (px + nx * o).round(), y = (py + ny * o).round();
        if (x < 1 || y < 1 || x >= e.w - 1 || y >= e.h - 1) continue;
        final i = y * e.w + x;
        best = math.max(best, (e.gx[i] * nx + e.gy[i] * ny).abs());
      }
      if (best >= thr) ok++;
    }
    sides.add(ok / n);
  }
  return (sides.reduce((a, b) => a + b) / 4, sides.reduce(math.min));
}

double polyArea(List<Pt> p) {
  var a = 0.0;
  for (var i = 0; i < 4; i++) {
    final j = (i + 1) % 4;
    a += p[i].$1 * p[j].$2 - p[j].$1 * p[i].$2;
  }
  return a / 2;
}

class Candidate {
  Candidate(this.pts, this.avg, this.min, this.area);

  final List<Pt> pts; // TL, TR, BR, BL in pixels
  final double avg, min, area; // area as a fraction of the picture
}

List<Candidate> candidates(EdgeMap e, {double? thrOverride}) {
  final edgeThr = percentile(e.mag, 0.88);
  final supThr = thrOverride ?? math.max(4.0, percentile(e.mag, 0.80));
  final (vs, hs) = findLines(e, edgeThr);
  final out = <Candidate>[];
  for (var i = 0; i < hs.length; i++) {
    for (var j = i + 1; j < hs.length; j++) {
      for (var k = 0; k < vs.length; k++) {
        for (var l = k + 1; l < vs.length; l++) {
          final h1 = hs[i], h2 = hs[j], v1 = vs[k], v2 = vs[l];
          Pt? c(Line h, Line v) => intersect(h, v);
          final pts = [c(h1, v1), c(h1, v2), c(h2, v1), c(h2, v2)];
          if (pts.any((p) => p == null)) continue;
          final p = pts.cast<Pt>();
          // order: top two (smaller y), bottom two; left before right
          final byY = [...p]..sort((a, b) => a.$2.compareTo(b.$2));
          final top = [byY[0], byY[1]]..sort((a, b) => a.$1.compareTo(b.$1));
          final bot = [byY[2], byY[3]]..sort((a, b) => a.$1.compareTo(b.$1));
          final q = [top[0], top[1], bot[1], bot[0]];
          if (q.any((c) => c.$1 < -0.1 * e.w || c.$1 > 1.1 * e.w || c.$2 < -0.1 * e.h || c.$2 > 1.1 * e.h)) continue;
          final area = polyArea(q) / (e.w * e.h);
          if (area < 0.15 || area > 1.05) continue;
          // sides must be a sensible shape: opposite sides similar in length
          double d(Pt a, Pt b) => math.sqrt(math.pow(a.$1 - b.$1, 2) + math.pow(a.$2 - b.$2, 2));
          final wT = d(q[0], q[1]), wB = d(q[3], q[2]), hL = d(q[0], q[3]), hR = d(q[1], q[2]);
          if (math.min(wT, wB) / math.max(wT, wB) < 0.6 || math.min(hL, hR) / math.max(hL, hR) < 0.6) continue;
          final (avg, mn) = support(e, q, supThr);
          out.add(Candidate(q, avg, mn, area));
        }
      }
    }
  }
  return out;
}
