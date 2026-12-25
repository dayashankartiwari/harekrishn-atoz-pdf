import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Pure Dart page analysis and clean-up used by the smart scanner. No Flutter imports, so it
/// runs in an isolate and can be tested on a desktop.

enum DocKind { idCard, receipt, whiteboard, page }

img.Image _smallGray(img.Image im, int maxSide) {
  final scale = maxSide / math.max(im.width, im.height);
  final small = scale >= 1
      ? im.clone()
      : img.copyResize(
          im,
          width: (im.width * scale).round().clamp(1, im.width),
          height: (im.height * scale).round().clamp(1, im.height),
          interpolation: img.Interpolation.average,
        );
  return img.grayscale(small);
}

/// Variance of the Laplacian on a 480 px copy. Sharp text pages score high, blurry ones low.
double blurScore(img.Image im) {
  final g = _smallGray(im, 480);
  final w = g.width, h = g.height;
  if (w < 3 || h < 3) return 1000;
  double sum = 0, sumSq = 0;
  var n = 0;
  for (var y = 1; y < h - 1; y++) {
    for (var x = 1; x < w - 1; x++) {
      final c = g.getPixel(x, y).r.toDouble();
      final l =
          4 * c -
          g.getPixel(x - 1, y).r -
          g.getPixel(x + 1, y).r -
          g.getPixel(x, y - 1).r -
          g.getPixel(x, y + 1).r;
      sum += l;
      sumSq += l * l;
      n++;
    }
  }
  final mean = sum / n;
  return sumSq / n - mean * mean;
}

/// Angle in degrees to pass to [rotateSmall] so the text lines become horizontal.
/// Returns 0 when the page has too little text to tell.
double skewAngle(img.Image im) {
  final g = _smallGray(im, 400);
  final w = g.width, h = g.height;
  var total = 0.0;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      total += g.getPixel(x, y).r;
    }
  }
  final mean = total / (w * h);
  final xs = <int>[], ys = <int>[];
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      if (g.getPixel(x, y).r < mean - 45) {
        xs.add(x);
        ys.add(y);
      }
    }
  }
  if (xs.length < 300) return 0;
  final step = math.max(1, xs.length ~/ 25000);
  double score(double deg) {
    final a = deg * math.pi / 180;
    final c = math.cos(a), s = math.sin(a);
    final bins = List<int>.filled(w + h + 4, 0);
    final off = w;
    for (var i = 0; i < xs.length; i += step) {
      final yy = (ys[i] * c - xs[i] * s).round() + off;
      if (yy >= 0 && yy < bins.length) bins[yy]++;
    }
    var sq = 0.0;
    for (final b in bins) {
      sq += b * b;
    }
    return sq;
  }

  var best = 0.0, bestScore = score(0);
  for (var d = -10.0; d <= 10.0; d += 0.5) {
    final sc = score(d);
    if (sc > bestScore) {
      bestScore = sc;
      best = d;
    }
  }
  for (var d = best - 0.5; d <= best + 0.5; d += 0.1) {
    final sc = score(d);
    if (sc > bestScore) {
      bestScore = sc;
      best = d;
    }
  }
  // Only trust a clear peak over the straight position.
  if (best.abs() < 0.4 || bestScore < score(0) * 1.04) return 0;
  return -best;
}

/// Turns the page by a small angle and fills the corners with the paper colour.
img.Image rotateSmall(img.Image im, double degrees) {
  if (degrees == 0) return im;
  final paper = _paperColour(im);
  final w = im.width, h = im.height;
  final src = im.getBytes(order: img.ChannelOrder.rgb);
  final out = Uint8List(w * h * 3);
  // Clockwise turn about the centre. Each output pixel looks up where it came from (bilinear).
  final rad = degrees * math.pi / 180;
  final cs = math.cos(rad), sn = math.sin(rad);
  final cx = (w - 1) / 2, cy = (h - 1) / 2;
  var o = 0;
  for (var y = 0; y < h; y++) {
    final dy = y - cy;
    for (var x = 0; x < w; x++) {
      final dx = x - cx;
      final sx = dx * cs + dy * sn + cx;
      final sy = -dx * sn + dy * cs + cy;
      if (sx < 0 || sy < 0 || sx > w - 1 || sy > h - 1) {
        out[o++] = paper.$1;
        out[o++] = paper.$2;
        out[o++] = paper.$3;
        continue;
      }
      final x0 = sx.floor(), y0 = sy.floor();
      final x1 = x0 + 1 < w ? x0 + 1 : x0, y1 = y0 + 1 < h ? y0 + 1 : y0;
      final fx = sx - x0, fy = sy - y0;
      final i00 = (y0 * w + x0) * 3, i10 = (y0 * w + x1) * 3;
      final i01 = (y1 * w + x0) * 3, i11 = (y1 * w + x1) * 3;
      for (var c = 0; c < 3; c++) {
        final top = src[i00 + c] * (1 - fx) + src[i10 + c] * fx;
        final bot = src[i01 + c] * (1 - fx) + src[i11 + c] * fx;
        out[o++] = (top * (1 - fy) + bot * fy).round();
      }
    }
  }
  return img.Image.fromBytes(width: w, height: h, bytes: out.buffer, numChannels: 3);
}

/// Median colour of the bright pixels, which is the paper.
(int, int, int) _paperColour(img.Image im) {
  final rs = <int>[], gs = <int>[], bs = <int>[];
  final stepX = math.max(1, im.width ~/ 60),
      stepY = math.max(1, im.height ~/ 60);
  for (var y = 0; y < im.height; y += stepY) {
    for (var x = 0; x < im.width; x += stepX) {
      final p = im.getPixel(x, y);
      final l = 0.299 * p.r + 0.587 * p.g + 0.114 * p.b;
      if (l > 150) {
        rs.add(p.r.toInt());
        gs.add(p.g.toInt());
        bs.add(p.b.toInt());
      }
    }
  }
  if (rs.isEmpty) return (255, 255, 255);
  rs.sort();
  gs.sort();
  bs.sort();
  return (rs[rs.length ~/ 2], gs[gs.length ~/ 2], bs[bs.length ~/ 2]);
}

/// Slides a window of +-[r] pixels along rows then columns and keeps the brightest value.
/// Thin ink strokes are narrower than the window, so they vanish and only the paper is left.
Uint8List _maxWindow(Uint8List src, int w, int h, int r) {
  final tmp = Uint8List(src.length), out = Uint8List(src.length);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final x0 = math.max(0, x - r), x1 = math.min(w - 1, x + r);
      for (var c = 0; c < 3; c++) {
        var m = 0;
        for (var i = x0; i <= x1; i++) {
          final v = src[(y * w + i) * 3 + c];
          if (v > m) m = v;
        }
        tmp[(y * w + x) * 3 + c] = m;
      }
    }
  }
  for (var y = 0; y < h; y++) {
    final y0 = math.max(0, y - r), y1 = math.min(h - 1, y + r);
    for (var x = 0; x < w; x++) {
      for (var c = 0; c < 3; c++) {
        var m = 0;
        for (var j = y0; j <= y1; j++) {
          final v = tmp[(j * w + x) * 3 + c];
          if (v > m) m = v;
        }
        out[(y * w + x) * 3 + c] = m;
      }
    }
  }
  return out;
}

/// Brightness curve. [r] is how bright a pixel is compared with the paper beside it (0..1).
/// Above 0.92 the pixel becomes paper white, which wipes out creases and soft shadows. Below 0.62
/// it is kept, so ink stays dark. In between it fades smoothly. Returns the new brightness.
double _paperCurve(double r) {
  if (r >= 0.92) return 1;
  if (r <= 0.62) return r;
  final t = (r - 0.62) / 0.30;
  return r + (1 - r) * (t * t * (3 - 2 * t));
}

/// Gain to multiply a pixel by, indexed by its brightness ratio times 255.
final Float32List _gainLut = () {
  final lut = Float32List(256);
  for (var i = 0; i < 256; i++) {
    final r = i / 255;
    lut[i] = r < 0.01 ? 1 : _paperCurve(r) / r;
  }
  return lut;
}();

/// Removes shadows, creases and wrinkles from a photographed page. The paper colour under each
/// pixel is found on a small copy (brightest value nearby, so ink does not count). Every pixel is
/// divided by it and the paper is pushed to white while ink and colour are kept.
img.Image flattenShading(img.Image im) {
  final w = im.width, h = im.height;
  final k = math.max(w, h) / 420.0;
  final sw = math.max(8, (w / k).round()), sh = math.max(8, (h / k).round());
  final rgb = im.numChannels == 3 ? im : im.convert(numChannels: 3);
  final small = img.copyResize(
    rgb,
    width: sw,
    height: sh,
    interpolation: img.Interpolation.average,
  );
  final paper = _maxWindow(small.getBytes(order: img.ChannelOrder.rgb), sw, sh, 6);
  // Paper brightness of the whole page, per channel. A big block of colour (a logo) is never
  // treated as paper: the paper colour beside a pixel may not be darker than 60 percent of this.
  final floor = List<int>.filled(3, 40);
  for (var c = 0; c < 3; c++) {
    final v = <int>[for (var i = c; i < paper.length; i += 3) paper[i]]..sort();
    floor[c] = math.max(40, (v[(v.length * 0.92).floor()] * 0.6).round());
  }
  final bg = img.gaussianBlur(
    img.Image.fromBytes(width: sw, height: sh, bytes: paper.buffer, numChannels: 3),
    radius: 4,
  );
  final big = img.copyResize(
    bg,
    width: w,
    height: h,
    interpolation: img.Interpolation.linear,
  );
  final a = rgb.getBytes(order: img.ChannelOrder.rgb);
  final b = big.numChannels == 3
      ? big.getBytes(order: img.ChannelOrder.rgb)
      : big.convert(numChannels: 3).getBytes(order: img.ChannelOrder.rgb);
  for (var i = 0; i + 2 < a.length; i += 3) {
    var rr = a[i] / math.max(b[i], floor[0]);
    var rg = a[i + 1] / math.max(b[i + 1], floor[1]);
    var rb = a[i + 2] / math.max(b[i + 2], floor[2]);
    final l = (0.299 * rr + 0.587 * rg + 0.114 * rb).clamp(0.0, 1.0);
    // Creases only make paper darker, they do not change its colour. A pixel whose colour
    // differs from grey is ink (pale blue text, a stamp), so it is protected from the whitening.
    final chroma = math.max((rr - l).abs(), math.max((rg - l).abs(), (rb - l).abs()));
    final keep = ((chroma - 0.025) / 0.05).clamp(0.0, 1.0);
    // Light pixels lose their colour cast, so paper comes out white and not tinted.
    final grey = ((l - 0.75) / 0.2).clamp(0.0, 1.0) * (1 - keep);
    rr += (l - rr) * grey;
    rg += (l - rg) * grey;
    rb += (l - rb) * grey;
    final gain = 1 + (_gainLut[(l * 255).round()] - 1) * (1 - keep);
    a[i] = (rr * gain * 255).round().clamp(0, 255);
    a[i + 1] = (rg * gain * 255).round().clamp(0, 255);
    a[i + 2] = (rb * gain * 255).round().clamp(0, 255);
  }
  return img.Image.fromBytes(
    width: w,
    height: h,
    bytes: a.buffer,
    numChannels: 3,
  );
}

/// Stretches brightness and contrast to the real ink and paper range, then sharpens a little.
img.Image autoEnhance(img.Image src) {
  final im = flattenShading(
    src.numChannels == 3 ? src.clone() : src.convert(numChannels: 3),
  );
  final px = im.getBytes(order: img.ChannelOrder.rgb);
  final hist = List<int>.filled(256, 0);
  for (var k = 0; k < px.length; k += 3) {
    hist[(0.299 * px[k] + 0.587 * px[k + 1] + 0.114 * px[k + 2]).round().clamp(
      0,
      255,
    )]++;
  }
  final total = px.length ~/ 3;
  int pct(double p) {
    var acc = 0;
    final goal = total * p;
    for (var v = 0; v < 256; v++) {
      acc += hist[v];
      if (acc >= goal) return v;
    }
    return 255;
  }

  final lo = pct(0.01), hi = math.max(pct(0.97), lo + 40);
  final lut = Uint8List(256);
  for (var v = 0; v < 256; v++) {
    final n = ((v - lo) / (hi - lo)).clamp(0.0, 1.0);
    lut[v] = (255 * math.pow(n, 0.92)).round().clamp(0, 255);
  }
  for (var k = 0; k < px.length; k++) {
    px[k] = lut[px[k]];
  }
  final out = img.Image.fromBytes(
    width: im.width,
    height: im.height,
    bytes: px.buffer,
    numChannels: 3,
  );
  return img.convolution(
    out,
    filter: [0, -0.4, 0, -0.4, 2.6, -0.4, 0, -0.4, 0],
    div: 1,
  );
}

/// Cuts off a dark or uneven strip left along the page edge after straightening (desk, a corner
/// of the table, the empty corners left by a turn). Looks at the brightness of each outer row and
/// column against the page as a whole, and never takes more than 5 percent from a side.
img.Image trimBorder(img.Image im) {
  final k = 500 / math.max(im.width, im.height);
  if (k >= 1) return _trimSmall(im, im);
  final small = img.copyResize(
    im,
    width: math.max(16, (im.width * k).round()),
    height: math.max(16, (im.height * k).round()),
    interpolation: img.Interpolation.average,
  );
  return _trimSmall(im, small);
}

img.Image _trimSmall(img.Image full, img.Image small) {
  final w = small.width, h = small.height;
  final g = Float64List(w * h);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final p = small.getPixel(x, y);
      g[y * w + x] = 0.299 * p.r + 0.587 * p.g + 0.114 * p.b;
    }
  }
  final rows = List<double>.filled(h, 0), cols = List<double>.filled(w, 0);
  final x0 = (w * 0.1).floor(), x1 = (w * 0.9).ceil(), y0 = (h * 0.1).floor(), y1 = (h * 0.9).ceil();
  for (var y = 0; y < h; y++) {
    var s = 0.0;
    for (var x = x0; x < x1; x++) {
      s += g[y * w + x];
    }
    rows[y] = s / (x1 - x0);
  }
  for (var x = 0; x < w; x++) {
    var s = 0.0;
    for (var y = y0; y < y1; y++) {
      s += g[y * w + x];
    }
    cols[x] = s / (y1 - y0);
  }
  double median(List<double> v) {
    final c = [...v]..sort();
    return c[c.length ~/ 2];
  }

  final mr = median(rows), mc = median(cols);
  int fromStart(List<double> v, double m) {
    final limit = (v.length * 0.05).floor();
    var i = 0;
    while (i < limit && v[i] < m * 0.7) {
      i++;
    }
    return i;
  }

  int fromEnd(List<double> v, double m) {
    final limit = (v.length * 0.05).floor();
    var i = 0;
    while (i < limit && v[v.length - 1 - i] < m * 0.7) {
      i++;
    }
    return i;
  }

  final t = fromStart(rows, mr), b = fromEnd(rows, mr), l = fromStart(cols, mc), r = fromEnd(cols, mc);
  if (t + b + l + r == 0) return full;
  final sx = full.width / w, sy = full.height / h;
  // One extra pixel row and column on each cut side hides the soft edge.
  final cl = l == 0 ? 0 : ((l + 1) * sx).round(), ct = t == 0 ? 0 : ((t + 1) * sy).round();
  final cr = r == 0 ? 0 : ((r + 1) * sx).round(), cb = b == 0 ? 0 : ((b + 1) * sy).round();
  return img.copyCrop(
    full,
    x: cl,
    y: ct,
    width: full.width - cl - cr,
    height: full.height - ct - cb,
  );
}

/// 64 bit fingerprint of how the page looks. Two scans of the same page differ in few bits.
BigInt pageHash(img.Image im) {
  final g = img.grayscale(
    img.copyResize(
      im,
      width: 9,
      height: 8,
      interpolation: img.Interpolation.average,
    ),
  );
  var bits = BigInt.zero;
  for (var y = 0; y < 8; y++) {
    for (var x = 0; x < 8; x++) {
      bits =
          (bits << 1) |
          (g.getPixel(x, y).r > g.getPixel(x + 1, y).r
              ? BigInt.one
              : BigInt.zero);
    }
  }
  return bits;
}

int hashDistance(BigInt a, BigInt b) {
  var x = a ^ b, n = 0;
  while (x > BigInt.zero) {
    if ((x & BigInt.one) == BigInt.one) n++;
    x >>= 1;
  }
  return n;
}

/// Rough guess of what the page is, from its shape and colour. Used to name and filter it.
DocKind classify(img.Image im) {
  final long = math.max(im.width, im.height).toDouble();
  final short = math.min(im.width, im.height).toDouble();
  final aspect = long / short;
  final g = _smallGray(im, 160);
  final c = img.copyResize(im, width: g.width, height: g.height);
  double sat = 0, bright = 0, ink = 0;
  final n = g.width * g.height;
  for (var y = 0; y < g.height; y++) {
    for (var x = 0; x < g.width; x++) {
      final p = c.getPixel(x, y);
      final mx = math.max(p.r, math.max(p.g, p.b)).toDouble();
      final mn = math.min(p.r, math.min(p.g, p.b)).toDouble();
      sat += mx == 0 ? 0 : (mx - mn) / mx;
      final l = g.getPixel(x, y).r;
      if (l > 190) bright++;
      if (l < 110) ink++;
    }
  }
  sat /= n;
  bright /= n;
  ink /= n;
  if (aspect >= 2.0) return DocKind.receipt;
  if (aspect >= 1.4 && aspect <= 1.75) {
    if (sat > 0.22) return DocKind.idCard;
    if (bright > 0.6 && ink < 0.05) return DocKind.whiteboard;
  }
  return DocKind.page;
}

/// Removes fingers that hold the page: skin coloured areas that touch the edge are painted
/// with the paper colour. Does nothing for ID cards, where skin colour can be real content.
img.Image removeFingers(img.Image im) {
  final g = _smallGray(im, 240);
  final sw = g.width, sh = g.height;
  final small = img.copyResize(im, width: sw, height: sh);
  final skin = Uint8List(sw * sh);
  // A page is mostly pale paper. A street, a room or a face photo is not, and skin coloured walls or wood
  // there must never be painted over. So fingers are only removed from pictures that are mostly paper.
  var paperLike = 0;
  for (var y = 0; y < sh; y++) {
    for (var x = 0; x < sw; x++) {
      final p = small.getPixel(x, y);
      final hi = math.max(p.r, math.max(p.g, p.b)).toDouble(), lo = math.min(p.r, math.min(p.g, p.b)).toDouble();
      if (hi > 150 && (hi - lo) / hi < 0.2) paperLike++;
    }
  }
  if (paperLike < sw * sh * 0.4) return im;
  for (var y = 0; y < sh; y++) {
    for (var x = 0; x < sw; x++) {
      final p = small.getPixel(x, y);
      final r = p.r.toDouble(), gr = p.g.toDouble(), b = p.b.toDouble();
      final cb = 128 - 0.168736 * r - 0.331264 * gr + 0.5 * b;
      final cr = 128 + 0.5 * r - 0.418688 * gr - 0.081312 * b;
      final lum = 0.299 * r + 0.587 * gr + 0.114 * b;
      if (cb > 77 &&
          cb < 127 &&
          cr > 140 &&
          cr < 173 &&
          lum > 60 &&
          lum < 235) {
        skin[y * sw + x] = 1;
      }
    }
  }
  final seen = Uint8List(sw * sh);
  final mask = Uint8List(sw * sh);
  var found = false;
  for (var s = 0; s < skin.length; s++) {
    if (skin[s] == 0 || seen[s] == 1) continue;
    final stack = <int>[s];
    final comp = <int>[];
    seen[s] = 1;
    var touches = false;
    while (stack.isNotEmpty) {
      final i = stack.removeLast();
      comp.add(i);
      final x = i % sw, y = i ~/ sw;
      if (x == 0 || y == 0 || x == sw - 1 || y == sh - 1) touches = true;
      for (final j in [
        if (x > 0) i - 1,
        if (x < sw - 1) i + 1,
        if (y > 0) i - sw,
        if (y < sh - 1) i + sw,
      ]) {
        if (skin[j] == 1 && seen[j] == 0) {
          seen[j] = 1;
          stack.add(j);
        }
      }
    }
    final share = comp.length / (sw * sh);
    if (touches && share >= 0.004 && share <= 0.15) {
      for (final i in comp) {
        mask[i] = 1;
      }
      found = true;
    }
  }
  if (!found) return im;
  final paper = _paperColour(im);
  final out = im.clone();
  final fx = sw / im.width, fy = sh / im.height;
  final grow = 3; // small pixels, so the soft edge of the finger goes too
  for (var y = 0; y < im.height; y++) {
    final sy = (y * fy).floor().clamp(0, sh - 1);
    for (var x = 0; x < im.width; x++) {
      final sx = (x * fx).floor().clamp(0, sw - 1);
      var hit = false;
      for (var dy = -grow; dy <= grow && !hit; dy += grow) {
        for (var dx = -grow; dx <= grow; dx += grow) {
          final nx = sx + dx, ny = sy + dy;
          if (nx >= 0 &&
              ny >= 0 &&
              nx < sw &&
              ny < sh &&
              mask[ny * sw + nx] == 1) {
            hit = true;
            break;
          }
        }
      }
      if (hit) out.setPixelRgb(x, y, paper.$1, paper.$2, paper.$3);
    }
  }
  return out;
}
