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
  ui.Image? _cachedImage;
  Future<ui.Image>? _image;

  ui.Image? get syncImage => _cachedImage;

  Future<ui.Image> image() {
    if (_cachedImage != null) return Future.value(_cachedImage!);
    return _image ??= () async {
      final px = Uint8List(size * size * 4);
      for (var i = 0; i < size * size; i++) {
        px[i * 4] = 255;
        px[i * 4 + 1] = 255;
        px[i * 4 + 2] = 255;
        px[i * 4 + 3] = alpha[i];
      }
      final img = await decodeImageFromPixels(px, size, size, ui.PixelFormat.rgba8888);
      _cachedImage = img;
      return img;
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

/// Returns the high-resolution master sprite for [b].
/// Using a unified high-resolution master sprite guarantees 0ms latency,
/// eliminates texture recreation during pressure changes, and enables
/// hardware-instanced drawAtlas GPU rendering.
DabSprite getSprite(BrushDef b, [double sizePx = 128]) {
  const n = 128;
  final key = '${b.id}_${b.tip.name}_${b.hardness}_${b.aspect}_${b.texture}_${b.edgeDarken}';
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
  // Pre-trigger image decoding immediately
  sprite.image();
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

Dab _buildDab({
  required StrokePoint p,
  required StrokePoint? prevSampled,
  required BrushDef brush,
  required double baseSize,
  required double opacityMul,
  required int cr,
  required int cg,
  required int cb,
  required List<double>? hsv,
  required double pressureGamma,
  required math.Random rnd,
  required DabSprite sprite,
  required double prevAngle,
  required void Function(double) onAngle,
  double fadeFactor = 1.0,
  bool applyFade = false,
  void Function(double rawSize, double rawOp)? onFirstMetrics,
}) {
  final pr = pressureCurve(p.pressure, pressureGamma);
  var size = baseSize;
  if (brush.pressureSize) {
    size *= brush.minSizeRatio + (1 - brush.minSizeRatio) * pr;
  }
  size *= 1 + (rnd.nextDouble() * 2 - 1) * brush.sizeJitter;
  size = math.max(1, size);
  var angle = brush.angle;
  if (brush.followDirection && prevSampled != null) {
    angle = math.atan2(p.y - prevSampled.y, p.x - prevSampled.x) * 180 / math.pi;
    onAngle(angle);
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
  onFirstMetrics?.call(size, op);
  var taper = 1.0;
  if (applyFade) {
    op *= fadeFactor;
    taper = 0.15 + 0.85 * fadeFactor;
  }
  op = op.clamp(0.0, 1.0);
  final drawSize = math.max(1.0, size * taper);
  var r = cr, g = cg, b = cb;
  if (brush.colorJitter > 0 && hsv != null) {
    final h = hsv[0] + (rnd.nextDouble() * 2 - 1) * brush.colorJitter;
    final rgb = ColorX.hsvToRgb(h, hsv[1], hsv[2]);
    r = rgb[0];
    g = rgb[1];
    b = rgb[2];
  }
  return Dab(x, y, drawSize, angle, op, r, g, b, sprite);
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
  final hsv = brush.colorJitter > 0 ? ColorX.rgbToHsv(cr, cg, cb) : null;
  final sprite = getSprite(brush);
  final dabs = <Dab>[];
  var prevAngle = brush.angle;
  for (var i = 0; i < sampled.length; i++) {
    final p = sampled[i];
    var f = 1.0;
    if (fading) {
      if (fadeInPx > 0) f = math.min(f, cum[i] / fadeInPx);
      if (fadeOutPx > 0) f = math.min(f, (total - cum[i]) / fadeOutPx);
      f = f.clamp(0.0, 1.0).toDouble();
    }
    dabs.add(_buildDab(
      p: p,
      prevSampled: i > 0 ? sampled[i - 1] : null,
      brush: brush,
      baseSize: baseSize,
      opacityMul: opacityMul,
      cr: cr,
      cg: cg,
      cb: cb,
      hsv: hsv,
      pressureGamma: pressureGamma,
      rnd: rnd,
      sprite: sprite,
      prevAngle: prevAngle,
      onAngle: (a) => prevAngle = a,
      fadeFactor: f,
      applyFade: fading,
    ));
  }
  return dabs;
}

/// Incremental O(1)-per-point dab generator that maintains exact parity with
/// [generateDabs] during live stroke input.
class StrokeDabStream {
  StrokeDabStream(
    this.brush,
    this.baseSize,
    this.opacityMul,
    this.color, {
    this.seed = 1,
    this.pressureGamma = 1,
    this.fadeInPx = 0,
  })  : _spacing = math.max(0.8, baseSize * brush.spacing),
        _cr = (color >> 16) & 255,
        _cg = (color >> 8) & 255,
        _cb = color & 255,
        _hsv = brush.colorJitter > 0
            ? ColorX.rgbToHsv(
                (color >> 16) & 255, (color >> 8) & 255, color & 255)
            : null,
        _sprite = getSprite(brush),
        _prevAngle = brush.angle,
        _rnd = math.Random(seed);

  final BrushDef brush;
  final double baseSize;
  final double opacityMul;
  final int color;
  final int seed;
  final double pressureGamma;
  final double fadeInPx;

  final double _spacing;
  final int _cr, _cg, _cb;
  final List<double>? _hsv;
  final DabSprite _sprite;

  final List<StrokePoint> _pts = [];
  final List<Dab> _dabs = [];
  double _carryDist = 0.0;
  double _cumDist = 0.0;
  StrokePoint? _prevInputPt;
  StrokePoint? _prevResampledPt;
  double _prevAngle;
  int _dabIndex = 0;
  math.Random _rnd;
  double _firstRawSize = 0.0;

  List<Dab> get dabs => _dabs;

  void reset() {
    _pts.clear();
    _dabs.clear();
    _carryDist = 0.0;
    _cumDist = 0.0;
    _prevInputPt = null;
    _prevResampledPt = null;
    _prevAngle = brush.angle;
    _dabIndex = 0;
    _rnd = math.Random(seed);
    _firstRawSize = 0.0;
  }

  void addPoint(StrokePoint p) {
    _pts.add(p);
    if (_pts.length == 1) {
      _prevInputPt = p;
      _carryDist = 0.0;
      _emit(p);
      return;
    }
    var a = _prevInputPt!;
    final b = p;
    var seg = math.sqrt((b.x - a.x) * (b.x - a.x) + (b.y - a.y) * (b.y - a.y));
    while (_carryDist + seg >= _spacing && seg > 0) {
      final t = (_spacing - _carryDist) / seg;
      final np = StrokePoint(
        a.x + (b.x - a.x) * t,
        a.y + (b.y - a.y) * t,
        a.pressure + (b.pressure - a.pressure) * t,
      );
      _emit(np);
      a = np;
      seg = math.sqrt((b.x - a.x) * (b.x - a.x) + (b.y - a.y) * (b.y - a.y));
      _carryDist = 0.0;
    }
    _carryDist += seg;
    _prevInputPt = b;
  }

  void _emit(StrokePoint p) {
    if (_prevResampledPt != null) {
      final dx = p.x - _prevResampledPt!.x;
      final dy = p.y - _prevResampledPt!.y;
      _cumDist += math.sqrt(dx * dx + dy * dy);
    }
    if (_dabIndex == 1 && fadeInPx > 0 && _cumDist > 0 && _dabs.isNotEmpty) {
      final first = _dabs[0];
      _dabs[0] = Dab(
        first.x,
        first.y,
        math.max(1.0, _firstRawSize * 0.15),
        first.angle,
        0.0,
        first.r,
        first.g,
        first.b,
        first.sprite,
      );
    }
    final applyFade = fadeInPx > 0 && _dabIndex > 0 && _cumDist > 0;
    final fadeFactor =
        applyFade ? (_cumDist / fadeInPx).clamp(0.0, 1.0).toDouble() : 1.0;
    final dab = _buildDab(
      p: p,
      prevSampled: _prevResampledPt,
      brush: brush,
      baseSize: baseSize,
      opacityMul: opacityMul,
      cr: _cr,
      cg: _cg,
      cb: _cb,
      hsv: _hsv,
      pressureGamma: pressureGamma,
      rnd: _rnd,
      sprite: _sprite,
      prevAngle: _prevAngle,
      onAngle: (a) => _prevAngle = a,
      fadeFactor: fadeFactor,
      applyFade: applyFade,
      onFirstMetrics: _dabIndex == 0 ? (sz, _) => _firstRawSize = sz : null,
    );
    _dabs.add(dab);
    _prevResampledPt = p;
    _dabIndex++;
  }

  /// Non-mutating tip dab at [p] so live preview reaches the exact cursor.
  Dab previewTip(StrokePoint p) {
    final dist = _prevResampledPt == null
        ? _cumDist
        : _cumDist +
            math.sqrt((p.x - _prevResampledPt!.x) * (p.x - _prevResampledPt!.x) +
                (p.y - _prevResampledPt!.y) * (p.y - _prevResampledPt!.y));
    final applyFade = fadeInPx > 0 && _dabIndex > 0 && dist > 0;
    final fadeFactor =
        applyFade ? (dist / fadeInPx).clamp(0.0, 1.0).toDouble() : 1.0;
    return _buildDab(
      p: p,
      prevSampled: _prevResampledPt,
      brush: brush,
      baseSize: baseSize,
      opacityMul: opacityMul,
      cr: _cr,
      cg: _cg,
      cb: _cb,
      hsv: _hsv,
      pressureGamma: pressureGamma,
      rnd: math.Random(seed + _dabIndex),
      sprite: _sprite,
      prevAngle: _prevAngle,
      onAngle: (_) {},
      fadeFactor: fadeFactor,
      applyFade: applyFade,
    );
  }
}

/// Stamp dabs into [layer] (CPU). Returns the dirty rect.
Rect stampDabs(
  Raster layer,
  List<Dab> dabs,
  BrushDef brush, {
  Raster? mask,
  bool alphaLock = false,
}) {
  final lw = layer.width, lh = layer.height;
  if (lw <= 0 || lh <= 0 || dabs.isEmpty) return Rect.zero;

  final dstBytes = layer.bytes;
  final maskBytes = mask?.bytes;
  final maskW = mask?.width ?? 0;
  final maxXLimit =
      mask != null && mask.width < lw ? mask.width - 1 : lw - 1;
  final maxYLimit =
      mask != null && mask.height < lh ? mask.height - 1 : lh - 1;
  if (maxXLimit < 0 || maxYLimit < 0) return Rect.zero;

  var minX = double.infinity, minY = double.infinity;
  var maxX = double.negativeInfinity, maxY = double.negativeInfinity;
  var carryR = 0.0, carryG = 0.0, carryB = 0.0, carryA = 0.0;
  final isFastNormalOrErase =
      brush.erase || brush.blend == PixBlend.normal;
  final isBlur = brush.blurAmount > 0;
  final isSmudge = brush.smudge > 0;

  for (final d in dabs) {
    if (!isBlur && !isSmudge && d.opacity <= 0) continue;
    final half = d.size * 0.5;
    final rawX0 = (d.x - half).floor(), rawX1 = (d.x + half).ceil();
    final rawY0 = (d.y - half).floor(), rawY1 = (d.y + half).ceil();
    final x0 = rawX0 < 0 ? 0 : rawX0;
    final x1 = rawX1 > maxXLimit ? maxXLimit : rawX1;
    final y0 = rawY0 < 0 ? 0 : rawY0;
    final y1 = rawY1 > maxYLimit ? maxYLimit : rawY1;
    if (x0 > x1 || y0 > y1) continue;

    if (x0 < minX) minX = x0.toDouble();
    if (y0 < minY) minY = y0.toDouble();
    if (x1 > maxX) maxX = x1.toDouble();
    if (y1 > maxY) maxY = y1.toDouble();

    final double cos, sin;
    if (d.angle == 0.0) {
      cos = 1.0;
      sin = 0.0;
    } else {
      final rad = d.angle * (math.pi / 180.0);
      cos = math.cos(rad);
      sin = math.sin(rad);
    }

    if (isBlur) {
      _blurDab(layer, d, x0, y0, x1, y1, cos, sin, brush, mask);
      continue;
    }

    final n = d.sprite.size;
    final halfN = (n - 1) * 0.5;
    final spriteAlpha = d.sprite.alpha;
    final invHalf = 1.0 / half;
    final uxStep = cos * invHalf;
    final uyStep = sin * invHalf;
    final vxStep = -sin * invHalf;
    final vyStep = cos * invHalf;
    final dx0 = x0 + 0.5 - d.x;
    final dy0 = y0 + 0.5 - d.y;
    final startRowU = (dx0 * cos + dy0 * sin) * invHalf;
    final startRowV = (-dx0 * sin + dy0 * cos) * invHalf;

    var sr = d.r, sg = d.g, sb = d.b;
    if (isSmudge) {
      var sumR = 0.0, sumG = 0.0, sumB = 0.0, sumW = 0.0;
      var sRowU = startRowU, sRowV = startRowV;
      for (var py = y0; py <= y1; py++) {
        var u = sRowU, v = sRowV;
        var di = (py * lw + x0) * 4;
        for (var px = x0; px <= x1; px++, di += 4) {
          if (u >= -1.0 && u <= 1.0 && v >= -1.0 && v <= 1.0) {
            final sx = ((u + 1.0) * halfN).round();
            final sy = ((v + 1.0) * halfN).round();
            final spriteA = spriteAlpha[sy * n + sx];
            if (spriteA != 0) {
              final w = spriteA / 255.0;
              final a = dstBytes[di + 3] / 255.0;
              final aw = a * w;
              sumR += dstBytes[di] * aw;
              sumG += dstBytes[di + 1] * aw;
              sumB += dstBytes[di + 2] * aw;
              sumW += aw;
            }
          }
          u += uxStep;
          v += vxStep;
        }
        sRowU += uyStep;
        sRowV += vyStep;
      }
      if (sumW > 0) {
        final pickR = sumR / sumW, pickG = sumG / sumW, pickB = sumB / sumW;
        double fr, fg, fb;
        if (carryA > 0) {
          fr = carryR + (pickR - carryR) * brush.smudge;
          fg = carryG + (pickG - carryG) * brush.smudge;
          fb = carryB + (pickB - carryB) * brush.smudge;
        } else {
          fr = pickR;
          fg = pickG;
          fb = pickB;
        }
        carryR = fr;
        carryG = fg;
        carryB = fb;
        carryA = 1;
        sr = fr.round().clamp(0, 255);
        sg = fg.round().clamp(0, 255);
        sb = fb.round().clamp(0, 255);
      } else if (carryA == 0) {
        continue;
      } else {
        sr = carryR.round().clamp(0, 255);
        sg = carryG.round().clamp(0, 255);
        sb = carryB.round().clamp(0, 255);
      }
    }

    final opFixed = (d.opacity * 65536).round().clamp(0, 65536);
    if (opFixed == 0) continue;

    var rowU = startRowU, rowV = startRowV;
    if (isFastNormalOrErase) {
      final erase = brush.erase;
      for (var py = y0; py <= y1; py++) {
        var u = rowU, v = rowV;
        var di = (py * lw + x0) * 4;
        var mi = maskBytes != null ? (py * maskW + x0) * 4 + 3 : 0;
        for (var px = x0; px <= x1; px++, di += 4, mi += 4) {
          if (u >= -1.0 && u <= 1.0 && v >= -1.0 && v <= 1.0) {
            final sx = ((u + 1.0) * halfN).round();
            final sy = ((v + 1.0) * halfN).round();
            final spriteA = spriteAlpha[sy * n + sx];
            if (spriteA != 0) {
              var sa = opFixed == 65536
                  ? spriteA
                  : (spriteA * opFixed + 32768) >> 16;
              if (sa != 0 && maskBytes != null) {
                final ma = maskBytes[mi];
                if (ma == 0) {
                  sa = 0;
                } else {
                  final t = sa * ma + 128;
                  sa = (t + (t >> 8)) >> 8;
                }
              }
              if (sa != 0 && alphaLock) {
                final la = dstBytes[di + 3];
                if (la == 0) {
                  sa = 0;
                } else {
                  final t = sa * la + 128;
                  sa = (t + (t >> 8)) >> 8;
                }
              }
              if (sa != 0) {
                if (erase) {
                  final da = dstBytes[di + 3];
                  if (da != 0) {
                    if (sa == 255) {
                      dstBytes[di + 3] = 0;
                    } else {
                      final t = da * (255 - sa) + 128;
                      dstBytes[di + 3] = (t + (t >> 8)) >> 8;
                    }
                  }
                } else if (sa == 255) {
                  dstBytes[di] = sr;
                  dstBytes[di + 1] = sg;
                  dstBytes[di + 2] = sb;
                  dstBytes[di + 3] = 255;
                } else {
                  final da = dstBytes[di + 3];
                  if (da == 0) {
                    dstBytes[di] = sr;
                    dstBytes[di + 1] = sg;
                    dstBytes[di + 2] = sb;
                    dstBytes[di + 3] = sa;
                  } else if (da == 255) {
                    final invSa = 255 - sa;
                    final t0 = sr * sa + dstBytes[di] * invSa + 128;
                    final t1 = sg * sa + dstBytes[di + 1] * invSa + 128;
                    final t2 = sb * sa + dstBytes[di + 2] * invSa + 128;
                    dstBytes[di] = (t0 + (t0 >> 8)) >> 8;
                    dstBytes[di + 1] = (t1 + (t1 >> 8)) >> 8;
                    dstBytes[di + 2] = (t2 + (t2 >> 8)) >> 8;
                  } else {
                    final invSa = 255 - sa;
                    final sa255 = sa * 255;
                    final k = da * invSa;
                    final oa255 = sa255 + k;
                    final halfOa = oa255 >> 1;
                    dstBytes[di] =
                        (sr * sa255 + dstBytes[di] * k + halfOa) ~/ oa255;
                    dstBytes[di + 1] =
                        (sg * sa255 + dstBytes[di + 1] * k + halfOa) ~/ oa255;
                    dstBytes[di + 2] =
                        (sb * sa255 + dstBytes[di + 2] * k + halfOa) ~/ oa255;
                    final ta = oa255 + 128;
                    dstBytes[di + 3] = (ta + (ta >> 8)) >> 8;
                  }
                }
              }
            }
          }
          u += uxStep;
          v += vxStep;
        }
        rowU += uyStep;
        rowV += vyStep;
      }
    } else {
      final mode = brush.blend;
      for (var py = y0; py <= y1; py++) {
        var u = rowU, v = rowV;
        var di = (py * lw + x0) * 4;
        var mi = maskBytes != null ? (py * maskW + x0) * 4 + 3 : 0;
        for (var px = x0; px <= x1; px++, di += 4, mi += 4) {
          if (u >= -1.0 && u <= 1.0 && v >= -1.0 && v <= 1.0) {
            final sx = ((u + 1.0) * halfN).round();
            final sy = ((v + 1.0) * halfN).round();
            final spriteA = spriteAlpha[sy * n + sx];
            if (spriteA != 0) {
              var sa = opFixed == 65536
                  ? spriteA
                  : (spriteA * opFixed + 32768) >> 16;
              if (sa != 0 && maskBytes != null) {
                final ma = maskBytes[mi];
                if (ma == 0) {
                  sa = 0;
                } else {
                  final t = sa * ma + 128;
                  sa = (t + (t >> 8)) >> 8;
                }
              }
              if (sa != 0 && alphaLock) {
                final la = dstBytes[di + 3];
                if (la == 0) {
                  sa = 0;
                } else {
                  final t = sa * la + 128;
                  sa = (t + (t >> 8)) >> 8;
                }
              }
              if (sa != 0) {
                layer.blendPixelMode(px, py, sr, sg, sb, sa, mode);
              }
            }
          }
          u += uxStep;
          v += vxStep;
        }
        rowU += uyStep;
        rowV += vyStep;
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