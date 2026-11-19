import 'dart:math' as math;
import 'dart:typed_data';

import '../core/colorx.dart';

class FilterJob {
  FilterJob(this.bytes, this.width, this.height, this.name, this.params);
  final Uint8List bytes;
  final int width, height;
  final String name;
  final Map<String, double> params;
}

double _p(FilterJob j, String k, [double def = 0]) => j.params[k] ?? def;

Uint8List runFilter(FilterJob j) {
  final px = j.bytes;
  final n = px.length;
  switch (j.name) {
    case 'brightness':
      final v = _p(j, 'value', 0) * 255;
      for (var i = 0; i < n; i += 4) {
        if (px[i + 3] == 0) continue;
        px[i] = (px[i] + v).round().clamp(0, 255);
        px[i + 1] = (px[i + 1] + v).round().clamp(0, 255);
        px[i + 2] = (px[i + 2] + v).round().clamp(0, 255);
      }
    case 'contrast':
      final c = _p(j, 'value', 0);
      final f = (1 + c) / (1 - c.clamp(-0.99, 0.99));
      for (var i = 0; i < n; i += 4) {
        if (px[i + 3] == 0) continue;
        for (var k = 0; k < 3; k++) {
          px[i + k] = ((px[i + k] - 128) * f + 128).round().clamp(0, 255);
        }
      }
    case 'saturation':
      final s = 1 + _p(j, 'value', 0);
      for (var i = 0; i < n; i += 4) {
        if (px[i + 3] == 0) continue;
        final l = 0.3 * px[i] + 0.59 * px[i + 1] + 0.11 * px[i + 2];
        for (var k = 0; k < 3; k++) {
          px[i + k] = (l + (px[i + k] - l) * s).round().clamp(0, 255);
        }
      }
    case 'hue':
      final shift = _p(j, 'value', 0);
      for (var i = 0; i < n; i += 4) {
        if (px[i + 3] == 0) continue;
        final hsv = ColorX.rgbToHsv(px[i], px[i + 1], px[i + 2]);
        final rgb = ColorX.hsvToRgb(hsv[0] + shift, hsv[1], hsv[2]);
        px[i] = rgb[0]; px[i + 1] = rgb[1]; px[i + 2] = rgb[2];
      }
    case 'invert':
      for (var i = 0; i < n; i += 4) {
        if (px[i + 3] == 0) continue;
        px[i] = 255 - px[i];
        px[i + 1] = 255 - px[i + 1];
        px[i + 2] = 255 - px[i + 2];
      }
    case 'grayscale':
      for (var i = 0; i < n; i += 4) {
        if (px[i + 3] == 0) continue;
        final l = (0.3 * px[i] + 0.59 * px[i + 1] + 0.11 * px[i + 2]).round();
        px[i] = l; px[i + 1] = l; px[i + 2] = l;
      }
    case 'sepia':
      for (var i = 0; i < n; i += 4) {
        if (px[i + 3] == 0) continue;
        final r = px[i], g = px[i + 1], b = px[i + 2];
        px[i] = (0.393 * r + 0.769 * g + 0.189 * b).round().clamp(0, 255);
        px[i + 1] = (0.349 * r + 0.686 * g + 0.168 * b).round().clamp(0, 255);
        px[i + 2] = (0.272 * r + 0.534 * g + 0.131 * b).round().clamp(0, 255);
      }
    case 'posterize':
      final levels = _p(j, 'levels', 4).clamp(2, 16).round();
      final step = 255 / (levels - 1);
      for (var i = 0; i < n; i += 4) {
        if (px[i + 3] == 0) continue;
        for (var k = 0; k < 3; k++) {
          px[i + k] = ((px[i + k] / step).round() * step).round();
        }
      }
    case 'threshold':
      final t = _p(j, 'value', 128);
      for (var i = 0; i < n; i += 4) {
        if (px[i + 3] == 0) continue;
        final l = 0.3 * px[i] + 0.59 * px[i + 1] + 0.11 * px[i + 2];
        final v = l >= t ? 255 : 0;
        px[i] = v; px[i + 1] = v; px[i + 2] = v;
      }
    case 'noise':
      final amt = _p(j, 'amount', 0.2) * 255;
      final rnd = math.Random(42);
      for (var i = 0; i < n; i += 4) {
        final v = (rnd.nextDouble() * 2 - 1) * amt;
        for (var k = 0; k < 3; k++) {
          px[i + k] = (px[i + k] + v).round().clamp(0, 255);
        }
      }
    case 'mosaic':
      _mosaic(j, _p(j, 'size', 8).round().clamp(2, 64));
    case 'blur':
      _blur(j, _p(j, 'radius', 4).round().clamp(1, 64));
    case 'sharpen':
      _sharpen(j, _p(j, 'amount', 0.5));
    case 'vignette':
      _vignette(j, _p(j, 'amount', 0.6));
    case 'chromatic':
      _chromatic(j, _p(j, 'shift', 3).round().clamp(1, 24));
    case 'bloom':
      _bloom(j, _p(j, 'amount', 0.5));
    case 'gradient_map':
      _gradientMap(j);
    case 'levels':
      _levels(j);
    case 'tone_curve':
      // Three-point tone curve (shadows / midtones / highlights). Each weight
      // peaks at its tonal zone so the bands stay independent like an
      // ibis-style tone curve with three draggable points.
      final shadows = _p(j, 'shadows', 0).clamp(-1.0, 1.0);
      final mids = _p(j, 'midtones', 0).clamp(-1.0, 1.0);
      final highs = _p(j, 'highlights', 0).clamp(-1.0, 1.0);
      final lut = Uint8List(256);
      for (var v = 0; v < 256; v++) {
        final t = v / 255.0;
        final ws = (1 - t) * (1 - t);
        final wh = t * t;
        final wm = 1 - ws - wh;
        final o = t + shadows * 0.25 * ws + mids * 0.25 * wm + highs * 0.25 * wh;
        lut[v] = (o.clamp(0.0, 1.0) * 255).round();
      }
      for (var i = 0; i < n; i += 4) {
        if (px[i + 3] == 0) continue;
        px[i] = lut[px[i]];
        px[i + 1] = lut[px[i + 1]];
        px[i + 2] = lut[px[i + 2]];
      }
    case 'color_balance':
      _colorBalance(j);
    case 'temperature':
      final t = _p(j, 'value', 0) * 60;
      for (var i = 0; i < n; i += 4) {
        if (px[i + 3] == 0) continue;
        px[i] = (px[i] + t).round().clamp(0, 255);
        px[i + 2] = (px[i + 2] - t).round().clamp(0, 255);
      }
    case 'gaussian_blur':
      _gaussianBlur(j, _p(j, 'radius', 3).clamp(0.5, 32).toDouble());
    case 'motion_blur':
      _motionBlur(j, _p(j, 'length', 12).round().clamp(1, 64),
          _p(j, 'angle', 0));
    case 'radial_blur':
      _radialBlur(j, _p(j, 'amount', 0.3).clamp(0, 1).toDouble());
    case 'unsharp_mask':
      _unsharpMask(j, _p(j, 'radius', 2).clamp(0.5, 16).toDouble(),
          _p(j, 'amount', 1).clamp(0, 4).toDouble());
    case 'emboss':
      _emboss(j, _p(j, 'strength', 1).clamp(0.1, 4).toDouble());
    case 'edge_detect':
      _edgeDetect(j, _p(j, 'strength', 1).clamp(0.1, 6).toDouble());
    case 'soft_glow':
      _softGlow(j, _p(j, 'radius', 8).clamp(1, 32).toDouble(),
          _p(j, 'amount', 0.5).clamp(0, 1).toDouble());
    case 'halftone':
      _halftone(j, _p(j, 'cell', 6).round().clamp(3, 16));
    case 'pixel_grid':
      _pixelGrid(j, _p(j, 'size', 8).round().clamp(2, 48),
          _p(j, 'line', 0.35).clamp(0, 1).toDouble());
    case 'oil_paint':
      _kuwahara(j, _p(j, 'radius', 3).round().clamp(1, 5));
    case 'watercolor':
      _watercolor(j, _p(j, 'radius', 2).clamp(0.5, 6).toDouble());
    case 'lineart':
      _lineart(j, _p(j, 'threshold', 32).clamp(0, 200).toDouble());
    case 'remove_white':
      _removeWhite(j, _p(j, 'tolerance', 0).clamp(0, 0.9).toDouble());
    case 'channel_shift':
      _channelShift(j, _p(j, 'dx', 4).round().clamp(-32, 32),
          _p(j, 'dy', 0).round().clamp(-32, 32));
    case 'solarize':
      _solarize(j, _p(j, 'threshold', 128).clamp(0, 255).toDouble());
    case 'auto_levels':
      _autoLevels(j);
    case 'cartoon':
      _cartoon(j, _p(j, 'levels', 6).round().clamp(2, 12),
          _p(j, 'edge', 0.8).clamp(0, 1).toDouble());
    case 'crosshatch':
      _crosshatch(j, _p(j, 'spacing', 6).round().clamp(3, 16));
    case 'dither':
      _dither(j, _p(j, 'levels', 2).round().clamp(2, 8));
  }
  return px;
}

void _mosaic(FilterJob j, int size) {
  final w = j.width, h = j.height, px = j.bytes;
  for (var by = 0; by < h; by += size) {
    for (var bx = 0; bx < w; bx += size) {
      var pr = 0, pg = 0, pb = 0, sumA = 0, c = 0;
      for (var y = by; y < math.min(by + size, h); y++) {
        for (var x = bx; x < math.min(bx + size, w); x++) {
          final i = (y * w + x) * 4;
          final a = px[i + 3];
          pr += px[i] * a;
          pg += px[i + 1] * a;
          pb += px[i + 2] * a;
          sumA += a;
          c++;
        }
      }
      final avgA = sumA ~/ c;
      final outR = sumA > 0 ? (pr / sumA).round().clamp(0, 255) : 0;
      final outG = sumA > 0 ? (pg / sumA).round().clamp(0, 255) : 0;
      final outB = sumA > 0 ? (pb / sumA).round().clamp(0, 255) : 0;
      for (var y = by; y < math.min(by + size, h); y++) {
        for (var x = bx; x < math.min(bx + size, w); x++) {
          final i = (y * w + x) * 4;
          px[i] = outR;
          px[i + 1] = outG;
          px[i + 2] = outB;
          px[i + 3] = avgA;
        }
      }
    }
  }
}

void _blur(FilterJob j, int radius) {
  final w = j.width, h = j.height;
  final n = j.bytes.length;
  final src = Uint8List(n);
  // Operate in premultiplied space to eliminate dark fringe halos around transparent borders
  for (var i = 0; i < n; i += 4) {
    final a = j.bytes[i + 3];
    if (a == 255) {
      src[i] = j.bytes[i];
      src[i + 1] = j.bytes[i + 1];
      src[i + 2] = j.bytes[i + 2];
    } else if (a == 0) {
      src[i] = 0;
      src[i + 1] = 0;
      src[i + 2] = 0;
    } else {
      src[i] = (j.bytes[i] * a + 127) ~/ 255;
      src[i + 1] = (j.bytes[i + 1] * a + 127) ~/ 255;
      src[i + 2] = (j.bytes[i + 2] * a + 127) ~/ 255;
    }
    src[i + 3] = a;
  }
  final tmp = Uint8List(n);
  for (var pass = 0; pass < 3; pass++) {
    _boxH(src, tmp, w, h, radius);
    _boxV(tmp, src, w, h, radius);
  }
  for (var i = 0; i < n; i += 4) {
    final a = src[i + 3];
    j.bytes[i + 3] = a;
    if (a == 0) {
      j.bytes[i] = 0;
      j.bytes[i + 1] = 0;
      j.bytes[i + 2] = 0;
    } else if (a == 255) {
      j.bytes[i] = src[i];
      j.bytes[i + 1] = src[i + 1];
      j.bytes[i + 2] = src[i + 2];
    } else {
      j.bytes[i] = ((src[i] * 255 + (a >> 1)) ~/ a).clamp(0, 255);
      j.bytes[i + 1] = ((src[i + 1] * 255 + (a >> 1)) ~/ a).clamp(0, 255);
      j.bytes[i + 2] = ((src[i + 2] * 255 + (a >> 1)) ~/ a).clamp(0, 255);
    }
  }
}

void _boxH(Uint8List src, Uint8List dst, int w, int h, int r) {
  for (var y = 0; y < h; y++) {
    var s0 = 0, s1 = 0, s2 = 0, s3 = 0;
    int at(int x) => (y * w + x.clamp(0, w - 1)) * 4;
    for (var t = -r; t <= r; t++) {
      final i = at(t);
      s0 += src[i]; s1 += src[i + 1]; s2 += src[i + 2]; s3 += src[i + 3];
    }
    final div = 2 * r + 1;
    for (var x = 0; x < w; x++) {
      final o = (y * w + x) * 4;
      dst[o] = s0 ~/ div; dst[o + 1] = s1 ~/ div;
      dst[o + 2] = s2 ~/ div; dst[o + 3] = s3 ~/ div;
      final ia = at(x + r + 1), rem = at(x - r);
      s0 += src[ia] - src[rem];
      s1 += src[ia + 1] - src[rem + 1];
      s2 += src[ia + 2] - src[rem + 2];
      s3 += src[ia + 3] - src[rem + 3];
    }
  }
}

void _boxV(Uint8List src, Uint8List dst, int w, int h, int r) {
  for (var x = 0; x < w; x++) {
    var s0 = 0, s1 = 0, s2 = 0, s3 = 0;
    int at(int y) => (y.clamp(0, h - 1) * w + x) * 4;
    for (var t = -r; t <= r; t++) {
      final i = at(t);
      s0 += src[i]; s1 += src[i + 1]; s2 += src[i + 2]; s3 += src[i + 3];
    }
    final div = 2 * r + 1;
    for (var y = 0; y < h; y++) {
      final o = (y * w + x) * 4;
      dst[o] = s0 ~/ div; dst[o + 1] = s1 ~/ div;
      dst[o + 2] = s2 ~/ div; dst[o + 3] = s3 ~/ div;
      final ia = at(y + r + 1), rem = at(y - r);
      s0 += src[ia] - src[rem];
      s1 += src[ia + 1] - src[rem + 1];
      s2 += src[ia + 2] - src[rem + 2];
      s3 += src[ia + 3] - src[rem + 3];
    }
  }
}

void _sharpen(FilterJob j, double amount) {
  if (amount == 0) return;
  final w = j.width, h = j.height, px = j.bytes;
  final src = Uint8List.fromList(px);
  for (var y = 1; y < h - 1; y++) {
    for (var x = 1; x < w - 1; x++) {
      final i = (y * w + x) * 4;
      final a = src[i + 3];
      if (a == 0) continue;
      final iL = i - 4, iR = i + 4, iT = i - w * 4, iB = i + w * 4;
      final aL = src[iL + 3], aR = src[iR + 3], aT = src[iT + 3], aB = src[iB + 3];
      final sumA = aL + aR + aT + aB;
      if (sumA == 0) continue;
      for (var c = 0; c < 3; c++) {
        final sumC = src[iL + c] * aL + src[iR + c] * aR + src[iT + c] * aT + src[iB + c] * aB;
        final avg = sumC / sumA;
        final diff = src[i + c] - avg;
        px[i + c] = (src[i + c] + diff * 4 * amount).round().clamp(0, 255);
      }
    }
  }
}

void _vignette(FilterJob j, double amount) {
  final w = j.width, h = j.height, px = j.bytes;
  final cx = w / 2, cy = h / 2;
  final maxD = math.sqrt(cx * cx + cy * cy);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final d = math.sqrt((x - cx) * (x - cx) + (y - cy) * (y - cy)) / maxD;
      final f = 1 - amount * _smooth01((d - 0.45) / 0.55);
      final i = (y * w + x) * 4;
      for (var c = 0; c < 3; c++) {
        px[i + c] = (px[i + c] * f).round();
      }
    }
  }
}

double _smooth01(double t) {
  final c = t.clamp(0.0, 1.0);
  return c * c * (3 - 2 * c);
}

void _chromatic(FilterJob j, int shift) {
  final w = j.width, h = j.height, px = j.bytes;
  final src = Uint8List.fromList(px);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final i = (y * w + x) * 4;
      final xr = (x - shift).clamp(0, w - 1);
      final xb = (x + shift).clamp(0, w - 1);
      px[i] = src[(y * w + xr) * 4];
      px[i + 2] = src[(y * w + xb) * 4 + 2];
    }
  }
}

void _bloom(FilterJob j, double amount) {
  final w = j.width, h = j.height, px = j.bytes;
  final bright = Uint8List(px.length);
  for (var i = 0; i < px.length; i += 4) {
    final a = px[i + 3] / 255.0;
    final l = (0.3 * px[i] + 0.59 * px[i + 1] + 0.11 * px[i + 2]) * a;
    final t = _smooth01((l - 160) / 95);
    bright[i] = (px[i] * t * a).round().clamp(0, 255);
    bright[i + 1] = (px[i + 1] * t * a).round().clamp(0, 255);
    bright[i + 2] = (px[i + 2] * t * a).round().clamp(0, 255);
    bright[i + 3] = (px[i + 3] * t).round().clamp(0, 255);
  }
  final tmp = Uint8List(px.length);
  for (var pass = 0; pass < 3; pass++) {
    _boxH(bright, tmp, w, h, 8);
    _boxV(tmp, bright, w, h, 8);
  }
  for (var i = 0; i < px.length; i += 4) {
    final a = px[i + 3] / 255.0;
    final pr = px[i] * a;
    final pg = px[i + 1] * a;
    final pb = px[i + 2] * a;
    final outR = pr + bright[i] * amount;
    final outG = pg + bright[i + 1] * amount;
    final outB = pb + bright[i + 2] * amount;
    final outA = (px[i + 3] + bright[i + 3] * amount).clamp(0.0, 255.0);
    final finalA = outA.round().clamp(0, 255);
    px[i + 3] = finalA;
    if (finalA > 0) {
      px[i] = (outR * 255.0 / outA).round().clamp(0, 255);
      px[i + 1] = (outG * 255.0 / outA).round().clamp(0, 255);
      px[i + 2] = (outB * 255.0 / outA).round().clamp(0, 255);
    } else {
      px[i] = 0;
      px[i + 1] = 0;
      px[i + 2] = 0;
    }
  }
}

void _gradientMap(FilterJob j) {
  final c1 = _p(j, 'color1', 0xFF2B1B3D).round();
  final c2 = _p(j, 'color2', 0xFFF6C9D4).round();
  final r1 = (c1 >> 16) & 255, g1 = (c1 >> 8) & 255, b1 = c1 & 255;
  final r2 = (c2 >> 16) & 255, g2 = (c2 >> 8) & 255, b2 = c2 & 255;
  final px = j.bytes;
  for (var i = 0; i < px.length; i += 4) {
    if (px[i + 3] == 0) continue;
    final t = (0.3 * px[i] + 0.59 * px[i + 1] + 0.11 * px[i + 2]) / 255;
    px[i] = (r1 + (r2 - r1) * t).round();
    px[i + 1] = (g1 + (g2 - g1) * t).round();
    px[i + 2] = (b1 + (b2 - b1) * t).round();
  }
}

void _levels(FilterJob j) {
  final inB = _p(j, 'black', 0);
  final inW = _p(j, 'white', 255);
  final gamma = _p(j, 'gamma', 1);
  final lut = Uint8List(256);
  final span = inW - inB;
  if (span.abs() < 1) {
    for (var v = 0; v < 256; v++) {
      lut[v] = v >= inB ? 255 : 0;
    }
  } else {
    final invGamma = (gamma > 0) ? (1.0 / gamma) : 1.0;
    for (var v = 0; v < 256; v++) {
      var t = ((v - inB) / span).clamp(0.0, 1.0);
      if (invGamma != 1.0) {
        t = math.pow(t, invGamma).toDouble();
      }
      lut[v] = (t * 255).round().clamp(0, 255);
    }
  }
  final px = j.bytes;
  for (var i = 0; i < px.length; i += 4) {
    if (px[i + 3] == 0) continue;
    px[i] = lut[px[i]];
    px[i + 1] = lut[px[i + 1]];
    px[i + 2] = lut[px[i + 2]];
  }
}

void _colorBalance(FilterJob j) {
  final r = _p(j, 'r', 0) * 255;
  final g = _p(j, 'g', 0) * 255;
  final b = _p(j, 'b', 0) * 255;
  final px = j.bytes;
  for (var i = 0; i < px.length; i += 4) {
    if (px[i + 3] == 0) continue;
    px[i] = (px[i] + r).round().clamp(0, 255);
    px[i + 1] = (px[i + 1] + g).round().clamp(0, 255);
    px[i + 2] = (px[i + 2] + b).round().clamp(0, 255);
  }
}

double _c01(double v) => v < 0.0 ? 0.0 : (v > 1.0 ? 1.0 : v);

int _cl(int v, int max) => v < 0 ? 0 : (v > max ? max : v);

Float32List _toFloat(Uint8List px) {
  final f = Float32List(px.length);
  for (var i = 0; i < px.length; i++) {
    f[i] = px[i].toDouble();
  }
  return f;
}

/// Writes float RGBA back into [px], clamped. Alpha is left alone unless
/// [withAlpha] is set.
void _fromFloat(Float32List f, Uint8List px, {bool withAlpha = false}) {
  for (var i = 0; i < px.length; i++) {
    if (!withAlpha && (i & 3) == 3) continue;
    px[i] = f[i].round().clamp(0, 255);
  }
}

/// Rec.601-ish luminance plane, one value per pixel.
Float32List _lumF(Uint8List px) {
  final n = px.length >> 2;
  final l = Float32List(n);
  for (var p = 0; p < n; p++) {
    final i = p * 4;
    l[p] = 0.3 * px[i] + 0.59 * px[i + 1] + 0.11 * px[i + 2];
  }
  return l;
}

/// Sobel gradient magnitude of a luminance plane, normalised so a full
/// black-to-white step gives about 255.
Float32List _sobelMag(Float32List lum, int w, int h) {
  final m = Float32List(w * h);
  for (var y = 0; y < h; y++) {
    final top = _cl(y - 1, h - 1) * w;
    final mid = y * w;
    final bot = _cl(y + 1, h - 1) * w;
    for (var x = 0; x < w; x++) {
      final l = _cl(x - 1, w - 1), r = _cl(x + 1, w - 1);
      final gx = (lum[top + r] + 2 * lum[mid + r] + lum[bot + r]) -
          (lum[top + l] + 2 * lum[mid + l] + lum[bot + l]);
      final gy = (lum[bot + l] + 2 * lum[bot + x] + lum[bot + r]) -
          (lum[top + l] + 2 * lum[top + x] + lum[top + r]);
      m[mid + x] = math.sqrt(gx * gx + gy * gy) / 4;
    }
  }
  return m;
}

/// Box radii whose three successive passes approximate a Gaussian of [sigma]
/// (Kovesi's method). Each pass is O(n) regardless of radius.
List<int> _boxRadii(double sigma) {
  const passes = 3;
  final wIdeal = math.sqrt(12 * sigma * sigma / passes + 1);
  var wl = wIdeal.floor();
  if (wl.isEven) wl--;
  final wu = wl + 2;
  final m = ((12 * sigma * sigma - passes * wl * wl - 4 * passes * wl -
              3 * passes) /
          (-4 * wl - 4))
      .round();
  return [
    for (var i = 0; i < passes; i++) ((i < m ? wl : wu) - 1) ~/ 2,
  ];
}

/// One running-sum box pass over RGBA float data, horizontal or vertical,
/// with clamped edges.
void _boxBlurF(Float32List src, Float32List dst, int w, int h, int r,
    bool horizontal) {
  final len = horizontal ? w : h;
  final lines = horizontal ? h : w;
  final stride = horizontal ? 4 : w * 4;
  final div = 1 / (2 * r + 1);
  for (var l = 0; l < lines; l++) {
    final base = horizontal ? l * w * 4 : l * 4;
    for (var c = 0; c < 4; c++) {
      var acc = 0.0;
      for (var t = -r; t <= r; t++) {
        acc += src[base + _cl(t, len - 1) * stride + c];
      }
      for (var p = 0; p < len; p++) {
        dst[base + p * stride + c] = acc * div;
        final add = _cl(p + r + 1, len - 1);
        final rem = _cl(p - r, len - 1);
        acc += src[base + add * stride + c] - src[base + rem * stride + c];
      }
    }
  }
}

/// Gaussian blur of [sigma] done in place on RGBA float [buf].
void _gaussApprox(Float32List buf, int w, int h, double sigma) {
  final tmp = Float32List(buf.length);
  for (final r in _boxRadii(sigma)) {
    _boxBlurF(buf, tmp, w, h, r, true);
    _boxBlurF(tmp, buf, w, h, r, false);
  }
}

void _gaussianBlur(FilterJob j, double sigma) {
  final f = _toFloat(j.bytes);
  _gaussApprox(f, j.width, j.height, sigma);
  _fromFloat(f, j.bytes, withAlpha: true);
}

void _unsharpMask(FilterJob j, double sigma, double amount) {
  final orig = _toFloat(j.bytes);
  final blur = Float32List.fromList(orig);
  _gaussApprox(blur, j.width, j.height, sigma);
  final out = Float32List(orig.length);
  for (var i = 0; i < orig.length; i++) {
    out[i] = orig[i] + (orig[i] - blur[i]) * amount;
  }
  _fromFloat(out, j.bytes);
}

void _motionBlur(FilterJob j, int len, double angleDeg) {
  final w = j.width, h = j.height, px = j.bytes;
  final src = Uint8List.fromList(px);
  final a = angleDeg * math.pi / 180;
  final dx = math.cos(a), dy = math.sin(a);
  final steps = math.max(2, len);
  final half = len / 2;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      var r = 0, g = 0, b = 0;
      for (var k = 0; k < steps; k++) {
        final t = -half + len * k / (steps - 1);
        final sx = _cl((x + t * dx).round(), w - 1);
        final sy = _cl((y + t * dy).round(), h - 1);
        final s = (sy * w + sx) * 4;
        r += src[s];
        g += src[s + 1];
        b += src[s + 2];
      }
      final o = (y * w + x) * 4;
      px[o] = r ~/ steps;
      px[o + 1] = g ~/ steps;
      px[o + 2] = b ~/ steps;
    }
  }
}

void _radialBlur(FilterJob j, double amount) {
  final w = j.width, h = j.height, px = j.bytes;
  final src = Uint8List.fromList(px);
  final cx = w / 2, cy = h / 2;
  const samples = 16;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      var r = 0, g = 0, b = 0;
      for (var k = 0; k < samples; k++) {
        final f = amount * k / (samples - 1);
        final sx = _cl((x + (cx - x) * f).round(), w - 1);
        final sy = _cl((y + (cy - y) * f).round(), h - 1);
        final s = (sy * w + sx) * 4;
        r += src[s];
        g += src[s + 1];
        b += src[s + 2];
      }
      final o = (y * w + x) * 4;
      px[o] = r ~/ samples;
      px[o + 1] = g ~/ samples;
      px[o + 2] = b ~/ samples;
    }
  }
}

void _emboss(FilterJob j, double strength) {
  final w = j.width, h = j.height, px = j.bytes;
  final lum = _lumF(px);
  // Zero-sum diagonal relief kernel, so flat areas land on mid-grey (128).
  const k = <double>[-1, -1, 0, -1, 0, 1, 0, 1, 1];
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      var s = 0.0;
      var q = 0;
      for (var dy = -1; dy <= 1; dy++) {
        final row = _cl(y + dy, h - 1) * w;
        for (var dx = -1; dx <= 1; dx++) {
          s += k[q++] * lum[row + _cl(x + dx, w - 1)];
        }
      }
      final v = (s * strength + 128).round().clamp(0, 255);
      final o = (y * w + x) * 4;
      px[o] = v;
      px[o + 1] = v;
      px[o + 2] = v;
    }
  }
}

void _edgeDetect(FilterJob j, double strength) {
  final px = j.bytes;
  final mag = _sobelMag(_lumF(px), j.width, j.height);
  for (var p = 0; p < mag.length; p++) {
    final v = (mag[p] * strength).round().clamp(0, 255);
    final o = p * 4;
    px[o] = v;
    px[o + 1] = v;
    px[o + 2] = v;
  }
}

void _softGlow(FilterJob j, double sigma, double amount) {
  final orig = _toFloat(j.bytes);
  final glow = Float32List.fromList(orig);
  _gaussApprox(glow, j.width, j.height, sigma);
  final out = Float32List(orig.length);
  for (var i = 0; i < orig.length; i++) {
    final a = orig[i] / 255;
    final b = _c01(glow[i] / 255 * amount);
    out[i] = (1 - (1 - a) * (1 - b)) * 255;
  }
  _fromFloat(out, j.bytes);
}

/// Grayscale halftone: one black dot per cell, dot area proportional to
/// the cell's darkness.
void _halftone(FilterJob j, int cell) {
  final w = j.width, h = j.height, px = j.bytes;
  final lum = _lumF(px);
  final out = Float32List(w * h)..fillRange(0, w * h, 255);
  for (var by = 0; by < h; by += cell) {
    for (var bx = 0; bx < w; bx += cell) {
      final x1 = math.min(bx + cell, w), y1 = math.min(by + cell, h);
      var sum = 0.0;
      var n = 0;
      for (var y = by; y < y1; y++) {
        for (var x = bx; x < x1; x++) {
          sum += lum[y * w + x];
          n++;
        }
      }
      final dark = 1 - sum / n / 255;
      // Radius grows with sqrt(darkness) so dot area is proportional to
      // darkness, and a fully dark cell still reaches its corners.
      final radius = cell * math.sqrt(dark) / math.sqrt(2);
      final cx = bx + (cell - 1) / 2, cy = by + (cell - 1) / 2;
      for (var y = by; y < y1; y++) {
        for (var x = bx; x < x1; x++) {
          final d = math.sqrt((x - cx) * (x - cx) + (y - cy) * (y - cy));
          final cover = radius <= 0 ? 0.0 : _c01(radius - d + 0.5);
          out[y * w + x] = 255 * (1 - cover);
        }
      }
    }
  }
  for (var p = 0; p < w * h; p++) {
    final v = out[p].round();
    final o = p * 4;
    px[o] = v;
    px[o + 1] = v;
    px[o + 2] = v;
  }
}

/// Mosaic blocks with a darkened grid line along each block's top and left.
void _pixelGrid(FilterJob j, int size, double line) {
  _mosaic(j, size);
  final w = j.width, h = j.height, px = j.bytes;
  final keep = 1 - line;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      if (x % size != 0 && y % size != 0) continue;
      final o = (y * w + x) * 4;
      for (var c = 0; c < 3; c++) {
        px[o + c] = (px[o + c] * keep).round();
      }
    }
  }
}

/// Kuwahara filter: for each pixel pick the quadrant window with the lowest
/// luminance variance and take its mean colour. Gives an oil-paint look.
void _kuwahara(FilterJob j, int r) {
  final w = j.width, h = j.height, px = j.bytes;
  final src = Uint8List.fromList(px);
  final lum = _lumF(src);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      var bestVar = double.infinity;
      var br = 0.0, bg = 0.0, bb = 0.0;
      for (var q = 0; q < 4; q++) {
        final x0 = (q & 1) == 0 ? x - r : x;
        final y0 = (q & 2) == 0 ? y - r : y;
        var n = 0;
        var sl = 0.0, sl2 = 0.0, sr = 0.0, sg = 0.0, sb = 0.0;
        for (var yy = y0; yy <= y0 + r; yy++) {
          final row = _cl(yy, h - 1) * w;
          for (var xx = x0; xx <= x0 + r; xx++) {
            final p = row + _cl(xx, w - 1);
            final l = lum[p];
            sl += l;
            sl2 += l * l;
            final i = p * 4;
            sr += src[i];
            sg += src[i + 1];
            sb += src[i + 2];
            n++;
          }
        }
        final mean = sl / n;
        final variance = sl2 / n - mean * mean;
        if (variance < bestVar) {
          bestVar = variance;
          br = sr / n;
          bg = sg / n;
          bb = sb / n;
        }
      }
      final o = (y * w + x) * 4;
      px[o] = br.round();
      px[o + 1] = bg.round();
      px[o + 2] = bb.round();
    }
  }
}

/// Simplified watercolour: soft smoothing, a little posterisation, paper
/// grain, and darkened edges.
void _watercolor(FilterJob j, double sigma) {
  final w = j.width, h = j.height, px = j.bytes;
  final mags = _sobelMag(_lumF(px), w, h);
  final f = _toFloat(px);
  _gaussApprox(f, w, h, sigma);
  final rnd = math.Random(7);
  const levels = 10;
  final step = 255 / (levels - 1);
  for (var p = 0; p < w * h; p++) {
    final grain = 0.94 + 0.06 * rnd.nextDouble();
    final ink = _smooth01((mags[p] - 40) / 60);
    final shade = grain * (1 - 0.35 * ink);
    for (var c = 0; c < 3; c++) {
      final i = p * 4 + c;
      final q = (f[i] / step).round() * step;
      final v = (f[i] * 0.6 + q * 0.4) * shade;
      px[i] = v.round().clamp(0, 255);
    }
  }
}

/// Dark ink strokes on white paper, drawn where the Sobel gradient is strong.
void _lineart(FilterJob j, double threshold) {
  final px = j.bytes;
  final mags = _sobelMag(_lumF(px), j.width, j.height);
  for (var p = 0; p < mags.length; p++) {
    final ink = _smooth01((mags[p] - threshold) / 32);
    final v = (255 * (1 - ink)).round();
    final o = p * 4;
    px[o] = v;
    px[o + 1] = v;
    px[o + 2] = v;
  }
}

/// Colour-to-alpha against white: converts whiteness into transparency and
/// un-blends the remaining colour (GIMP-style), so a white background drops
/// out while greys become translucent black.
void _removeWhite(FilterJob j, double tol) {
  final px = j.bytes;
  for (var i = 0; i < px.length; i += 4) {
    final r = px[i], g = px[i + 1], b = px[i + 2];
    final a = (255 - math.min(r, math.min(g, b))) / 255;
    if (a <= 0) {
      px[i + 3] = 0;
      continue;
    }
    final keep = _c01((a - tol) / (1 - tol));
    if (keep <= 0) {
      px[i + 3] = 0;
      continue;
    }
    for (var c = 0; c < 3; c++) {
      px[i + c] = ((px[i + c] - 255) / a + 255).round().clamp(0, 255);
    }
    px[i + 3] = (px[i + 3] * keep).round();
  }
}

/// Red moves by (+dx, +dy), blue by (-dx, -dy), green stays put.
void _channelShift(FilterJob j, int dx, int dy) {
  final w = j.width, h = j.height, px = j.bytes;
  final src = Uint8List.fromList(px);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final o = (y * w + x) * 4;
      final rx = _cl(x - dx, w - 1), ry = _cl(y - dy, h - 1);
      px[o] = src[(ry * w + rx) * 4];
      final bx = _cl(x + dx, w - 1), by = _cl(y + dy, h - 1);
      px[o + 2] = src[(by * w + bx) * 4 + 2];
    }
  }
}

void _solarize(FilterJob j, double t) {
  final px = j.bytes;
  for (var i = 0; i < px.length; i += 4) {
    for (var c = 0; c < 3; c++) {
      if (px[i + c] >= t) px[i + c] = 255 - px[i + c];
    }
  }
}

/// Per-channel stretch between the 0.5th and 99.5th percentiles.
void _autoLevels(FilterJob j) {
  final px = j.bytes;
  final n = px.length >> 2;
  if (n == 0) return;
  final clipCount = n * 0.005;
  for (var c = 0; c < 3; c++) {
    final hist = List<int>.filled(256, 0);
    for (var p = 0; p < n; p++) {
      hist[px[p * 4 + c]]++;
    }
    var lo = 0, hi = 255, acc = 0;
    for (var v = 0; v < 256; v++) {
      acc += hist[v];
      if (acc > clipCount) {
        lo = v;
        break;
      }
    }
    acc = 0;
    for (var v = 255; v >= 0; v--) {
      acc += hist[v];
      if (acc > clipCount) {
        hi = v;
        break;
      }
    }
    if (hi <= lo) continue;
    final scale = 255 / (hi - lo);
    final lut = Uint8List(256);
    for (var v = 0; v < 256; v++) {
      lut[v] = ((v - lo) * scale).round().clamp(0, 255);
    }
    for (var p = 0; p < n; p++) {
      px[p * 4 + c] = lut[px[p * 4 + c]];
    }
  }
}

/// Cartoon: smoothed colours, posterised to a few levels, with dark outlines
/// along strong edges of the smoothed image.
void _cartoon(FilterJob j, int levels, double edge) {
  final w = j.width, h = j.height, px = j.bytes;
  final f = _toFloat(px);
  _gaussApprox(f, w, h, 1.5);
  final sl = Float32List(w * h);
  for (var p = 0; p < w * h; p++) {
    final i = p * 4;
    sl[p] = 0.3 * f[i] + 0.59 * f[i + 1] + 0.11 * f[i + 2];
  }
  final mags = _sobelMag(sl, w, h);
  final step = 255 / (levels - 1);
  for (var p = 0; p < w * h; p++) {
    final shade = 1 - _smooth01((mags[p] - 48) / 40) * edge;
    for (var c = 0; c < 3; c++) {
      final i = p * 4 + c;
      final q = (f[i] / step).round() * step;
      px[i] = (q * shade).round().clamp(0, 255);
    }
  }
}

/// Paper-white background with ink hatching: more diagonal and then
/// orthogonal line layers are added as the area gets darker.
void _crosshatch(FilterJob j, int s) {
  final w = j.width, h = j.height, px = j.bytes;
  final lum = _lumF(px);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final d = 1 - lum[y * w + x] / 255;
      final ink = (d > 0.15 && (x + y) % s == 0) ||
          (d > 0.35 && (x - y) % s == 0) ||
          (d > 0.6 && x % s == 0) ||
          (d > 0.8 && y % s == 0);
      final v = ink ? 24 : 255;
      final o = (y * w + x) * 4;
      px[o] = v;
      px[o + 1] = v;
      px[o + 2] = v;
    }
  }
}

/// Ordered (4x4 Bayer) dither of luminance to [levels] grey steps.
void _dither(FilterJob j, int levels) {
  const bayer = <int>[0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5];
  final w = j.width, h = j.height, px = j.bytes;
  final lum = _lumF(px);
  final top = levels - 1;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final p = y * w + x;
      final t = (bayer[(y & 3) * 4 + (x & 3)] + 0.5) / 16;
      final q = (lum[p] / 255 * top + t).floor().clamp(0, top);
      final v = (q * 255 / top).round();
      final o = p * 4;
      px[o] = v;
      px[o + 1] = v;
      px[o + 2] = v;
    }
  }
}

const List<String> kFilterNames = [
  'brightness',
  'contrast',
  'saturation',
  'hue',
  'temperature',
  'color_balance',
  'levels',
  'tone_curve',
  'invert',
  'grayscale',
  'sepia',
  'gradient_map',
  'blur',
  'sharpen',
  'noise',
  'mosaic',
  'vignette',
  'chromatic',
  'bloom',
  'posterize',
  'threshold',
  'gaussian_blur',
  'motion_blur',
  'radial_blur',
  'unsharp_mask',
  'emboss',
  'edge_detect',
  'soft_glow',
  'halftone',
  'pixel_grid',
  'oil_paint',
  'watercolor',
  'lineart',
  'remove_white',
  'channel_shift',
  'solarize',
  'auto_levels',
  'cartoon',
  'crosshatch',
  'dither',
];