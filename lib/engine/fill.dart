import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

class FillJob {
  FillJob(this.bytes, this.width, this.height, this.x, this.y, this.color,
      this.tolerance, this.contiguous,
      {this.reference, this.gapClose = 0, this.antialias = false});

  /// Layer pixels. Used as the matching reference when [reference] is null.
  final Uint8List bytes;
  final int width, height, x, y, color, tolerance;
  final bool contiguous;

  /// Pixels that decide the fill region ("all layers" uses the composite).
  final Uint8List? reference;

  /// Gap closing radius in pixels. A barrier gap up to about 2 * gapClose
  /// wide is sealed. 0 disables it.
  final int gapClose;

  /// Soften the region edge with a 3x3 coverage ramp.
  final bool antialias;
}

class FillResult {
  FillResult(this.bytes, this.rect);
  final Uint8List bytes;
  final Rect rect;
}

/// Per-pixel coverage (0..255) of a flood fill, one byte per pixel.
class FillMask {
  FillMask(this.coverage, this.rect);
  final Uint8List coverage;
  final Rect rect;
  bool get isEmpty => rect.isEmpty;
}

/// Computes where a fill lands. Pure: does not modify the job's pixels.
FillMask fillMask(FillJob job) {
  final w = job.width, h = job.height, n = w * h;
  final px = job.reference ?? job.bytes;
  final seed = job.y * w + job.x;
  final empty = FillMask(Uint8List(n), Rect.zero);
  if (seed < 0 || seed >= n) return empty;

  final si = seed * 4;
  final tr = px[si], tg = px[si + 1], tb = px[si + 2], ta = px[si + 3];
  final tol = job.tolerance;
  final match = Uint8List(n);
  for (var p = 0; p < n; p++) {
    final i = p * 4;
    if ((px[i] - tr).abs() <= tol &&
        (px[i + 1] - tg).abs() <= tol &&
        (px[i + 2] - tb).abs() <= tol &&
        (px[i + 3] - ta).abs() <= tol) {
      match[p] = 1;
    }
  }
  if (match[seed] == 0) return empty;

  Uint8List region;
  if (!job.contiguous) {
    region = match;
  } else if (job.gapClose > 0) {
    final g = job.gapClose;
    final barrier = Uint8List(n);
    for (var p = 0; p < n; p++) {
      barrier[p] = 1 - match[p];
    }
    final sealed = _dilate(barrier, w, h, g);
    final passable = Uint8List(n);
    for (var p = 0; p < n; p++) {
      passable[p] = 1 - sealed[p];
    }
    if (passable[seed] == 1) {
      final inner = _floodFill(passable, w, h, seed);
      final grown = _dilate(inner, w, h, g);
      region = Uint8List(n);
      for (var p = 0; p < n; p++) {
        region[p] = grown[p] & match[p];
      }
    } else {
      region = _floodFill(match, w, h, seed);
    }
  } else {
    region = _floodFill(match, w, h, seed);
  }

  final cov = Uint8List(n);
  if (!job.antialias) {
    for (var p = 0; p < n; p++) {
      if (region[p] == 1) cov[p] = 255;
    }
  } else {
    // Ramp only on matching pixels so barrier line art stays crisp.
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final p = y * w + x;
        if (match[p] == 0) continue;
        var sum = 0, cells = 0;
        for (var dy = -1; dy <= 1; dy++) {
          final yy = y + dy;
          if (yy < 0 || yy >= h) continue;
          for (var dx = -1; dx <= 1; dx++) {
            final xx = x + dx;
            if (xx < 0 || xx >= w) continue;
            cells++;
            sum += region[yy * w + xx];
          }
        }
        cov[p] = (sum * 255 / cells).round();
      }
    }
  }

  var minX = w, minY = h, maxX = -1, maxY = -1;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      if (cov[y * w + x] == 0) continue;
      if (x < minX) minX = x;
      if (x > maxX) maxX = x;
      if (y < minY) minY = y;
      if (y > maxY) maxY = y;
    }
  }
  if (maxX < 0) return empty;
  return FillMask(
      cov,
      Rect.fromLTRB(minX.toDouble(), minY.toDouble(), (maxX + 1).toDouble(),
          (maxY + 1).toDouble()));
}

/// Compatibility wrapper: paints the fill straight into [FillJob.bytes].
FillResult runFill(FillJob job) {
  final m = fillMask(job);
  final px = job.bytes;
  if (m.isEmpty) return FillResult(px, Rect.zero);
  final fr = (job.color >> 16) & 255;
  final fg = (job.color >> 8) & 255;
  final fb = job.color & 255;
  final fa = (job.color >> 24) & 255;
  for (var p = 0; p < m.coverage.length; p++) {
    if (m.coverage[p] < 128) continue;
    final i = p * 4;
    px[i] = fr;
    px[i + 1] = fg;
    px[i + 2] = fb;
    px[i + 3] = fa;
  }
  return FillResult(px, m.rect);
}

/// Scanline 4-connected flood over a 0/1 mask. Returns a 0/1 mask.
Uint8List _floodFill(Uint8List m, int w, int h, int seed) {
  final out = Uint8List(w * h);
  if (m[seed] == 0) return out;
  final stack = <int>[seed];
  while (stack.isNotEmpty) {
    final p = stack.removeLast();
    if (out[p] == 1 || m[p] == 0) continue;
    final y = p ~/ w;
    final row = y * w;
    final x = p - row;
    var xl = x;
    while (xl > 0 && m[row + xl - 1] == 1) {
      xl--;
    }
    var xr = x;
    while (xr < w - 1 && m[row + xr + 1] == 1) {
      xr++;
    }
    for (var xx = xl; xx <= xr; xx++) {
      final q = row + xx;
      out[q] = 1;
      if (y > 0 && m[q - w] == 1 && out[q - w] == 0) stack.add(q - w);
      if (y < h - 1 && m[q + w] == 1 && out[q + w] == 0) stack.add(q + w);
    }
  }
  return out;
}

/// Binary dilation with a (2r+1)^2 square, using prefix sums per row/column.
Uint8List _dilate(Uint8List src, int w, int h, int r) {
  if (r <= 0) return Uint8List.fromList(src);
  final tmp = Uint8List(w * h);
  final pre = Int32List(math.max(w, h) + 1);
  for (var y = 0; y < h; y++) {
    final row = y * w;
    pre[0] = 0;
    for (var x = 0; x < w; x++) {
      pre[x + 1] = pre[x] + src[row + x];
    }
    for (var x = 0; x < w; x++) {
      final lo = x - r < 0 ? 0 : x - r;
      final hi = x + r + 1 > w ? w : x + r + 1;
      tmp[row + x] = pre[hi] - pre[lo] > 0 ? 1 : 0;
    }
  }
  final out = Uint8List(w * h);
  for (var x = 0; x < w; x++) {
    pre[0] = 0;
    for (var y = 0; y < h; y++) {
      pre[y + 1] = pre[y] + tmp[y * w + x];
    }
    for (var y = 0; y < h; y++) {
      final lo = y - r < 0 ? 0 : y - r;
      final hi = y + r + 1 > h ? h : y + r + 1;
      out[y * w + x] = pre[hi] - pre[lo] > 0 ? 1 : 0;
    }
  }
  return out;
}
