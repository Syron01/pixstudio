import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:image/image.dart' as img;

import 'blend.dart';

// Isolate-local scratch buffers used only for non-separable HSL blend modes.
final List<double> _sScratch = List<double>.filled(3, 0.0);
final List<double> _bScratch = List<double>.filled(3, 0.0);

double _clamp01(double x) => x < 0.0 ? 0.0 : (x > 1.0 ? 1.0 : x);

double _sepBlend(PixBlend mode, double cb, double cs) {
  switch (mode) {
    case PixBlend.multiply:
      return cb * cs;
    case PixBlend.screen:
      return cb + cs - cb * cs;
    case PixBlend.overlay:
      return cb <= 0.5 ? (cs * 2 * cb) : (cs + (2 * cb - 1) - cs * (2 * cb - 1));
    case PixBlend.darken:
      return cb < cs ? cb : cs;
    case PixBlend.lighten:
      return cb > cs ? cb : cs;
    case PixBlend.colorDodge:
      if (cb <= 0) return 0;
      if (cs >= 1) return 1;
      return math.min(1.0, cb / (1 - cs));
    case PixBlend.colorBurn:
      if (cb >= 1) return 1;
      if (cs <= 0) return 0;
      return 1 - math.min(1.0, (1 - cb) / cs);
    case PixBlend.hardLight:
      return cs <= 0.5 ? (cb * 2 * cs) : (cb + (2 * cs - 1) - cb * (2 * cs - 1));
    case PixBlend.softLight:
      if (cs <= 0.5) return cb - (1 - 2 * cs) * cb * (1 - cb);
      final d = cb <= 0.25 ? ((16 * cb - 12) * cb + 4) * cb : math.sqrt(cb);
      return cb + (2 * cs - 1) * (d - cb);
    case PixBlend.difference:
      return (cb - cs).abs();
    case PixBlend.exclusion:
      return cb + cs - 2 * cb * cs;
    case PixBlend.add:
      return _clamp01(cb + cs);
    case PixBlend.linearBurn:
      return _clamp01(cb + cs - 1);
    case PixBlend.vividLight:
      if (cs <= 0.5) {
        final s2 = 2 * cs;
        if (cb >= 1) return 1;
        if (s2 <= 0) return 0;
        return 1 - math.min(1.0, (1 - cb) / s2);
      }
      final s2 = 2 * cs - 1;
      if (cb <= 0) return 0;
      if (s2 >= 1) return 1;
      return math.min(1.0, cb / (1 - s2));
    case PixBlend.linearLight:
      return cs <= 0.5 ? _clamp01(cb + 2 * cs - 1) : _clamp01(cb + 2 * cs - 1);
    case PixBlend.pinLight:
      return cs <= 0.5 ? math.min(cb, 2 * cs) : math.max(cb, 2 * cs - 1);
    case PixBlend.hardMix:
      return cb + cs >= 1 ? 1.0 : 0.0;
    case PixBlend.subtract:
      return _clamp01(cb - cs);
    case PixBlend.divide:
      if (cb <= 0) return 0;
      if (cs <= 0) return 1;
      return math.min(1.0, cb / cs);
    default:
      return cs;
  }
}

/// Straight-alpha RGBA8888 pixel buffer. All CPU painting happens here;
/// [toUiImage] converts to premultiplied for GPU display.
class Raster {
  Raster(this.width, this.height) : bytes = Uint8List(width * height * 4);

  Raster.fromBytes(this.width, this.height, this.bytes)
      : assert(bytes.length == width * height * 4);

  final int width;
  final int height;
  final Uint8List bytes;
  int rev = 0;

  int get byteLength => bytes.length;

  Raster clone() => Raster.fromBytes(width, height, Uint8List.fromList(bytes));

  void touch() => rev++;

  void clear() {
    rev++;
    bytes.fillRange(0, bytes.length, 0);
  }

  bool inBounds(int x, int y) => x >= 0 && y >= 0 && x < width && y < height;

  int idx(int x, int y) => (y * width + x) * 4;

  void setPixel(int x, int y, int r, int g, int b, int a) {
    if (!inBounds(x, y)) return;
    rev++;
    final i = idx(x, y);
    bytes[i] = r;
    bytes[i + 1] = g;
    bytes[i + 2] = b;
    bytes[i + 3] = a;
  }

  /// Fast src-over / dst-out blit used by dab stamping.
  void blendPixel(int x, int y, int r, int g, int b, int a,
      {bool erase = false, double opacity = 1}) {
    if (a == 0 || !inBounds(x, y)) return;
    rev++;
    _blendPixelAt(idx(x, y), r, g, b, a, erase: erase, opacity: opacity);
  }

  void _blendPixelAt(int i, int r, int g, int b, int a,
      {bool erase = false, double opacity = 1}) {
    final sa = opacity >= 1.0 ? a : (a * opacity).round();
    if (sa <= 0) return;
    final saC = sa > 255 ? 255 : sa;
    final da = bytes[i + 3];
    if (erase) {
      if (da == 0) return;
      if (saC == 255) {
        bytes[i + 3] = 0;
      } else {
        final t = da * (255 - saC) + 128;
        bytes[i + 3] = (t + (t >> 8)) >> 8;
      }
      return;
    }
    if (saC == 255 || da == 0) {
      bytes[i] = r;
      bytes[i + 1] = g;
      bytes[i + 2] = b;
      bytes[i + 3] = saC;
      return;
    }
    if (da == 255) {
      final invSa = 255 - saC;
      final t0 = r * saC + bytes[i] * invSa + 128;
      final t1 = g * saC + bytes[i + 1] * invSa + 128;
      final t2 = b * saC + bytes[i + 2] * invSa + 128;
      bytes[i] = (t0 + (t0 >> 8)) >> 8;
      bytes[i + 1] = (t1 + (t1 >> 8)) >> 8;
      bytes[i + 2] = (t2 + (t2 >> 8)) >> 8;
      return;
    }
    final invSa = 255 - saC;
    final sa255 = saC * 255;
    final k = da * invSa;
    final oa255 = sa255 + k;
    final halfOa = oa255 >> 1;
    bytes[i] = (r * sa255 + bytes[i] * k + halfOa) ~/ oa255;
    bytes[i + 1] = (g * sa255 + bytes[i + 1] * k + halfOa) ~/ oa255;
    bytes[i + 2] = (b * sa255 + bytes[i + 2] * k + halfOa) ~/ oa255;
    final ta = oa255 + 128;
    bytes[i + 3] = (ta + (ta >> 8)) >> 8;
  }

  void blendPixelMode(int x, int y, int r, int g, int b, int a, PixBlend mode,
      {double opacity = 1}) {
    if (a == 0 || !inBounds(x, y)) return;
    rev++;
    _blendPixelModeAt(idx(x, y), x, y, r, g, b, a, mode, opacity: opacity);
  }

  void _blendPixelModeAt(
      int i, int x, int y, int r, int g, int b, int a, PixBlend mode,
      {double opacity = 1}) {
    if (mode == PixBlend.normal) {
      _blendPixelAt(i, r, g, b, a, opacity: opacity);
      return;
    }
    if (mode == PixBlend.dissolve) {
      if (dissolveKeeps(x, y, (a / 255) * opacity)) {
        _blendPixelAt(i, r, g, b, 255);
      }
      return;
    }
    final sa = (a / 255) * opacity;
    if (sa <= 0) return;
    final da = bytes[i + 3] / 255;
    if (mode == PixBlend.behind) {
      // dst-over: source only shows where destination is transparent.
      final oa = da + sa * (1 - da);
      if (oa <= 0) return;
      final ks = sa * (1 - da);
      final invOa = 1.0 / oa;
      bytes[i] = ((bytes[i] * da + r * ks) * invOa).round().clamp(0, 255);
      bytes[i + 1] =
          ((bytes[i + 1] * da + g * ks) * invOa).round().clamp(0, 255);
      bytes[i + 2] =
          ((bytes[i + 2] * da + b * ks) * invOa).round().clamp(0, 255);
      bytes[i + 3] = (oa * 255).round().clamp(0, 255);
      return;
    }
    if (da == 0) {
      _blendPixelAt(i, r, g, b, a, opacity: opacity);
      return;
    }
    final sr = r / 255, sg = g / 255, sb = b / 255;
    final dr = bytes[i] / 255, dg = bytes[i + 1] / 255, db = bytes[i + 2] / 255;
    double blR, blG, blB;
    switch (mode) {
      case PixBlend.darkerColor:
        if (sr + sg + sb < dr + dg + db) {
          blR = sr; blG = sg; blB = sb;
        } else {
          blR = dr; blG = dg; blB = db;
        }
      case PixBlend.lighterColor:
        if (sr + sg + sb > dr + dg + db) {
          blR = sr; blG = sg; blB = sb;
        } else {
          blR = dr; blG = dg; blB = db;
        }
      case PixBlend.hue:
      case PixBlend.saturation:
      case PixBlend.color:
      case PixBlend.luminosity:
        _sScratch[0] = sr;
        _sScratch[1] = sg;
        _sScratch[2] = sb;
        _bScratch[0] = dr;
        _bScratch[1] = dg;
        _bScratch[2] = db;
        final blended = blendChannels(mode, _sScratch, _bScratch);
        blR = blended[0];
        blG = blended[1];
        blB = blended[2];
      default:
        blR = _sepBlend(mode, dr, sr);
        blG = _sepBlend(mode, dg, sg);
        blB = _sepBlend(mode, db, sb);
    }
    final oa = sa + da * (1 - sa);
    final invOa = 1.0 / oa;
    final k = sa * (1 - da);
    final k2 = sa * da;
    final k3 = (1 - sa) * da;
    bytes[i] =
        (((k * sr + k2 * blR + k3 * dr) * invOa) * 255).round().clamp(0, 255);
    bytes[i + 1] =
        (((k * sg + k2 * blG + k3 * dg) * invOa) * 255).round().clamp(0, 255);
    bytes[i + 2] =
        (((k * sb + k2 * blB + k3 * db) * invOa) * 255).round().clamp(0, 255);
    bytes[i + 3] = (oa * 255).round().clamp(0, 255);
  }

  /// Composite [src] onto this raster at (dx, dy).
  void composite(Raster src,
      {double opacity = 1,
      PixBlend mode = PixBlend.normal,
      int dx = 0,
      int dy = 0,
      Raster? mask}) {
    if (opacity <= 0) return;
    final x0 = dx < 0 ? -dx : 0;
    final y0 = dy < 0 ? -dy : 0;
    var x1 = (width - dx) < src.width ? (width - dx) : src.width;
    var y1 = (height - dy) < src.height ? (height - dy) : src.height;
    if (mask != null) {
      if (x1 > mask.width - dx) x1 = mask.width - dx;
      if (y1 > mask.height - dy) y1 = mask.height - dy;
    }
    if (x0 >= x1 || y0 >= y1) return;
    rev++;

    final srcBytes = src.bytes;
    final dstBytes = bytes;
    final srcW = src.width;
    final dstW = width;

    if (mode == PixBlend.normal && mask == null) {
      final opFixed =
          opacity >= 1.0 ? 256 : (opacity * 256).round().clamp(0, 256);
      if (opFixed == 0) return;
      final rowSpan = x1 - x0;
      for (var y = y0; y < y1; y++) {
        var si = (y * srcW + x0) * 4;
        var di = ((y + dy) * dstW + (x0 + dx)) * 4;
        for (var x = 0; x < rowSpan; x++, si += 4, di += 4) {
          final a = srcBytes[si + 3];
          if (a == 0) continue;
          final sa = opFixed == 256 ? a : (a * opFixed + 128) >> 8;
          if (sa == 0) continue;
          if (sa == 255) {
            dstBytes[di] = srcBytes[si];
            dstBytes[di + 1] = srcBytes[si + 1];
            dstBytes[di + 2] = srcBytes[si + 2];
            dstBytes[di + 3] = 255;
            continue;
          }
          final da = dstBytes[di + 3];
          if (da == 0) {
            dstBytes[di] = srcBytes[si];
            dstBytes[di + 1] = srcBytes[si + 1];
            dstBytes[di + 2] = srcBytes[si + 2];
            dstBytes[di + 3] = sa;
            continue;
          }
          if (da == 255) {
            final invSa = 255 - sa;
            final t0 = srcBytes[si] * sa + dstBytes[di] * invSa + 128;
            final t1 = srcBytes[si + 1] * sa + dstBytes[di + 1] * invSa + 128;
            final t2 = srcBytes[si + 2] * sa + dstBytes[di + 2] * invSa + 128;
            dstBytes[di] = (t0 + (t0 >> 8)) >> 8;
            dstBytes[di + 1] = (t1 + (t1 >> 8)) >> 8;
            dstBytes[di + 2] = (t2 + (t2 >> 8)) >> 8;
            continue;
          }
          final invSa = 255 - sa;
          final sa255 = sa * 255;
          final k = da * invSa;
          final oa255 = sa255 + k;
          final halfOa = oa255 >> 1;
          dstBytes[di] =
              (srcBytes[si] * sa255 + dstBytes[di] * k + halfOa) ~/ oa255;
          dstBytes[di + 1] =
              (srcBytes[si + 1] * sa255 + dstBytes[di + 1] * k + halfOa) ~/
                  oa255;
          dstBytes[di + 2] =
              (srcBytes[si + 2] * sa255 + dstBytes[di + 2] * k + halfOa) ~/
                  oa255;
          final ta = oa255 + 128;
          dstBytes[di + 3] = (ta + (ta >> 8)) >> 8;
        }
      }
      return;
    }

    final maskBytes = mask?.bytes;
    final maskW = mask?.width ?? 0;
    for (var y = y0; y < y1; y++) {
      final destY = y + dy;
      var si = (y * srcW + x0) * 4;
      var di = (destY * dstW + (x0 + dx)) * 4;
      var mi = maskBytes != null ? (destY * maskW + (x0 + dx)) * 4 + 3 : 0;
      for (var x = x0; x < x1; x++, si += 4, di += 4, mi += 4) {
        var a = srcBytes[si + 3];
        if (a == 0) continue;
        if (maskBytes != null) {
          final ma = maskBytes[mi];
          if (ma == 0) continue;
          final ta = a * ma + 128;
          a = (ta + (ta >> 8)) >> 8;
          if (a == 0) continue;
        }
        _blendPixelModeAt(di, x + dx, destY, srcBytes[si], srcBytes[si + 1],
            srcBytes[si + 2], a, mode,
            opacity: opacity);
      }
    }
  }

  Future<ui.Image> toUiImage() async {
    final len = bytes.length;
    final premul = Uint8List(len);
    if (Endian.host == Endian.little && len >= 4 && (bytes.offsetInBytes & 3) == 0) {
      final src32 = Uint32List.view(bytes.buffer, bytes.offsetInBytes, len >> 2);
      final dst32 = Uint32List.view(premul.buffer, 0, len >> 2);
      final n = src32.length;
      var i = 0;
      // Skip 2 transparent pixels at a time when aligned on empty regions.
      if ((bytes.offsetInBytes & 7) == 0 && n >= 2) {
        final src64 = Uint64List.view(bytes.buffer, bytes.offsetInBytes, n >> 1);
        final pairs = src64.length;
        for (var k = 0; k < pairs; k++) {
          final v64 = src64[k];
          if (v64 == 0) continue;
          final idx0 = k << 1;
          final p0 = src32[idx0];
          final a0 = p0 >>> 24;
          if (a0 == 255) {
            dst32[idx0] = p0;
          } else if (a0 != 0) {
            final b = idx0 << 2;
            premul[b] = (bytes[b] * a0 * 32897) >> 23;
            premul[b + 1] = (bytes[b + 1] * a0 * 32897) >> 23;
            premul[b + 2] = (bytes[b + 2] * a0 * 32897) >> 23;
            premul[b + 3] = a0;
          }
          final idx1 = idx0 + 1;
          final p1 = src32[idx1];
          final a1 = p1 >>> 24;
          if (a1 == 255) {
            dst32[idx1] = p1;
          } else if (a1 != 0) {
            final b = idx1 << 2;
            premul[b] = (bytes[b] * a1 * 32897) >> 23;
            premul[b + 1] = (bytes[b + 1] * a1 * 32897) >> 23;
            premul[b + 2] = (bytes[b + 2] * a1 * 32897) >> 23;
            premul[b + 3] = a1;
          }
        }
        i = pairs << 1;
      }
      for (; i < n; i++) {
        final p = src32[i];
        if (p == 0) continue;
        final a = p >>> 24;
        if (a == 255) {
          dst32[i] = p;
        } else if (a != 0) {
          final b = i << 2;
          premul[b] = (bytes[b] * a * 32897) >> 23;
          premul[b + 1] = (bytes[b + 1] * a * 32897) >> 23;
          premul[b + 2] = (bytes[b + 2] * a * 32897) >> 23;
          premul[b + 3] = a;
        }
      }
    } else {
      for (var i = 0; i < len; i += 4) {
        final a = bytes[i + 3];
        if (a == 0) continue;
        if (a == 255) {
          premul[i] = bytes[i];
          premul[i + 1] = bytes[i + 1];
          premul[i + 2] = bytes[i + 2];
          premul[i + 3] = 255;
        } else {
          premul[i] = (bytes[i] * a * 32897) >> 23;
          premul[i + 1] = (bytes[i + 1] * a * 32897) >> 23;
          premul[i + 2] = (bytes[i + 2] * a * 32897) >> 23;
          premul[i + 3] = a;
        }
      }
    }
    return decodeImageFromPixels(
        premul, width, height, ui.PixelFormat.rgba8888);
  }

  Uint8List encodePng() {
    final image = img.Image.fromBytes(
        width: width,
        height: height,
        bytes: bytes.buffer,
        numChannels: 4,
        order: img.ChannelOrder.rgba);
    return Uint8List.fromList(img.encodePng(image));
  }

  Uint8List encodeJpeg({int quality = 92}) {
    final image = img.Image.fromBytes(
        width: width,
        height: height,
        bytes: bytes.buffer,
        numChannels: 4,
        order: img.ChannelOrder.rgba);
    return Uint8List.fromList(img.encodeJpg(image, quality: quality));
  }

  static Raster? fromPng(Uint8List data) {
    final image = img.decodePng(data);
    if (image == null) return null;
    return fromImage(image);
  }

  static Raster fromImage(img.Image image) {
    final out = Raster(image.width, image.height);
    var i = 0;
    for (var y = 0; y < image.height; y++) {
      for (var x = 0; x < image.width; x++) {
        final p = image.getPixel(x, y);
        out.bytes[i] = p.r.toInt();
        out.bytes[i + 1] = p.g.toInt();
        out.bytes[i + 2] = p.b.toInt();
        out.bytes[i + 3] = p.a.toInt();
        i += 4;
      }
    }
    return out;
  }

  /// Bilinear resample of this raster into [dw] x [dh].
  ///
  /// Out-of-bounds taps are treated as transparent black `(0, 0, 0, 0)` without
  /// repeating edge border pixels. RGB channels are interpolated in
  /// premultiplied space to eliminate dark halos around transparent edges.
  Raster resized(int dw, int dh) {
    if (dw <= 0 || dh <= 0) return Raster(0, 0);
    if (width <= 0 || height <= 0) return Raster(dw, dh);
    if (dw == width && dh == height) return clone();
    final out = Raster(dw, dh);
    final sx = width / dw, sy = height / dh;
    final x0s = Int32List(dw);
    final x1s = Int32List(dw);
    final wx0s = Int32List(dw);
    final wx1s = Int32List(dw);
    for (var x = 0; x < dw; x++) {
      final fx = (x + 0.5) * sx - 0.5;
      final x0 = fx.floor();
      final x1 = x0 + 1;
      x0s[x] = (x0 >= 0 && x0 < width) ? x0 * 4 : -1;
      x1s[x] = (x1 >= 0 && x1 < width) ? x1 * 4 : -1;
      final wx1 = ((fx - x0) * 256).round().clamp(0, 256);
      wx1s[x] = wx1;
      wx0s[x] = 256 - wx1;
    }
    final srcBytes = bytes;
    final dstBytes = out.bytes;
    final rowStride = width * 4;
    var oi = 0;
    for (var y = 0; y < dh; y++) {
      final fy = (y + 0.5) * sy - 0.5;
      final y0 = fy.floor();
      final y1 = y0 + 1;
      final wy1 = ((fy - y0) * 256).round().clamp(0, 256);
      final wy0 = 256 - wy1;
      final r0 = (y0 >= 0 && y0 < height) ? y0 * rowStride : -1;
      final r1 = (y1 >= 0 && y1 < height) ? y1 * rowStride : -1;
      for (var x = 0; x < dw; x++) {
        final ox0 = x0s[x];
        final ox1 = x1s[x];

        var a00 = 0, pr00 = 0, pg00 = 0, pb00 = 0;
        if (r0 >= 0 && ox0 >= 0) {
          final i00 = r0 + ox0;
          a00 = srcBytes[i00 + 3];
          if (a00 != 0) {
            pr00 = srcBytes[i00] * a00;
            pg00 = srcBytes[i00 + 1] * a00;
            pb00 = srcBytes[i00 + 2] * a00;
          }
        }

        var a10 = 0, pr10 = 0, pg10 = 0, pb10 = 0;
        if (r0 >= 0 && ox1 >= 0) {
          final i10 = r0 + ox1;
          a10 = srcBytes[i10 + 3];
          if (a10 != 0) {
            pr10 = srcBytes[i10] * a10;
            pg10 = srcBytes[i10 + 1] * a10;
            pb10 = srcBytes[i10 + 2] * a10;
          }
        }

        var a01 = 0, pr01 = 0, pg01 = 0, pb01 = 0;
        if (r1 >= 0 && ox0 >= 0) {
          final i01 = r1 + ox0;
          a01 = srcBytes[i01 + 3];
          if (a01 != 0) {
            pr01 = srcBytes[i01] * a01;
            pg01 = srcBytes[i01 + 1] * a01;
            pb01 = srcBytes[i01 + 2] * a01;
          }
        }

        var a11 = 0, pr11 = 0, pg11 = 0, pb11 = 0;
        if (r1 >= 0 && ox1 >= 0) {
          final i11 = r1 + ox1;
          a11 = srcBytes[i11 + 3];
          if (a11 != 0) {
            pr11 = srcBytes[i11] * a11;
            pg11 = srcBytes[i11 + 1] * a11;
            pb11 = srcBytes[i11 + 2] * a11;
          }
        }

        final anyA = a00 | a10 | a01 | a11;
        if (anyA == 0) {
          oi += 4;
          continue;
        }

        final wx0 = wx0s[x];
        final wx1 = wx1s[x];
        final w00 = wx0 * wy0;
        final w10 = wx1 * wy0;
        final w01 = wx0 * wy1;
        final w11 = wx1 * wy1;

        final sumA = a00 * w00 + a10 * w10 + a01 * w01 + a11 * w11;
        final dstA = (sumA + 32768) >> 16;
        if (dstA <= 0 || sumA <= 0) {
          oi += 4;
          continue;
        }

        final sumPR = pr00 * w00 + pr10 * w10 + pr01 * w01 + pr11 * w11;
        final sumPG = pg00 * w00 + pg10 * w10 + pg01 * w01 + pg11 * w11;
        final sumPB = pb00 * w00 + pb10 * w10 + pb01 * w01 + pb11 * w11;

        final halfA = sumA >> 1;
        dstBytes[oi] = ((sumPR + halfA) ~/ sumA).clamp(0, 255);
        dstBytes[oi + 1] = ((sumPG + halfA) ~/ sumA).clamp(0, 255);
        dstBytes[oi + 2] = ((sumPB + halfA) ~/ sumA).clamp(0, 255);
        dstBytes[oi + 3] = dstA.clamp(0, 255);
        oi += 4;
      }
    }
    return out;
  }

  void flip({bool horizontal = false, bool vertical = false}) {
    if (!horizontal && !vertical) return;
    rev++;
    if (horizontal) {
      for (var y = 0; y < height; y++) {
        for (var x = 0; x < width ~/ 2; x++) {
          final a = idx(x, y), b = idx(width - 1 - x, y);
          for (var c = 0; c < 4; c++) {
            final t = bytes[a + c];
            bytes[a + c] = bytes[b + c];
            bytes[b + c] = t;
          }
        }
      }
    }
    if (vertical) {
      for (var y = 0; y < height ~/ 2; y++) {
        final a = y * width * 4, b = (height - 1 - y) * width * 4;
        for (var i = 0; i < width * 4; i++) {
          final t = bytes[a + i];
          bytes[a + i] = bytes[b + i];
          bytes[b + i] = t;
        }
      }
    }
  }

  /// Composites a list of [layers] onto this raster using unified clipping
  /// group logic.
  ///
  /// For clipping runs `[base, clipped_1, ..., clipped_k]`:
  /// - If `!base.visible`, skips the entire clipping run.
  /// - Clones `base.raster` once into an isolated group buffer.
  /// - For each visible clipped layer, composites it onto `group` with its
  ///   opacity and blend mode.
  /// - Masks `group`'s alpha by `base.raster`'s alpha (`dstIn` clipping).
  /// - Composites `group` onto this raster with `base.opacity` and `base.blend`.
  void compositeLayerList(
    List<dynamic> layers, {
    bool Function(dynamic l)? isVisible,
    Raster? Function(dynamic l)? getRaster,
    double Function(dynamic l)? getOpacity,
    PixBlend Function(dynamic l)? getBlend,
    bool Function(dynamic l)? isClipped,
  }) {
    if (layers.isEmpty || width <= 0 || height <= 0) return;
    var i = 0;
    while (i < layers.length) {
      final base = _extractLayerData(layers[i],
          isVisible: isVisible,
          getRaster: getRaster,
          getOpacity: getOpacity,
          getBlend: getBlend,
          isClipped: isClipped);

      // Find clipping run: all contiguous layers above base with clipped == true.
      var j = i + 1;
      while (j < layers.length) {
        final next = _extractLayerData(layers[j],
            isVisible: isVisible,
            getRaster: getRaster,
            getOpacity: getOpacity,
            getBlend: getBlend,
            isClipped: isClipped);
        if (!next.clipped) break;
        j++;
      }

      // If !base.visible or base has no raster, skip the entire clipping run!
      if (!base.visible || base.raster == null) {
        i = j;
        continue;
      }

      final baseRaster = (base.raster!.width == width && base.raster!.height == height)
          ? base.raster!
          : base.raster!.resized(width, height);

      final hasClipped = j > i + 1;
      if (!hasClipped) {
        if (base.opacity > 0) {
          composite(baseRaster, opacity: base.opacity, mode: base.blend);
        }
        i = j;
        continue;
      }

      // Base has one or more clipped layers attached.
      // Check if any clipped layer is visible.
      var anyVisibleClipped = false;
      for (var k = i + 1; k < j; k++) {
        final c = _extractLayerData(layers[k],
            isVisible: isVisible,
            getRaster: getRaster,
            getOpacity: getOpacity,
            getBlend: getBlend,
            isClipped: isClipped);
        if (c.visible && c.raster != null && c.opacity > 0) {
          anyVisibleClipped = true;
          break;
        }
      }

      if (!anyVisibleClipped) {
        if (base.opacity > 0) {
          composite(baseRaster, opacity: base.opacity, mode: base.blend);
        }
        i = j;
        continue;
      }

      // 1. Clone base.raster once into an isolated group buffer.
      final group = baseRaster.clone();

      // 2. For each visible clipped layer, composite onto group with its opacity and blend mode.
      for (var k = i + 1; k < j; k++) {
        final c = _extractLayerData(layers[k],
            isVisible: isVisible,
            getRaster: getRaster,
            getOpacity: getOpacity,
            getBlend: getBlend,
            isClipped: isClipped);
        if (!c.visible || c.raster == null || c.opacity <= 0) continue;

        final cRaster = (c.raster!.width == width && c.raster!.height == height)
            ? c.raster!
            : c.raster!.resized(width, height);

        group.composite(cRaster, opacity: c.opacity, mode: c.blend);
      }

      // 3. Mask group's alpha by base.raster's alpha (dstIn clipping).
      final gb = group.bytes;
      final bb = baseRaster.bytes;
      final len = gb.length;
      for (var p = 3; p < len; p += 4) {
        final t = gb[p] * bb[p] + 128;
        gb[p] = (t + (t >> 8)) >> 8;
      }

      // 4. Composite group onto this raster with base.opacity and base.blend.
      if (base.opacity > 0) {
        composite(group, opacity: base.opacity, mode: base.blend);
      }

      i = j;
    }
  }
}

/// Composites [layers] into a new [Raster] using unified clipping-group logic.
///
/// Handles arbitrary layer representations (e.g. `PaintLayer`, records, custom
/// jobs) extracting `raster`, `opacity`, `blend`/`mode`, `visible`, and `clipped`.
/// If [width] and [height] are omitted, dimensions are inferred from the first
/// layer containing a non-null raster.
///
/// Correctly handles:
/// - Single composite pass (no double-compositing of base layers).
/// - Hidden base layers (skips the entire clipping run).
/// - Chained clipping masks (`A <- B <- C`).
Raster compositeLayers(
  List<dynamic> layers, {
  int? width,
  int? height,
  bool white = false,
  bool Function(dynamic l)? isVisible,
  Raster? Function(dynamic l)? getRaster,
  double Function(dynamic l)? getOpacity,
  PixBlend Function(dynamic l)? getBlend,
  bool Function(dynamic l)? isClipped,
}) {
  int w = width ?? 0;
  int h = height ?? 0;
  if (w <= 0 || h <= 0) {
    for (final l in layers) {
      final data = _extractLayerData(l,
          isVisible: isVisible,
          getRaster: getRaster,
          getOpacity: getOpacity,
          getBlend: getBlend,
          isClipped: isClipped);
      if (data.raster != null) {
        if (w <= 0) w = data.raster!.width;
        if (h <= 0) h = data.raster!.height;
        break;
      }
    }
  }
  if (w <= 0) w = 1;
  if (h <= 0) h = 1;

  final out = Raster(w, h);
  if (white) {
    out.bytes.fillRange(0, out.bytes.length, 255);
  }
  out.compositeLayerList(
    layers,
    isVisible: isVisible,
    getRaster: getRaster,
    getOpacity: getOpacity,
    getBlend: getBlend,
    isClipped: isClipped,
  );
  return out;
}

/// Composites [layers] at downsampled [targetW] x [targetH] resolution by
/// resampling each visible layer before blending, avoiding full-resolution
/// compositing work for thumbnails and timelapse frames.
///
/// Uses the canonical [compositeLayers] unified clipping-group logic.
Raster compositeScaled(
  List<dynamic> layers,
  int targetW,
  int targetH, {
  bool white = false,
}) {
  return compositeLayers(
    layers,
    width: targetW,
    height: targetH,
    white: white,
  );
}

({
  Raster? raster,
  double opacity,
  PixBlend blend,
  bool visible,
  bool clipped,
}) _extractLayerData(
  dynamic l, {
  bool Function(dynamic l)? isVisible,
  Raster? Function(dynamic l)? getRaster,
  double Function(dynamic l)? getOpacity,
  PixBlend Function(dynamic l)? getBlend,
  bool Function(dynamic l)? isClipped,
}) {
  if (l == null) {
    return (
      raster: null,
      opacity: 0.0,
      blend: PixBlend.normal,
      visible: false,
      clipped: false,
    );
  }

  Raster? r = getRaster != null ? getRaster(l) : null;
  double? op = getOpacity != null ? getOpacity(l) : null;
  PixBlend? b = getBlend != null ? getBlend(l) : null;
  bool? vis = isVisible != null ? isVisible(l) : null;
  bool? clip = isClipped != null ? isClipped(l) : null;

  if (l is ({Raster raster, double opacity, PixBlend mode, bool visible, bool clipped})) {
    r ??= l.raster;
    op ??= l.opacity;
    b ??= l.mode;
    vis ??= l.visible;
    clip ??= l.clipped;
  } else if (l is ({Raster? raster, double opacity, PixBlend mode, bool visible, bool clipped})) {
    r ??= l.raster;
    op ??= l.opacity;
    b ??= l.mode;
    vis ??= l.visible;
    clip ??= l.clipped;
  } else if (l is ({Raster raster, double opacity, PixBlend blend, bool visible, bool clipped})) {
    r ??= l.raster;
    op ??= l.opacity;
    b ??= l.blend;
    vis ??= l.visible;
    clip ??= l.clipped;
  } else if (l is ({Raster? raster, double opacity, PixBlend blend, bool visible, bool clipped})) {
    r ??= l.raster;
    op ??= l.opacity;
    b ??= l.blend;
    vis ??= l.visible;
    clip ??= l.clipped;
  } else if (l is Map) {
    r ??= l['raster'] as Raster?;
    op ??= (l['opacity'] as num?)?.toDouble();
    final rawBlend = l['blend'] ?? l['mode'];
    if (rawBlend is PixBlend) {
      b ??= rawBlend;
    } else if (rawBlend is int && rawBlend >= 0 && rawBlend < PixBlend.values.length) {
      b ??= PixBlend.values[rawBlend];
    }
    vis ??= l['visible'] as bool?;
    clip ??= l['clipped'] as bool?;
  } else if (l is Raster) {
    r ??= l;
  } else {
    if (r == null) {
      try {
        r = l.raster as Raster?;
      } catch (_) {}
    }
    if (op == null) {
      try {
        op = (l.opacity as num).toDouble();
      } catch (_) {}
    }
    if (b == null) {
      try {
        final raw = l.blend;
        if (raw is PixBlend) {
          b = raw;
        } else if (raw is int && raw >= 0 && raw < PixBlend.values.length) {
          b = PixBlend.values[raw];
        }
      } catch (_) {}
      if (b == null) {
        try {
          final raw = l.mode;
          if (raw is PixBlend) {
            b = raw;
          } else if (raw is int && raw >= 0 && raw < PixBlend.values.length) {
            b = PixBlend.values[raw];
          }
        } catch (_) {}
      }
    }
    if (vis == null) {
      try {
        vis = l.visible as bool;
      } catch (_) {}
    }
    if (clip == null) {
      try {
        clip = l.clipped as bool;
      } catch (_) {}
    }
  }

  return (
    raster: r,
    opacity: op ?? 1.0,
    blend: b ?? PixBlend.normal,
    visible: vis ?? true,
    clipped: clip ?? false,
  );
}

Future<ui.Image> decodeImageFromPixels(
    Uint8List pixels, int width, int height, ui.PixelFormat format) {
  final completer = Completer<ui.Image>();
  ui.decodeImageFromPixels(pixels, width, height, format, completer.complete);
  return completer.future;
}