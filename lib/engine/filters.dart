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
        px[i] = (px[i] + v).round().clamp(0, 255);
        px[i + 1] = (px[i + 1] + v).round().clamp(0, 255);
        px[i + 2] = (px[i + 2] + v).round().clamp(0, 255);
      }
    case 'contrast':
      final c = _p(j, 'value', 0);
      final f = (1 + c) / (1 - c.clamp(-0.99, 0.99));
      for (var i = 0; i < n; i += 4) {
        for (var k = 0; k < 3; k++) {
          px[i + k] = ((px[i + k] - 128) * f + 128).round().clamp(0, 255);
        }
      }
    case 'saturation':
      final s = 1 + _p(j, 'value', 0);
      for (var i = 0; i < n; i += 4) {
        final l = 0.3 * px[i] + 0.59 * px[i + 1] + 0.11 * px[i + 2];
        for (var k = 0; k < 3; k++) {
          px[i + k] = (l + (px[i + k] - l) * s).round().clamp(0, 255);
        }
      }
    case 'hue':
      final shift = _p(j, 'value', 0);
      for (var i = 0; i < n; i += 4) {
        final hsv = ColorX.rgbToHsv(px[i], px[i + 1], px[i + 2]);
        final rgb = ColorX.hsvToRgb(hsv[0] + shift, hsv[1], hsv[2]);
        px[i] = rgb[0]; px[i + 1] = rgb[1]; px[i + 2] = rgb[2];
      }
    case 'invert':
      for (var i = 0; i < n; i += 4) {
        px[i] = 255 - px[i];
        px[i + 1] = 255 - px[i + 1];
        px[i + 2] = 255 - px[i + 2];
      }
    case 'grayscale':
      for (var i = 0; i < n; i += 4) {
        final l = (0.3 * px[i] + 0.59 * px[i + 1] + 0.11 * px[i + 2]).round();
        px[i] = l; px[i + 1] = l; px[i + 2] = l;
      }
    case 'sepia':
      for (var i = 0; i < n; i += 4) {
        final r = px[i], g = px[i + 1], b = px[i + 2];
        px[i] = (0.393 * r + 0.769 * g + 0.189 * b).round().clamp(0, 255);
        px[i + 1] = (0.349 * r + 0.686 * g + 0.168 * b).round().clamp(0, 255);
        px[i + 2] = (0.272 * r + 0.534 * g + 0.131 * b).round().clamp(0, 255);
      }
    case 'posterize':
      final levels = _p(j, 'levels', 4).clamp(2, 16).round();
      final step = 255 / (levels - 1);
      for (var i = 0; i < n; i += 4) {
        for (var k = 0; k < 3; k++) {
          px[i + k] = ((px[i + k] / step).round() * step).round();
        }
      }
    case 'threshold':
      final t = _p(j, 'value', 128);
      for (var i = 0; i < n; i += 4) {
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
    case 'color_balance':
      _colorBalance(j);
    case 'temperature':
      final t = _p(j, 'value', 0) * 60;
      for (var i = 0; i < n; i += 4) {
        px[i] = (px[i] + t).round().clamp(0, 255);
        px[i + 2] = (px[i + 2] - t).round().clamp(0, 255);
      }
  }
  return px;
}

void _mosaic(FilterJob j, int size) {
  final w = j.width, h = j.height, px = j.bytes;
  for (var by = 0; by < h; by += size) {
    for (var bx = 0; bx < w; bx += size) {
      var r = 0, g = 0, b = 0, a = 0, c = 0;
      for (var y = by; y < math.min(by + size, h); y++) {
        for (var x = bx; x < math.min(bx + size, w); x++) {
          final i = (y * w + x) * 4;
          r += px[i]; g += px[i + 1]; b += px[i + 2]; a += px[i + 3]; c++;
        }
      }
      r ~/= c; g ~/= c; b ~/= c; a ~/= c;
      for (var y = by; y < math.min(by + size, h); y++) {
        for (var x = bx; x < math.min(bx + size, w); x++) {
          final i = (y * w + x) * 4;
          px[i] = r; px[i + 1] = g; px[i + 2] = b; px[i + 3] = a;
        }
      }
    }
  }
}

void _blur(FilterJob j, int radius) {
  final w = j.width, h = j.height;
  final src = Uint8List.fromList(j.bytes);
  final tmp = Uint8List(j.bytes.length);
  for (var pass = 0; pass < 3; pass++) {
    _boxH(src, tmp, w, h, radius);
    _boxV(tmp, src, w, h, radius);
  }
  j.bytes.setAll(0, src);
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
  final w = j.width, h = j.height, px = j.bytes;
  final src = Uint8List.fromList(px);
  for (var y = 1; y < h - 1; y++) {
    for (var x = 1; x < w - 1; x++) {
      final i = (y * w + x) * 4;
      for (var c = 0; c < 3; c++) {
        final center = src[i + c] * 5 -
            src[i - 4 + c] -
            src[i + 4 + c] -
            src[i - w * 4 + c] -
            src[i + w * 4 + c];
        px[i + c] = (src[i + c] + (center - src[i + c]) * amount)
            .round()
            .clamp(0, 255);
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
    final l = 0.3 * px[i] + 0.59 * px[i + 1] + 0.11 * px[i + 2];
    final t = _smooth01((l - 160) / 95);
    bright[i] = (px[i] * t).round();
    bright[i + 1] = (px[i + 1] * t).round();
    bright[i + 2] = (px[i + 2] * t).round();
    bright[i + 3] = 255;
  }
  final tmp = Uint8List(px.length);
  for (var pass = 0; pass < 3; pass++) {
    _boxH(bright, tmp, w, h, 8);
    _boxV(tmp, bright, w, h, 8);
  }
  for (var i = 0; i < px.length; i += 4) {
    for (var c = 0; c < 3; c++) {
      px[i + c] = (px[i + c] + bright[i + c] * amount).round().clamp(0, 255);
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
  for (var v = 0; v < 256; v++) {
    var t = ((v - inB) / (inW - inB)).clamp(0.0, 1.0);
    t = math.pow(t, 1 / gamma).toDouble();
    lut[v] = (t * 255).round();
  }
  final px = j.bytes;
  for (var i = 0; i < px.length; i += 4) {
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
    px[i] = (px[i] + r).round().clamp(0, 255);
    px[i + 1] = (px[i + 1] + g).round().clamp(0, 255);
    px[i + 2] = (px[i + 2] + b).round().clamp(0, 255);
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
];