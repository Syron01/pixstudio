import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import '../core/raster.dart';

enum LiquifyMode { push, twirl, pinch, bloat }

/// Applies one liquify dab to [layer]. The warp samples a private copy of the
/// affected region, so a dab never feeds back into itself; pixels outside
/// [radius] are left untouched.
void applyLiquifyDab(
  Raster layer, {
  required Offset center,
  required Offset delta,
  required double radius,
  required double strength,
  required LiquifyMode mode,
}) {
  final r = radius.clamp(2.0, 512.0);
  final w = layer.width, h = layer.height;
  final cx = center.dx, cy = center.dy;
  final x0 = (cx - r).floor().clamp(0, w - 1);
  final y0 = (cy - r).floor().clamp(0, h - 1);
  final x1 = (cx + r).ceil().clamp(0, w - 1);
  final y1 = (cy + r).ceil().clamp(0, h - 1);
  final rw = x1 - x0 + 1;
  final rh = y1 - y0 + 1;
  if (rw <= 0 || rh <= 0) return;

  final src = Uint8List(rw * rh * 4);
  final layerBytes = layer.bytes;
  for (var yy = 0; yy < rh; yy++) {
    final sOff = ((y0 + yy) * w + x0) * 4;
    src.setRange(yy * rw * 4, (yy + 1) * rw * 4, layerBytes, sOff);
  }

  final s = strength.clamp(0.05, 1.0);
  final invR = 1.0 / r;
  final pushX = delta.dx * s * 1.6;
  final pushY = delta.dy * s * 1.6;
  final spin = s * 0.9 * (delta.distance.clamp(0.0, r) / r);
  final handleT = s * 0.35 * (delta.distance.clamp(0.0, r) / r);

  for (var yy = 0; yy < rh; yy++) {
    final py = y0 + yy + 0.5;
    for (var xx = 0; xx < rw; xx++) {
      final px = x0 + xx + 0.5;
      final dx = px - cx;
      final dy = py - cy;
      final d2 = (dx * dx + dy * dy) * invR * invR;
      if (d2 >= 1) continue;
      final fall = 1 - d2;
      final f = fall * fall;

      double sx, sy;
      switch (mode) {
        case LiquifyMode.push:
          sx = px - pushX * f;
          sy = py - pushY * f;
        case LiquifyMode.twirl:
          final a = spin * f;
          final ca = math.cos(a), sa = math.sin(a);
          sx = cx + dx * ca - dy * sa;
          sy = cy + dx * sa + dy * ca;
        case LiquifyMode.pinch:
          final k = 1 + handleT * f;
          sx = cx + dx * k;
          sy = cy + dy * k;
        case LiquifyMode.bloat:
          final k = 1 - handleT * 0.6 * f;
          sx = cx + dx * k;
          sy = cy + dy * k;
      }

      _sampleInto(layerBytes, (y0 + yy) * w + x0 + xx, src, rw, rh, x0, y0,
          sx, sy);
    }
  }
}

/// Bilinear sample of [src] (region [x0],[y0], size [rw]x[rh] at stride [rw])
/// at absolute canvas point ([sx],[sy]); writes straight-alpha RGBA into
/// [dst] at pixel offset [dstPix]. Colours are alpha-weighted so transparent
/// neighbours do not bleed grey halos.
void _sampleInto(Uint8List dst, int dstPix, Uint8List src, int rw, int rh,
    int x0, int y0, double sx, double sy) {
  final gx = (sx - x0 - 0.5).clamp(0.0, rw - 1.001);
  final gy = (sy - y0 - 0.5).clamp(0.0, rh - 1.001);
  final ix = gx.floor();
  final iy = gy.floor();
  final fx = gx - ix;
  final fy = gy - iy;
  final ix1 = math.min(ix + 1, rw - 1);
  final iy1 = math.min(iy + 1, rh - 1);
  final i00 = (iy * rw + ix) * 4;
  final i10 = (iy * rw + ix1) * 4;
  final i01 = (iy1 * rw + ix) * 4;
  final i11 = (iy1 * rw + ix1) * 4;
  final w00 = (1 - fx) * (1 - fy);
  final w10 = fx * (1 - fy);
  final w01 = (1 - fx) * fy;
  final w11 = fx * fy;
  final a = src[i00 + 3] * w00 +
      src[i10 + 3] * w10 +
      src[i01 + 3] * w01 +
      src[i11 + 3] * w11;
  if (a <= 0.5) return;
  final inv = 1.0 / a;
  final r = (src[i00] * src[i00 + 3] * w00 +
          src[i10] * src[i10 + 3] * w10 +
          src[i01] * src[i01 + 3] * w01 +
          src[i11] * src[i11 + 3] * w11) *
      inv;
  final g = (src[i00 + 1] * src[i00 + 3] * w00 +
          src[i10 + 1] * src[i10 + 3] * w10 +
          src[i01 + 1] * src[i01 + 3] * w01 +
          src[i11 + 1] * src[i11 + 3] * w11) *
      inv;
  final b = (src[i00 + 2] * src[i00 + 3] * w00 +
          src[i10 + 2] * src[i10 + 3] * w10 +
          src[i01 + 2] * src[i01 + 3] * w01 +
          src[i11 + 2] * src[i11 + 3] * w11) *
      inv;
  final o = dstPix * 4;
  dst[o] = r.round().clamp(0, 255);
  dst[o + 1] = g.round().clamp(0, 255);
  dst[o + 2] = b.round().clamp(0, 255);
  dst[o + 3] = a.round().clamp(0, 255);
}
