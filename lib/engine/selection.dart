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
      final x0 = xs[k].ceil().clamp(0, w - 1);
      final x1 = xs[k + 1].floor().clamp(0, w - 1);
      for (var x = x0; x <= x1; x++) {
        m.bytes[m.idx(x, y) + 3] = 255;
      }
    }
  }
  return m;
}

Raster wandMask(Raster composite, int x, int y, int tolerance) {
  final w = composite.width, h = composite.height;
  final px = composite.bytes;
  final i0 = (y * w + x) * 4;
  final tr = px[i0], tg = px[i0 + 1], tb = px[i0 + 2], ta = px[i0 + 3];
  final m = Raster(w, h);
  final visited = Uint8List(w * h);
  final stack = <int>[x, y];
  bool matches(int i) =>
      (px[i] - tr).abs() <= tolerance &&
      (px[i + 1] - tg).abs() <= tolerance &&
      (px[i + 2] - tb).abs() <= tolerance &&
      (px[i + 3] - ta).abs() <= tolerance;
  while (stack.isNotEmpty) {
    final yy = stack.removeLast();
    final xx = stack.removeLast();
    if (xx < 0 || yy < 0 || xx >= w || yy >= h) continue;
    final p = yy * w + xx;
    if (visited[p] == 1) continue;
    visited[p] = 1;
    if (!matches(p * 4)) continue;
    m.bytes[p * 4 + 3] = 255;
    stack.add(xx + 1); stack.add(yy);
    stack.add(xx - 1); stack.add(yy);
    stack.add(xx); stack.add(yy + 1);
    stack.add(xx); stack.add(yy - 1);
  }
  return m;
}

void invertMask(Raster m) {
  for (var i = 3; i < m.bytes.length; i += 4) {
    m.bytes[i] = 255 - m.bytes[i];
  }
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