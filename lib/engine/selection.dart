import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import '../core/raster.dart';

Raster rectMask(int w, int h, Rect r) {
  final m = Raster(w, h);
  final x0 = r.left.floor().clamp(0, w), x1 = r.right.ceil().clamp(0, w);
  final y0 = r.top.floor().clamp(0, h), y1 = r.bottom.ceil().clamp(0, h);
  for (var y = y0; y < y1; y++) {
    for (var x = x0; x < x1; x++) {
      m.bytes[m.idx(x, y) + 3] = 255;
    }
  }
  return m;
}

Raster ellipseMask(int w, int h, Rect r) {
  final m = Raster(w, h);
  final cx = r.center.dx, cy = r.center.dy;
  final rx = r.width / 2, ry = r.height / 2;
  if (rx <= 0 || ry <= 0) return m;
  final x0 = r.left.floor().clamp(0, w), x1 = r.right.ceil().clamp(0, w);
  final y0 = r.top.floor().clamp(0, h), y1 = r.bottom.ceil().clamp(0, h);
  for (var y = y0; y < y1; y++) {
    for (var x = x0; x < x1; x++) {
      final u = (x + 0.5 - cx) / rx, v = (y + 0.5 - cy) / ry;
      final d = u * u + v * v;
      if (d <= 1) {
        m.bytes[m.idx(x, y) + 3] = d > 0.92 ? ((1 - d) / 0.08 * 255).round().clamp(0, 255) : 255;
      }
    }
  }
  return m;
}

Raster polygonMask(int w, int h, List<Offset> pts) {
  final m = Raster(w, h);
  if (pts.length < 3) return m;
  var minY = double.infinity, maxY = double.negativeInfinity;
  for (final p in pts) {
    minY = math.min(minY, p.dy);
    maxY = math.max(maxY, p.dy);
  }
  final y0 = minY.floor().clamp(0, h - 1), y1 = maxY.ceil().clamp(0, h - 1);
  for (var y = y0; y <= y1; y++) {
    final yc = y + 0.5;
    final xs = <double>[];
    for (var i = 0; i < pts.length; i++) {
      final a = pts[i], b = pts[(i + 1) % pts.length];
      if ((a.dy <= yc && b.dy > yc) || (b.dy <= yc && a.dy > yc)) {
        xs.add(a.dx + (yc - a.dy) / (b.dy - a.dy) * (b.dx - a.dx));
      }
    }
    xs.sort();
    for (var k = 0; k + 1 < xs.length; k += 2) {
      if (xs[k + 1] < 0 || xs[k] > w - 1) continue;
      final x0 = xs[k].ceil().clamp(0, w - 1);
      final x1 = xs[k + 1].floor().clamp(0, w - 1);
      for (var x = x0; x <= x1; x++) {
        m.bytes[m.idx(x, y) + 3] = 255;
      }
    }
  }
  return m;
}

/// Magic-wand contiguous selection starting at ([x], [y]) within [tolerance].
/// Uses a scanline flood with a typed `Int32List` ring queue for 2048x2048+ speed.
Raster wandMask(Raster composite, int x, int y, int tolerance) {  final w = composite.width, h = composite.height;
  final m = Raster(w, h);
  if (w <= 0 || h <= 0 || x < 0 || y < 0 || x >= w || y >= h) return m;

  final px = composite.bytes;
  final out = m.bytes;
  final seed = y * w + x;
  final i0 = seed * 4;
  final tr = px[i0], tg = px[i0 + 1], tb = px[i0 + 2], ta = px[i0 + 3];

  bool matches(int p) {
    final i = p * 4;
    final a = px[i + 3];
    if (a == 0 && ta == 0) return true;
    return (px[i] - tr).abs() <= tolerance &&
        (px[i + 1] - tg).abs() <= tolerance &&
        (px[i + 2] - tb).abs() <= tolerance &&
        (a - ta).abs() <= tolerance;
  }

  final state = Uint8List(w * h); // 0 = unvisited, 1 = filled, 2 = queued
  var cap = 4096;
  var ringMask = cap - 1;
  var queue = Int32List(cap);
  var head = 0, tail = 1, count = 1;
  queue[0] = seed;
  state[seed] = 2;

  void enqueue(int p) {
    state[p] = 2;
    if (count == cap) {
      final nextCap = cap * 2;
      final next = Int32List(nextCap);
      for (var i = 0; i < count; i++) {
        next[i] = queue[(head + i) & ringMask];
      }
      queue = next;
      cap = nextCap;
      ringMask = cap - 1;
      head = 0;
      tail = count;
    }
    queue[tail] = p;
    tail = (tail + 1) & ringMask;
    count++;
  }

  while (count > 0) {
    final p = queue[head];
    head = (head + 1) & ringMask;
    count--;
    if (state[p] == 1 || !matches(p)) continue;

    final yy = p ~/ w;
    final row = yy * w;
    final xx = p - row;
    var xl = xx;
    while (xl > 0 && state[row + xl - 1] != 1 && matches(row + xl - 1)) {
      xl--;
    }
    var xr = xx;
    while (xr < w - 1 && state[row + xr + 1] != 1 && matches(row + xr + 1)) {
      xr++;
    }

    var above = false;
    var below = false;
    final hasUp = yy > 0;
    final hasDn = yy < h - 1;
    for (var col = xl; col <= xr; col++) {
      final q = row + col;
      state[q] = 1;
      out[q * 4 + 3] = 255;
      if (hasUp) {
        final up = q - w;
        final canUp = state[up] == 0 && matches(up);
        if (canUp && !above) {
          enqueue(up);
          above = true;
        } else if (!canUp) {
          above = false;
        }
      }
      if (hasDn) {
        final dn = q + w;
        final canDn = state[dn] == 0 && matches(dn);
        if (canDn && !below) {
          enqueue(dn);
          below = true;
        } else if (!canDn) {
          below = false;
        }
      }
    }
  }
  return m;
}

void invertMask(Raster m) {
  for (var i = 3; i < m.bytes.length; i += 4) {
    m.bytes[i] = 255 - m.bytes[i];
  }
}

/// Global ("color range") wand: selects every pixel within [tolerance] of the
/// seed colour, connected or not.
Raster wandMaskGlobal(Raster composite, int x, int y, int tolerance) {
  final w = composite.width, h = composite.height;
  final m = Raster(w, h);
  if (w <= 0 || h <= 0 || x < 0 || y < 0 || x >= w || y >= h) return m;
  final px = composite.bytes;
  final out = m.bytes;
  final i0 = (y * w + x) * 4;
  final tr = px[i0], tg = px[i0 + 1], tb = px[i0 + 2], ta = px[i0 + 3];
  for (var p = 0; p < w * h; p++) {
    final i = p * 4;
    final a = px[i + 3];
    if ((a == 0 && ta == 0) ||
        ((px[i] - tr).abs() <= tolerance &&
            (px[i + 1] - tg).abs() <= tolerance &&
            (px[i + 2] - tb).abs() <= tolerance &&
            (a - ta).abs() <= tolerance)) {
      out[i + 3] = 255;
    }
  }
  return m;
}

/// Grows ([radius] > 0) or shrinks ([radius] < 0) the selection edge by that
/// many pixels, ibis-style expand/contract on a hard alpha threshold.
void expandMask(Raster m, int radius) {
  if (radius == 0) return;
  final w = m.width, h = m.height;
  final n = w * h;
  final src = Uint8List(n);
  for (var p = 0; p < n; p++) {
    src[p] = m.bytes[p * 4 + 3] >= 128 ? 1 : 0;
  }
  final grow = radius > 0;
  final r = radius.abs();
  if (!grow) {
    for (var p = 0; p < n; p++) {
      src[p] = 1 - src[p];
    }
  }
  final out = _boxMax(src, w, h, r);
  for (var p = 0; p < n; p++) {
    final v = grow ? out[p] : 1 - out[p];
    m.bytes[p * 4 + 3] = v == 1 ? 255 : 0;
  }
}

/// Separable box maximum with a monotonic deque, O(w*h) regardless of radius.
Uint8List _boxMax(Uint8List src, int w, int h, int r) {
  final tmp = Uint8List(src.length);
  final out = Uint8List(src.length);
  final rows = Int32List(w + r + 1);
  for (var y = 0; y < h; y++) {
    final row = y * w;
    var head = 0, tail = 0;
    for (var x = 0; x < w + r; x++) {
      if (x < w) {
        final v = src[row + x];
        while (tail > head && src[row + rows[tail - 1]] <= v) {
          tail--;
        }
        rows[tail++] = x;
      }
      final cx = x - r;
      if (cx >= 0) {
        while (rows[head] < cx - r) {
          head++;
        }
        tmp[row + cx] = src[row + rows[head]];
      }
    }
  }
  final cols = Int32List(h + r + 1);
  for (var x = 0; x < w; x++) {
    var head = 0, tail = 0;
    for (var y = 0; y < h + r; y++) {
      if (y < h) {
        final v = tmp[y * w + x];
        while (tail > head && tmp[cols[tail - 1] * w + x] <= v) {
          tail--;
        }
        cols[tail++] = y;
      }
      final cy = y - r;
      if (cy >= 0) {
        while (cols[head] < cy - r) {
          head++;
        }
        out[cy * w + x] = tmp[cols[head] * w + x];
      }
    }
  }
  return out;
}

void featherMask(Raster m, int radius) {
  if (radius <= 0) return;
  final w = m.width, h = m.height;
  final src = Uint8List.fromList(m.bytes);
  final tmp = Uint8List(m.bytes.length);
  for (var pass = 0; pass < 2; pass++) {
    for (var y = 0; y < h; y++) {
      var s = 0;
      int at(int x) => (y * w + x.clamp(0, w - 1)) * 4 + 3;
      for (var t = -radius; t <= radius; t++) {
        s += src[at(t)];
      }
      final div = 2 * radius + 1;
      for (var x = 0; x < w; x++) {
        tmp[(y * w + x) * 4 + 3] = s ~/ div;
        s += src[at(x + radius + 1)] - src[at(x - radius)];
      }
    }
    for (var x = 0; x < w; x++) {
      var s = 0;
      int at(int y) => (y.clamp(0, h - 1) * w + x) * 4 + 3;
      for (var t = -radius; t <= radius; t++) {
        s += tmp[at(t)];
      }
      final div = 2 * radius + 1;
      for (var y = 0; y < h; y++) {
        src[(y * w + x) * 4 + 3] = s ~/ div;
        s += tmp[at(y + radius + 1)] - tmp[at(y - radius)];
      }
    }
  }
  for (var i = 3; i < m.bytes.length; i += 4) {
    m.bytes[i] = src[i];
  }
}

/// Boundary pixels for marching-ants overlay.
List<Offset> maskBoundary(Raster m) {
  final out = <Offset>[];
  final w = m.width, h = m.height;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final a = m.bytes[(y * w + x) * 4 + 3];
      if (a < 128) continue;
      final left = x == 0 ? 0 : m.bytes[(y * w + x - 1) * 4 + 3];
      final right = x == w - 1 ? 0 : m.bytes[(y * w + x + 1) * 4 + 3];
      final up = y == 0 ? 0 : m.bytes[((y - 1) * w + x) * 4 + 3];
      final down = y == h - 1 ? 0 : m.bytes[((y + 1) * w + x) * 4 + 3];
      if (left < 128 || right < 128 || up < 128 || down < 128) {
        out.add(Offset(x.toDouble(), y.toDouble()));
      }
    }
  }
  return out;
}

bool maskIsEmpty(Raster m) {
  for (var i = 3; i < m.bytes.length; i += 4) {
    if (m.bytes[i] > 0) return false;
  }
  return true;
}

Rect maskBounds(Raster m) {
  var minX = m.width, minY = m.height, maxX = -1, maxY = -1;
  for (var y = 0; y < m.height; y++) {
    for (var x = 0; x < m.width; x++) {
      if (m.bytes[(y * m.width + x) * 4 + 3] > 0) {
        if (x < minX) minX = x;
        if (x > maxX) maxX = x;
        if (y < minY) minY = y;
        if (y > maxY) maxY = y;
      }
    }
  }
  if (maxX < 0) return Rect.zero;
  return Rect.fromLTRB(minX.toDouble(), minY.toDouble(), (maxX + 1).toDouble(), (maxY + 1).toDouble());
}

/// Extracts only pixels selected by [mask] inside [bounds] (multiplying source
/// alpha by `maskAlpha / 255`) into a tight `bounds.width x bounds.height` raster.
Raster extractMaskedBounds(Raster src, Raster mask, Rect bounds) {
  final x0 = bounds.left.floor().clamp(0, src.width);
  final y0 = bounds.top.floor().clamp(0, src.height);
  final x1 = bounds.right.ceil().clamp(0, src.width);
  final y1 = bounds.bottom.ceil().clamp(0, src.height);
  final bw = x1 - x0;
  final bh = y1 - y0;
  if (bw <= 0 || bh <= 0) return Raster(0, 0);

  final out = Raster(bw, bh);
  final sb = src.bytes, mb = mask.bytes, ob = out.bytes;
  final mx1 = math.min(x1, mask.width);
  final my1 = math.min(y1, mask.height);
  final sw = src.width, mw = mask.width;
  for (var sy = y0; sy < my1; sy++) {
    final dy = sy - y0;
    final sRow = sy * sw;
    final mRow = sy * mw;
    final dRow = dy * bw;
    for (var sx = x0; sx < mx1; sx++) {
      final mi = (mRow + sx) * 4;
      final ma = mb[mi + 3];
      if (ma == 0) continue;
      final si = (sRow + sx) * 4;
      final sa = sb[si + 3];
      if (sa == 0) continue;
      final di = (dRow + sx - x0) * 4;
      ob[di] = sb[si];
      ob[di + 1] = sb[si + 1];
      ob[di + 2] = sb[si + 2];
      ob[di + 3] = ma == 255 ? sa : (sa * ma + 127) ~/ 255;
    }
  }
  return out;
}

/// Erases pixels in [target] proportionally to [mask] alpha (`1 - m / 255`).
void clearMasked(Raster target, Raster mask) {
  final tb = target.bytes, mb = mask.bytes;
  if (target.width == mask.width && target.height == mask.height) {
    for (var i = 0; i < tb.length; i += 4) {
      final ma = mb[i + 3];
      if (ma == 0) continue;
      if (ma == 255) {
        tb[i] = 0;
        tb[i + 1] = 0;
        tb[i + 2] = 0;
        tb[i + 3] = 0;
      } else {
        final ta = tb[i + 3];
        if (ta > 0) {
          tb[i + 3] = (ta * (255 - ma) + 127) ~/ 255;
        }
      }
    }
    return;
  }

  final w = math.min(target.width, mask.width);
  final h = math.min(target.height, mask.height);
  final tw = target.width, mw = mask.width;
  for (var y = 0; y < h; y++) {
    final tRow = y * tw, mRow = y * mw;
    for (var x = 0; x < w; x++) {
      final ma = mb[(mRow + x) * 4 + 3];
      if (ma == 0) continue;
      final ti = (tRow + x) * 4;
      if (ma == 255) {
        tb[ti] = 0;
        tb[ti + 1] = 0;
        tb[ti + 2] = 0;
        tb[ti + 3] = 0;
      } else {
        final ta = tb[ti + 3];
        if (ta > 0) {
          tb[ti + 3] = (ta * (255 - ma) + 127) ~/ 255;
        }
      }
    }
  }
}