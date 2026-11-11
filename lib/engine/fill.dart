import 'dart:typed_data';
import 'dart:ui';

class FillJob {
  FillJob(this.bytes, this.width, this.height, this.x, this.y, this.color,
      this.tolerance, this.contiguous);
  final Uint8List bytes;
  final int width, height, x, y, color, tolerance;
  final bool contiguous;
}

class FillResult {
  FillResult(this.bytes, this.rect);
  final Uint8List bytes;
  final Rect rect;
}

FillResult runFill(FillJob job) {
  final w = job.width, h = job.height;
  final px = job.bytes;
  final i0 = (job.y * w + job.x) * 4;
  final tr = px[i0], tg = px[i0 + 1], tb = px[i0 + 2], ta = px[i0 + 3];
  final fr = (job.color >> 16) & 255;
  final fg = (job.color >> 8) & 255;
  final fb = job.color & 255;
  final fa = (job.color >> 24) & 255;
  final tol = job.tolerance;

  bool matches(int i) {
    final dr = (px[i] - tr).abs();
    final dg = (px[i + 1] - tg).abs();
    final db = (px[i + 2] - tb).abs();
    final da = (px[i + 3] - ta).abs();
    return dr <= tol && dg <= tol && db <= tol && da <= tol;
  }

  var minX = w, minY = h, maxX = -1, maxY = -1;
  void put(int x, int y) {
    final i = (y * w + x) * 4;
    px[i] = fr; px[i + 1] = fg; px[i + 2] = fb; px[i + 3] = fa;
    if (x < minX) minX = x;
    if (x > maxX) maxX = x;
    if (y < minY) minY = y;
    if (y > maxY) maxY = y;
  }

  if (!job.contiguous) {
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        if (matches((y * w + x) * 4)) put(x, y);
      }
    }
  } else {
    if (!matches(i0)) return FillResult(px, Rect.zero);
    final visited = Uint8List(w * h);
    final stack = <int>[job.x, job.y];
    while (stack.isNotEmpty) {
      final y = stack.removeLast();
      final x = stack.removeLast();
      if (x < 0 || y < 0 || x >= w || y >= h) continue;
      final p = y * w + x;
      if (visited[p] == 1) continue;
      final i = p * 4;
      if (!matches(i)) continue;
      visited[p] = 1;
      // scanline
      var xl = x;
      while (xl > 0 && matches((y * w + xl - 1) * 4)) {
        xl--;
      }
      var xr = x;
      while (xr < w - 1 && matches((y * w + xr + 1) * 4)) {
        xr++;
      }
      for (var xx = xl; xx <= xr; xx++) {
        put(xx, y);
        visited[y * w + xx] = 1;
        if (y > 0 && matches(((y - 1) * w + xx) * 4)) {
          stack.add(xx); stack.add(y - 1);
        }
        if (y < h - 1 && matches(((y + 1) * w + xx) * 4)) {
          stack.add(xx); stack.add(y + 1);
        }
      }
    }
  }
  if (maxX < 0) return FillResult(px, Rect.zero);
  return FillResult(
      px, Rect.fromLTRB(minX.toDouble(), minY.toDouble(), (maxX + 1).toDouble(), (maxY + 1).toDouble()));
}