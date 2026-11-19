import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

class FillJob {
  FillJob(this.bytes, this.width, this.height, this.x, this.y, this.color,
      this.tolerance, this.contiguous,
      {this.reference,
      this.gapClose = 0,
      this.antialias = false,
      this.expansion = 0,
      this.outside = false});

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

  /// Expand (> 0) or contract (< 0) the fill region in pixels, clamped to
  /// `-10..10`. Positive values eliminate white halos against anti-aliased
  /// lineart when combined with [antialias].
  final int expansion;

  /// ibis-style "surrounding fill": fill every seed-colored area *except*
  /// the connected region around the tap (the enclosed inside).
  final bool outside;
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
  final empty = FillMask(Uint8List(n > 0 ? n : 0), Rect.zero);
  if (w <= 0 || h <= 0 || job.x < 0 || job.y < 0 || job.x >= w || job.y >= h) {
    return empty;
  }
  final px = job.reference ?? job.bytes;
  final seed = job.y * w + job.x;

  final si = seed * 4;
  final tr = px[si], tg = px[si + 1], tb = px[si + 2], ta = px[si + 3];
  final tol = job.tolerance;
  final match = Uint8List(n);
  for (var p = 0; p < n; p++) {
    final i = p * 4;
    final a = px[i + 3];
    if ((a == 0 && ta == 0) ||
        ((px[i] - tr).abs() <= tol &&
         (px[i + 1] - tg).abs() <= tol &&
         (px[i + 2] - tb).abs() <= tol &&
         (a - ta).abs() <= tol)) {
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

  final exp = job.expansion.clamp(-10, 10);
  if (exp > 0) {
    region = _dilate(region, w, h, exp);
  } else if (exp < 0) {
    region = _erode(region, w, h, -exp);
  }

  if (job.outside) {
    final flipped = Uint8List(n);
    for (var p = 0; p < n; p++) {
      flipped[p] = match[p] & (1 - region[p]);
    }
    region = flipped;
  }

  final cov = Uint8List(n);
  if (!job.antialias) {
    for (var p = 0; p < n; p++) {
      if (region[p] == 1) cov[p] = 255;
    }
  } else {
    // When expansion == 0, ramp only on matching pixels so barrier line art
    // stays crisp. When expanded/eroded, ramp on the modified region boundary
    // so there are no white halos against anti-aliased lineart.
    final active = (exp == 0 && !job.outside) ? match : region;
    for (var y = 0; y < h; y++) {
      final interiorY = y > 0 && y < h - 1;
      final row = y * w;
      for (var x = 0; x < w; x++) {
        final p = row + x;
        if (active[p] == 0) continue;
        if (interiorY && x > 0 && x < w - 1) {
          final sum = region[p - w - 1] +
              region[p - w] +
              region[p - w + 1] +
              region[p - 1] +
              region[p] +
              region[p + 1] +
              region[p + w - 1] +
              region[p + w] +
              region[p + w + 1];
          cov[p] = (sum * 255 + 4) ~/ 9;
        } else {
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
  }

  var minX = w, minY = h, maxX = -1, maxY = -1;
  for (var y = 0; y < h; y++) {
    final row = y * w;
    for (var x = 0; x < w; x++) {
      if (cov[row + x] == 0) continue;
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

/// Scanline 4-connected flood over a 0/1 mask using a typed Int32List ring
/// queue and span-start tracking to avoid boxed allocations on large canvases.
Uint8List _floodFill(Uint8List m, int w, int h, int seed) {
  final out = Uint8List(w * h);
  if (m[seed] == 0) return out;

  var cap = 4096;
  var mask = cap - 1;
  var queue = Int32List(cap);
  var head = 0, tail = 1, count = 1;
  queue[0] = seed;
  out[seed] = 2; // 2 = queued, 1 = filled

  void enqueue(int idx) {
    out[idx] = 2;
    if (count == cap) {
      final nextCap = cap * 2;
      final next = Int32List(nextCap);
      for (var i = 0; i < count; i++) {
        next[i] = queue[(head + i) & mask];
      }
      queue = next;
      cap = nextCap;
      mask = cap - 1;
      head = 0;
      tail = count;
    }
    queue[tail] = idx;
    tail = (tail + 1) & mask;
    count++;
  }

  while (count > 0) {
    final p = queue[head];
    head = (head + 1) & mask;
    count--;
    if (out[p] == 1 || m[p] == 0) continue;

    final y = p ~/ w;
    final row = y * w;
    final x = p - row;
    var xl = x;
    while (xl > 0 && m[row + xl - 1] == 1 && out[row + xl - 1] != 1) {
      xl--;
    }
    var xr = x;
    while (xr < w - 1 && m[row + xr + 1] == 1 && out[row + xr + 1] != 1) {
      xr++;
    }

    var above = false;
    var below = false;
    final hasUp = y > 0;
    final hasDn = y < h - 1;
    for (var xx = xl; xx <= xr; xx++) {
      final q = row + xx;
      out[q] = 1;
      if (hasUp) {
        final up = q - w;
        final canUp = m[up] == 1 && out[up] == 0;
        if (canUp && !above) {
          enqueue(up);
          above = true;
        } else if (!canUp) {
          above = false;
        }
      }
      if (hasDn) {
        final dn = q + w;
        final canDn = m[dn] == 1 && out[dn] == 0;
        if (canDn && !below) {
          enqueue(dn);
          below = true;
        } else if (!canDn) {
          below = false;
        }
      }
    }
  }
  return out;
}

/// Binary dilation with a (2r+1)^2 square in O(W*H).
Uint8List _dilate(Uint8List src, int w, int h, int r) =>
    _morphBox(src, w, h, r, dilate: true);

/// Binary erosion with a (2r+1)^2 square in O(W*H).
Uint8List _erode(Uint8List src, int w, int h, int r) =>
    _morphBox(src, w, h, r, dilate: false);

/// Separable O(W*H) binary box dilation/erosion using row prefix sums and a
/// row-major column sliding sum for cache-friendly large-canvas performance.
Uint8List _morphBox(Uint8List src, int w, int h, int r, {required bool dilate}) {
  if (r <= 0) return Uint8List.fromList(src);
  final tmp = Uint8List(w * h);
  final pre = Int32List(w + 1);
  for (var y = 0; y < h; y++) {
    final row = y * w;
    pre[0] = 0;
    for (var x = 0; x < w; x++) {
      pre[x + 1] = pre[x] + src[row + x];
    }
    for (var x = 0; x < w; x++) {
      final lo = x - r < 0 ? 0 : x - r;
      final hi = x + r + 1 > w ? w : x + r + 1;
      final sum = pre[hi] - pre[lo];
      tmp[row + x] = (dilate ? sum > 0 : sum == hi - lo) ? 1 : 0;
    }
  }

  final colSum = Int32List(w);
  var winH = math.min(h, r + 1);
  for (var y = 0; y < winH; y++) {
    final row = y * w;
    for (var x = 0; x < w; x++) {
      colSum[x] += tmp[row + x];
    }
  }

  final out = Uint8List(w * h);
  for (var y = 0; y < h; y++) {
    final row = y * w;
    if (dilate) {
      for (var x = 0; x < w; x++) {
        out[row + x] = colSum[x] > 0 ? 1 : 0;
      }
    } else {
      for (var x = 0; x < w; x++) {
        out[row + x] = colSum[x] == winH ? 1 : 0;
      }
    }
    final remY = y - r;
    if (remY >= 0) {
      final remRow = remY * w;
      for (var x = 0; x < w; x++) {
        colSum[x] -= tmp[remRow + x];
      }
      winH--;
    }
    final addY = y + r + 1;
    if (addY < h) {
      final addRow = addY * w;
      for (var x = 0; x < w; x++) {
        colSum[x] += tmp[addRow + x];
      }
      winH++;
    }
  }
  return out;
}
