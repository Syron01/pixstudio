import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'dart:ui' show Rect;

import '../core/blend.dart';
import '../core/colorx.dart';
import '../core/raster.dart';
import '../core/stroke.dart';
import 'brush.dart';

class DabSprite {
  DabSprite(this.size, this.alpha);
  final int size;
  final Uint8List alpha;
  Future<ui.Image>? _image;

  Future<ui.Image> image() {
    return _image ??= () async {
      final px = Uint8List(size * size * 4);
      for (var i = 0; i < size * size; i++) {
        px[i * 4] = 255;
        px[i * 4 + 1] = 255;
        px[i * 4 + 2] = 255;
        px[i * 4 + 3] = alpha[i];
      }
      return decodeImageFromPixels(px, size, size, ui.PixelFormat.rgba8888);
    }();
  }
}

double _hash(int x, int y, int seed) {
  var h = x * 374761393 + y * 668265263 + seed * 144665;
  h = (h ^ (h >> 13)) * 1274126177;
  h = h ^ (h >> 16);
  return (h & 0xffff) / 0xffff;
}

double _valueNoise(double x, double y, int seed) {
  final xi = x.floor(), yi = y.floor();
  final xf = x - xi, yf = y - yi;
  final u = xf * xf * (3 - 2 * xf), v = yf * yf * (3 - 2 * yf);
  final a = _hash(xi, yi, seed), b = _hash(xi + 1, yi, seed);
  final c = _hash(xi, yi + 1, seed), d = _hash(xi + 1, yi + 1, seed);
  return a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v;
}

double _smooth(double t) {
  final c = t.clamp(0.0, 1.0);
  return c * c * (3 - 2 * c);
}

final Map<String, DabSprite> _spriteCache = {};

DabSprite getSprite(BrushDef b, double sizePx) {
  var n = sizePx.round().clamp(2, 512);
  if (n > 24) n = (n / 4).round() * 4;
  final key = '${b.id}:$n';
  final cached = _spriteCache[key];
  if (cached != null) return cached;
  final alpha = Uint8List(n * n);
  final rnd = math.Random(b.id.hashCode);
  final soft = 1.0 - b.hardness * 0.92;
  for (var y = 0; y < n; y++) {
    for (var x = 0; x < n; x++) {
      final u = (x + 0.5) / n * 2 - 1;
      final v = ((y + 0.5) / n * 2 - 1) * b.aspect;
      double a = 0;
      switch (b.tip) {
        case TipShape.round:
        case TipShape.flat:
        case TipShape.chisel:
        case TipShape.blade:
          final d = math.sqrt(u * u + v * v);
          a = _smooth((1 - d) / soft);
          if (b.tip == TipShape.chisel || b.tip == TipShape.blade) {
            a = _smooth((1 - d) / (soft * 0.5 + 0.08));
          }
        case TipShape.spray:
          final d = math.sqrt(u * u + v * v);
          final fall = _smooth((1 - d) / (soft + 0.3));
          a = rnd.nextDouble() < fall * 0.55 ? fall : 0;
        case TipShape.star:
          final d = math.sqrt(u * u + v * v);
          final cross = math.min(u.abs(), v.abs());
          a = _smooth((1 - d) / soft) * 0.55 +
              math.exp(-cross * 6) * _smooth(1 - d) * 0.8;
        case TipShape.noise:
          final d = math.sqrt(u * u + v * v);
          a = _smooth((1 - d) / (soft + 0.2)) *
              (0.35 + 0.65 * _valueNoise(u * b.textureScale, v * b.textureScale, 7));
      }
      if (b.texture > 0) {
        final g = 0.4 + 0.6 * _valueNoise(
            u * b.textureScale + 31, v * b.textureScale + 17, 13);
        a *= 1 - b.texture + b.texture * g;
      }
      if (b.edgeDarken > 0) {
        final d = math.sqrt(u * u + v * v);
        final ring = _smooth((d - 0.55) / 0.2) * _smooth((1.0 - d) / 0.15);
        a = (a + ring * b.edgeDarken * 0.7).clamp(0.0, 1.0);
      }
      alpha[y * n + x] = (a.clamp(0.0, 1.0) * 255).round();
    }
  }
  final sprite = DabSprite(n, alpha);
  if (_spriteCache.length > 500) {
    _spriteCache.remove(_spriteCache.keys.first);
  }
  _spriteCache[key] = sprite;
  return sprite;
}

class Dab {
  Dab(this.x, this.y, this.size, this.angle, this.opacity, this.r, this.g,
      this.b, this.sprite);
  final double x, y, size, angle, opacity;
  final int r, g, b;
  final DabSprite sprite;
}

List<Dab> generateDabs(
  List<StrokePoint> pts,
  BrushDef brush,
  double baseSize,
  double opacityMul,
  int color, {
  int seed = 1,
  double pressureGamma = 1,
  double fadeInPx = 0,
  double fadeOutPx = 0,
}) {
  if (pts.isEmpty) return const [];
  final rnd = math.Random(seed);
  final spacing = math.max(0.8, baseSize * brush.spacing);
  final sampled = resample(pts, spacing);
  // Arc length from the stroke start, used for the fade in / fade out taper.
  final cum = List<double>.filled(sampled.length, 0.0);
  for (var i = 1; i < sampled.length; i++) {
    final dx = sampled[i].x - sampled[i - 1].x;
    final dy = sampled[i].y - sampled[i - 1].y;
    cum[i] = cum[i - 1] + math.sqrt(dx * dx + dy * dy);
  }
  final total = sampled.isEmpty ? 0.0 : cum.last;
  final fading = total > 0 && (fadeInPx > 0 || fadeOutPx > 0);
  final cr = (color >> 16) & 255, cg = (color >> 8) & 255, cb = color & 255;
  final hsv = ColorX.rgbToHsv(cr, cg, cb);
  final dabs = <Dab>[];
  var prevAngle = brush.angle;
  for (var i = 0; i < sampled.length; i++) {
    final p = sampled[i];
    final pr = pressureCurve(p.pressure, pressureGamma);
    var size = baseSize;
    if (brush.pressureSize) {
      size *= brush.minSizeRatio + (1 - brush.minSizeRatio) * pr;
    }
    size *= 1 + (rnd.nextDouble() * 2 - 1) * brush.sizeJitter;
    size = math.max(1, size);
    var angle = brush.angle;
    if (brush.followDirection && i > 0) {
      final q = sampled[i - 1];
      angle = math.atan2(p.y - q.y, p.x - q.x) * 180 / math.pi;
      prevAngle = angle;
    } else if (brush.followDirection) {
      angle = prevAngle;
    }
    angle += (rnd.nextDouble() * 2 - 1) * brush.angleJitter;
    var x = p.x, y = p.y;
    if (brush.scatter > 0) {
      final d = brush.scatter * size;
      x += (rnd.nextDouble() * 2 - 1) * d;
      y += (rnd.nextDouble() * 2 - 1) * d;
    }
    var op = brush.opacity * opacityMul;
    if (brush.pressureOpacity) op *= 0.15 + 0.85 * pr;
    op *= 1 + (rnd.nextDouble() * 2 - 1) * brush.opacityJitter;
    var taper = 1.0;
    if (fading) {
      var f = 1.0;
      if (fadeInPx > 0) f = math.min(f, cum[i] / fadeInPx);
      if (fadeOutPx > 0) f = math.min(f, (total - cum[i]) / fadeOutPx);
      f = f.clamp(0.0, 1.0).toDouble();
      // Fade in/out: opacity goes to 0 at the ends, width tapers to 15%.
      op *= f;
      taper = 0.15 + 0.85 * f;
    }
    op = op.clamp(0.0, 1.0);
    final drawSize = math.max(1.0, size * taper);
    var r = cr, g = cg, b = cb;
    if (brush.colorJitter > 0) {
      final h = hsv[0] + (rnd.nextDouble() * 2 - 1) * brush.colorJitter;
      final rgb = ColorX.hsvToRgb(h, hsv[1], hsv[2]);
      r = rgb[0]; g = rgb[1]; b = rgb[2];
    }
    dabs.add(Dab(x, y, drawSize, angle, op, r, g, b, getSprite(brush, drawSize)));
  }
  return dabs;
}

/// Stamp dabs into [layer] (CPU). Returns the dirty rect.
Rect stampDabs(
  Raster layer,
  List<Dab> dabs,
  BrushDef brush, {
  Raster? mask,
  bool alphaLock = false,
}) {
  var minX = double.infinity, minY = double.infinity;
  var maxX = double.negativeInfinity, maxY = double.negativeInfinity;
  var carryR = 0.0, carryG = 0.0, carryB = 0.0, carryA = 0.0;
  for (final d in dabs) {
    final half = d.size / 2;
    final x0 = (d.x - half).floor(), x1 = (d.x + half).ceil();
    final y0 = (d.y - half).floor(), y1 = (d.y + half).ceil();
    minX = math.min(minX, x0.toDouble());
    minY = math.min(minY, y0.toDouble());
    maxX = math.max(maxX, x1.toDouble());
    maxY = math.max(maxY, y1.toDouble());
    final cos = math.cos(d.angle * math.pi / 180);
    final sin = math.sin(d.angle * math.pi / 180);
    final n = d.sprite.size;

    if (brush.blurAmount > 0) {
      _blurDab(layer, d, x0, y0, x1, y1, cos, sin, brush, mask);
      continue;
    }

    var sr = d.r.toDouble(), sg = d.g.toDouble(), sb = d.b.toDouble();
    if (brush.smudge > 0) {
      var sumR = 0.0, sumG = 0.0, sumB = 0.0, sumW = 0.0;
      for (var py = y0; py <= y1; py++) {
        for (var px = x0; px <= x1; px++) {
          if (!layer.inBounds(px, py)) continue;
          final w = _sampleAlpha(d, px, py, cos, sin, n);
          if (w == 0) continue;
          final i = layer.idx(px, py);
          final a = layer.bytes[i + 3] / 255;
          sumR += layer.bytes[i] * a * w;
          sumG += layer.bytes[i + 1] * a * w;
          sumB += layer.bytes[i + 2] * a * w;
          sumW += a * w;
        }
      }
      if (sumW > 0) {
        final pickR = sumR / sumW, pickG = sumG / sumW, pickB = sumB / sumW;
        if (carryA > 0) {
          sr = carryR + (pickR - carryR) * brush.smudge;
          sg = carryG + (pickG - carryG) * brush.smudge;
          sb = carryB + (pickB - carryB) * brush.smudge;
        } else {
          sr = pickR; sg = pickG; sb = pickB;
        }
        carryR = sr; carryG = sg; carryB = sb; carryA = 1;
      } else if (carryA == 0) {
        continue;
      } else {
        sr = carryR; sg = carryG; sb = carryB;
      }
    }

    for (var py = y0; py <= y1; py++) {
      for (var px = x0; px <= x1; px++) {
        if (!layer.inBounds(px, py)) continue;
        var w = _sampleAlpha(d, px, py, cos, sin, n);
        if (w == 0) continue;
        if (mask != null) {
          w *= mask.bytes[mask.idx(px, py) + 3] / 255;
          if (w == 0) continue;
        }
        final i = layer.idx(px, py);
        if (alphaLock) {
          w *= layer.bytes[i + 3] / 255;
          if (w == 0) continue;
        }
        final a = (w * d.opacity * 255).round();
        if (brush.erase) {
          layer.blendPixel(px, py, 0, 0, 0, a, erase: true);
        } else if (brush.blend == PixBlend.normal) {
          layer.blendPixel(px, py, sr.round(), sg.round(), sb.round(), a);
        } else {
          layer.blendPixelMode(
              px, py, sr.round(), sg.round(), sb.round(), a, brush.blend);
        }
      }
    }
  }
  if (minX == double.infinity) return Rect.zero;
  return Rect.fromLTRB(minX, minY, maxX, maxY);
}

double _sampleAlpha(Dab d, int px, int py, double cos, double sin, int n) {
  final dx = px + 0.5 - d.x, dy = py + 0.5 - d.y;
  final half = d.size / 2;
  final u = (dx * cos + dy * sin) / half;
  final v = (-dx * sin + dy * cos) / half;
  if (u < -1 || u > 1 || v < -1 || v > 1) return 0;
  final sx = ((u + 1) / 2 * (n - 1)).round();
  final sy = ((v + 1) / 2 * (n - 1)).round();
  return d.sprite.alpha[sy * n + sx] / 255;
}

void _blurDab(Raster layer, Dab d, int x0, int y0, int x1, int y1, double cos,
    double sin, BrushDef brush, Raster? mask) {
  final w = x1 - x0 + 1, h = y1 - y0 + 1;
  if (w <= 2 || h <= 2) return;
  final radius = math.max(1, (d.size * 0.12 * brush.blurAmount).round());
  final src = Uint8List(w * h * 4);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final lx = x0 + x, ly = y0 + y;
      if (!layer.inBounds(lx, ly)) continue;
      final i = layer.idx(lx, ly), o = (y * w + x) * 4;
      src[o] = layer.bytes[i];
      src[o + 1] = layer.bytes[i + 1];
      src[o + 2] = layer.bytes[i + 2];
      src[o + 3] = layer.bytes[i + 3];
    }
  }
  final tmp = Uint8List(w * h * 4);
  _boxPass(src, tmp, w, h, radius, true);
  _boxPass(tmp, src, w, h, radius, false);
  final n = d.sprite.size;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final lx = x0 + x, ly = y0 + y;
      if (!layer.inBounds(lx, ly)) continue;
      var wgt = _sampleAlpha(d, lx, ly, cos, sin, n) * d.opacity;
      if (mask != null) wgt *= mask.bytes[mask.idx(lx, ly) + 3] / 255;
      if (wgt <= 0) continue;
      final i = layer.idx(lx, ly), o = (y * w + x) * 4;
      for (var c = 0; c < 4; c++) {
        layer.bytes[i + c] = (src[o + c] * wgt +
                layer.bytes[i + c] * (1 - wgt))
            .round();
      }
    }
  }
}

void _boxPass(Uint8List src, Uint8List dst, int w, int h, int r, bool horiz) {
  final len = horiz ? w : h;
  final lines = horiz ? h : w;
  for (var line = 0; line < lines; line++) {
    var sum0 = 0, sum1 = 0, sum2 = 0, sum3 = 0;
    int at(int t) {
      final c = t.clamp(0, len - 1);
      return horiz ? (line * w + c) * 4 : (c * w + line) * 4;
    }

    for (var t = -r; t <= r; t++) {
      final i = at(t);
      sum0 += src[i]; sum1 += src[i + 1]; sum2 += src[i + 2]; sum3 += src[i + 3];
    }
    final div = 2 * r + 1;
    for (var t = 0; t < len; t++) {
      final o = at(t);
      dst[o] = sum0 ~/ div;
      dst[o + 1] = sum1 ~/ div;
      dst[o + 2] = sum2 ~/ div;
      dst[o + 3] = sum3 ~/ div;
      final ia = at(t + r + 1), rem = at(t - r);
      sum0 += src[ia] - src[rem];
      sum1 += src[ia + 1] - src[rem + 1];
      sum2 += src[ia + 2] - src[rem + 2];
      sum3 += src[ia + 3] - src[rem + 3];
    }
  }
}