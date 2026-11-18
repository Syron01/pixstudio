import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Offset, Rect;

import '../core/raster.dart';

/// Returns the tight pixel-space bounding [Rect] of all pixels in [r] whose
/// alpha channel is at least [alphaThreshold], or `null` if none qualify.
Rect? rasterOpaqueBounds(Raster r, {int alphaThreshold = 1}) {
  final w = r.width;
  final h = r.height;
  if (w <= 0 || h <= 0 || alphaThreshold > 255) return null;
  if (alphaThreshold <= 0) {
    return Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble());
  }

  final bytes = r.bytes;
  var minX = w;
  var minY = h;
  var maxX = -1;
  var maxY = -1;

  if (Endian.host == Endian.little && (bytes.offsetInBytes & 3) == 0) {
    final u32 = Uint32List.view(bytes.buffer, bytes.offsetInBytes, w * h);
    for (var y = 0; y < h; y++) {
      final rowOff = y * w;
      var firstX = -1;
      for (var x = 0; x < w; x++) {
        if ((u32[rowOff + x] >>> 24) >= alphaThreshold) {
          firstX = x;
          break;
        }
      }
      if (firstX < 0) continue;
      if (y < minY) minY = y;
      maxY = y;
      if (firstX < minX) minX = firstX;
      if (firstX > maxX) maxX = firstX;
      for (var x = w - 1; x > maxX; x--) {
        if ((u32[rowOff + x] >>> 24) >= alphaThreshold) {
          maxX = x;
          break;
        }
      }
    }
  } else {
    for (var y = 0; y < h; y++) {
      final rowByte = y * w * 4;
      var firstX = -1;
      for (var x = 0; x < w; x++) {
        if (bytes[rowByte + x * 4 + 3] >= alphaThreshold) {
          firstX = x;
          break;
        }
      }
      if (firstX < 0) continue;
      if (y < minY) minY = y;
      maxY = y;
      if (firstX < minX) minX = firstX;
      if (firstX > maxX) maxX = firstX;
      for (var x = w - 1; x > maxX; x--) {
        if (bytes[rowByte + x * 4 + 3] >= alphaThreshold) {
          maxX = x;
          break;
        }
      }
    }
  }

  if (maxY < 0) return null;
  return Rect.fromLTWH(
    minX.toDouble(),
    minY.toDouble(),
    (maxX - minX + 1).toDouble(),
    (maxY - minY + 1).toDouble(),
  );
}

/// Affine transform: x' = a*x + b*y + tx ; y' = c*x + d*y + ty
class Affine {
  const Affine(this.a, this.b, this.c, this.d, this.tx, this.ty);
  const Affine.identity()
      : a = 1, b = 0, c = 0, d = 1, tx = 0, ty = 0;
  final double a, b, c, d, tx, ty;

  double get det => a * d - b * c;

  Offset applyPoint(double x, double y) =>
      Offset(a * x + b * y + tx, c * x + d * y + ty);

  Affine translate(double dx, double dy) =>
      Affine(a, b, c, d, tx + dx, ty + dy);

  Affine scale(double sx, double sy, double cx, double cy) => Affine(
      a * sx, b * sx, c * sy, d * sy,
      cx + (tx - cx) * sx, cy + (ty - cy) * sy);

  Affine rotate(double deg, double cx, double cy) {
    final r = deg * math.pi / 180;
    final cos = math.cos(r), sin = math.sin(r);
    final na = a * cos - c * sin;
    final nb = b * cos - d * sin;
    final nc = a * sin + c * cos;
    final nd = b * sin + d * cos;
    final ntx = cx + (tx - cx) * cos - (ty - cy) * sin;
    final nty = cy + (tx - cx) * sin + (ty - cy) * cos;
    return Affine(na, nb, nc, nd, ntx, nty);
  }

  /// Apply to raster with bilinear (or nearest-neighbor) sampling; output same size.
  Raster apply(Raster src, {bool bilinear = true}) =>
      applyAt(src, src.width, src.height, 0, 0, bilinear: bilinear);

  /// Apply to [src] positioned at ([srcOffsetX], [srcOffsetY]) in output
  /// coordinates, returning a [outW] x [outH] raster.
  Raster applyAt(
    Raster src,
    int outW,
    int outH,
    double srcOffsetX,
    double srcOffsetY, {
    bool bilinear = true,
  }) {
    final d0 = det;
    if (d0 == 0) {
      final out = Raster(outW, outH);
      out.composite(src, dx: srcOffsetX.round(), dy: srcOffsetY.round());
      return out;
    }

    final out = Raster(outW, outH);
    final srcW = src.width;
    final srcH = src.height;
    if (outW <= 0 || outH <= 0 || srcW <= 0 || srcH <= 0) return out;

    final bounds = rasterOpaqueBounds(src);
    if (bounds == null) return out;

    // Forward-map the opaque source bounds expanded by 1px for bilinear/edge
    // clamping so destination iteration skips all guaranteed-empty regions.
    final sMinX = bounds.left - 1.0;
    final sMaxX = bounds.right;
    final sMinY = bounds.top - 1.0;
    final sMaxY = bounds.bottom;

    final ox0 = a * (sMinX + srcOffsetX) + b * (sMinY + srcOffsetY) + tx;
    final oy0 = c * (sMinX + srcOffsetX) + d * (sMinY + srcOffsetY) + ty;
    final ox1 = a * (sMaxX + srcOffsetX) + b * (sMinY + srcOffsetY) + tx;
    final oy1 = c * (sMaxX + srcOffsetX) + d * (sMinY + srcOffsetY) + ty;
    final ox2 = a * (sMaxX + srcOffsetX) + b * (sMaxY + srcOffsetY) + tx;
    final oy2 = c * (sMaxX + srcOffsetX) + d * (sMaxY + srcOffsetY) + ty;
    final ox3 = a * (sMinX + srcOffsetX) + b * (sMaxY + srcOffsetY) + tx;
    final oy3 = c * (sMinX + srcOffsetX) + d * (sMaxY + srcOffsetY) + ty;

    var minDstX = math.min(math.min(ox0, ox1), math.min(ox2, ox3)).floor() - 1;
    var maxDstX = math.max(math.max(ox0, ox1), math.max(ox2, ox3)).ceil() + 1;
    var minDstY = math.min(math.min(oy0, oy1), math.min(oy2, oy3)).floor() - 1;
    var maxDstY = math.max(math.max(oy0, oy1), math.max(oy2, oy3)).ceil() + 1;

    if (minDstX < 0) minDstX = 0;
    if (minDstY < 0) minDstY = 0;
    if (maxDstX >= outW) maxDstX = outW - 1;
    if (maxDstY >= outH) maxDstY = outH - 1;
    if (minDstX > maxDstX || minDstY > maxDstY) return out;

    final ia = d / d0, ib = -b / d0, ic = -c / d0, id = a / d0;
    final itx = -(ia * tx + ib * ty) - srcOffsetX;
    final ity = -(ic * tx + id * ty) - srcOffsetY;

    final srcBytes = src.bytes;
    final outBytes = out.bytes;
    final srcStride = srcW * 4;
    final maxSrcX = srcW - 1;
    final maxSrcY = srcH - 1;

    if (bilinear) {
      for (var y = minDstY; y <= maxDstY; y++) {
        var fx = ia * minDstX + ib * y + itx;
        var fy = ic * minDstX + id * y + ity;
        var oi = (y * outW + minDstX) * 4;
        for (var x = minDstX; x <= maxDstX; x++, fx += ia, fy += ic, oi += 4) {
          final x0 = fx.floor();
          final y0 = fy.floor();
          if (x0 < -1 || y0 < -1 || x0 >= srcW || y0 >= srcH) continue;

          final sx0 = x0 < 0 ? 0 : x0;
          final x1 = x0 + 1;
          final sx1 = x1 >= srcW ? maxSrcX : x1;
          final sy0 = y0 < 0 ? 0 : y0;
          final y1 = y0 + 1;
          final sy1 = y1 >= srcH ? maxSrcY : y1;

          final row0 = sy0 * srcStride;
          final row1 = sy1 * srcStride;
          final sx04 = sx0 * 4;
          final sx14 = sx1 * 4;
          final i00 = row0 + sx04;
          final i10 = row0 + sx14;
          final i01 = row1 + sx04;
          final i11 = row1 + sx14;

          final a00 = srcBytes[i00 + 3];
          final a10 = srcBytes[i10 + 3];
          final a01 = srcBytes[i01 + 3];
          final a11 = srcBytes[i11 + 3];
          if ((a00 | a10 | a01 | a11) == 0) continue;

          final tx0 = fx - x0;
          final ty0 = fy - y0;
          final itx0 = 1.0 - tx0;
          final ity0 = 1.0 - ty0;
          final w00 = itx0 * ity0;
          final w10 = tx0 * ity0;
          final w01 = itx0 * ty0;
          final w11 = tx0 * ty0;

          final sumA = a00 * w00 + a10 * w10 + a01 * w01 + a11 * w11;
          final aVal = sumA.round().clamp(0, 255);
          if (aVal == 0) continue;

          // Premultiplied alpha weighting prevents dark halos on transparent edges.
          final pr00 = srcBytes[i00] * a00;
          final pg00 = srcBytes[i00 + 1] * a00;
          final pb00 = srcBytes[i00 + 2] * a00;
          final pr10 = srcBytes[i10] * a10;
          final pg10 = srcBytes[i10 + 1] * a10;
          final pb10 = srcBytes[i10 + 2] * a10;
          final pr01 = srcBytes[i01] * a01;
          final pg01 = srcBytes[i01 + 1] * a01;
          final pb01 = srcBytes[i01 + 2] * a01;
          final pr11 = srcBytes[i11] * a11;
          final pg11 = srcBytes[i11 + 1] * a11;
          final pb11 = srcBytes[i11 + 2] * a11;

          final sumR = pr00 * w00 + pr10 * w10 + pr01 * w01 + pr11 * w11;
          final sumG = pg00 * w00 + pg10 * w10 + pg01 * w01 + pg11 * w11;
          final sumB = pb00 * w00 + pb10 * w10 + pb01 * w01 + pb11 * w11;

          final r = (sumR / sumA).round().clamp(0, 255);
          final g = (sumG / sumA).round().clamp(0, 255);
          final b = (sumB / sumA).round().clamp(0, 255);

          outBytes[oi] = r;
          outBytes[oi + 1] = g;
          outBytes[oi + 2] = b;
          outBytes[oi + 3] = aVal;
        }
      }
    } else {
      for (var y = minDstY; y <= maxDstY; y++) {
        var fx = ia * minDstX + ib * y + itx;
        var fy = ic * minDstX + id * y + ity;
        var oi = (y * outW + minDstX) * 4;
        for (var x = minDstX; x <= maxDstX; x++, fx += ia, fy += ic, oi += 4) {
          final sx = fx.round();
          final sy = fy.round();
          if (sx < 0 || sy < 0 || sx >= srcW || sy >= srcH) continue;
          final si = sy * srcStride + sx * 4;
          final sa = srcBytes[si + 3];
          if (sa == 0) continue;
          outBytes[oi] = srcBytes[si];
          outBytes[oi + 1] = srcBytes[si + 1];
          outBytes[oi + 2] = srcBytes[si + 2];
          outBytes[oi + 3] = sa;
        }
      }
    }

    return out;
  }
}
