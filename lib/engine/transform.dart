import 'dart:math' as math;

import '../core/raster.dart';

/// Affine transform: x' = a*x + b*y + tx ; y' = c*x + d*y + ty
class Affine {
  const Affine(this.a, this.b, this.c, this.d, this.tx, this.ty);
  const Affine.identity()
      : a = 1, b = 0, c = 0, d = 1, tx = 0, ty = 0;
  final double a, b, c, d, tx, ty;

  Affine translate(double dx, double dy) =>
      Affine(a, b, c, d, tx + dx, ty + dy);

  Affine scale(double sx, double sy, double cx, double cy) => Affine(
      a * sx, b * sx, c * sy, d * sy,
      cx + (tx - cx) * sx, cy + (ty - cy) * sy);

  Affine rotate(double deg, double cx, double cy) {
    final r = deg * math.pi / 180;
    final cos = math.cos(r), sin = math.sin(r);
    final na = a * cos + b * sin;
    final nb = -a * sin + b * cos;
    final nc = c * cos + d * sin;
    final nd = -c * sin + d * cos;
    final ntx = cx + (tx - cx) * cos - (ty - cy) * sin;
    final nty = cy + (tx - cx) * sin + (ty - cy) * cos;
    return Affine(na, nb, nc, nd, ntx, nty);
  }

  /// Apply to raster with bilinear sampling; output same size.
  Raster apply(Raster src) => applyAt(src, src.width, src.height, 0, 0);

  /// Apply to [src] positioned at ([srcOffsetX], [srcOffsetY]) in output
  /// coordinates, returning a [outW] x [outH] raster.
  Raster applyAt(Raster src, int outW, int outH, double srcOffsetX, double srcOffsetY) {
    final det = a * d - b * c;
    if (det == 0) {
      final out = Raster(outW, outH);
      out.composite(src, dx: srcOffsetX.round(), dy: srcOffsetY.round());
      return out;
    }
    final ia = d / det, ib = -b / det, ic = -c / det, id = a / det;
    final itx = -(ia * tx + ib * ty) - srcOffsetX;
    final ity = -(ic * tx + id * ty) - srcOffsetY;
    final out = Raster(outW, outH);
    for (var y = 0; y < outH; y++) {
      for (var x = 0; x < outW; x++) {
        final fx = ia * x + ib * y + itx;
        final fy = ic * x + id * y + ity;
        final x0 = fx.floor(), y0 = fy.floor();
        if (x0 < -1 || y0 < -1 || x0 >= src.width || y0 >= src.height) continue;
        final tx0 = fx - x0, ty0 = fy - y0;
        final oi = out.idx(x, y);
        for (var ch = 0; ch < 4; ch++) {
          double v = 0;
          for (var dy = 0; dy <= 1; dy++) {
            for (var dx = 0; dx <= 1; dx++) {
              final sx = (x0 + dx).clamp(0, src.width - 1);
              final sy = (y0 + dy).clamp(0, src.height - 1);
              final w = (dx == 1 ? tx0 : 1 - tx0) * (dy == 1 ? ty0 : 1 - ty0);
              v += src.bytes[src.idx(sx, sy) + ch] * w;
            }
          }
          out.bytes[oi + ch] = v.round().clamp(0, 255);
        }
      }
    }
    return out;
  }
}