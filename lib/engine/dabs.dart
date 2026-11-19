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
        final a = alpha[i];
        px[i * 4] = a;
        px[i * 4 + 1] = a;
        px[i * 4 + 2] = a;
        px[i * 4 + 3] = a;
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

/// Random source that replays pre-recorded draws, so the live preview dab and
/// the dab that is eventually stamped consume exactly the same jitter values.
class _ReplayRandom implements math.Random {
  _ReplayRandom(this._base, [this._preset]);
  final math.Random _base;
  final List<double>? _preset;
  final List<double> recorded = [];
  int _i = 0;

  @override
  double nextDouble() {
    final p = _preset;
    final double v =
        (p != null && _i < p.length) ? p[_i] : _base.nextDouble();
    _i++;
    recorded.add(v);
    return v;
  }

  @override
  int nextInt(int max) => _base.nextInt(max);

  @override
  bool nextBool() => _base.nextBool();
}

final Map<String, DabSprite> _spriteCache = {};

/// Returns the high-resolution master sprite for [b].
/// Using a unified high-resolution master sprite guarantees 0ms latency,
/// eliminates texture recreation during pressure changes, and enables
/// hardware-instanced drawAtlas GPU rendering.
DabSprite getSprite(BrushDef b) {
  const n = 128;
  final key =
      '${b.id}_${b.tip.name}_${b.hardness}_${b.aspect}_${b.texture}_${b.textureScale}_${b.edgeDarken}';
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
  if (_spriteCache.length >= 256) {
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
  var op = brush.opacity * opacityMul * brush.flow.clamp(0.0, 1.0);
  if (brush.pressureOpacity) op *= 0.15 + 0.85 * pr;
  op *= 1 + (rnd.nextDouble() * 2 - 1) * brush.opacityJitter;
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
  var effFadeIn = fadeInPx;
  var effFadeOut = fadeOutPx;
  if (total > 0) {
    final halfTotal = total / 2.0;
    if (effFadeIn > halfTotal) effFadeIn = halfTotal;
    if (effFadeOut > halfTotal) effFadeOut = halfTotal;
  }
  // Never fade out an ultra-short tap where only <= 2 points exist and both ends fade.
  final fading = total > 0 &&
      (effFadeIn > 0 || effFadeOut > 0) &&
      !(sampled.length <= 2 && effFadeIn > 0 && effFadeOut > 0);
  final ca = brush.erase ? 255 : ((color >> 24) & 255);
  final colorAlpha = ca / 255.0;
  final effectiveOpacityMul = opacityMul * colorAlpha;
  final cr = (color >> 16) & 255, cg = (color >> 8) & 255, cb = color & 255;
  final hsv = brush.colorJitter > 0 ? ColorX.rgbToHsv(cr, cg, cb) : null;
  final sprite = getSprite(brush);
  final dabs = <Dab>[];
  var prevAngle = brush.angle;
  for (var i = 0; i < sampled.length; i++) {
    final p = sampled[i];
    var f = 1.0;
    if (fading) {
      if (effFadeIn > 0) f = math.min(f, cum[i] / effFadeIn);
      if (effFadeOut > 0) f = math.min(f, (total - cum[i]) / effFadeOut);
      f = _smooth(f);
    }
    dabs.add(_buildDab(
      p: p,
      prevSampled: i > 0 ? sampled[i - 1] : null,
      brush: brush,
      baseSize: baseSize,
      opacityMul: effectiveOpacityMul,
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
        _effectiveOpacityMul = opacityMul *
            (brush.erase ? 1.0 : (((color >> 24) & 255) / 255.0)),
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
  final double _effectiveOpacityMul;
  final int _cr, _cg, _cb;
  final List<double>? _hsv;
  final DabSprite _sprite;

  final List<Dab> _dabs = [];
  bool _hasFirstPt = false;
  double _carryDist = 0.0;
  double _cumDist = 0.0;
  StrokePoint? _prevInputPt;
  StrokePoint? _prevResampledPt;
  double _prevAngle;
  List<double>? _armedDraws;
  math.Random _rnd;

  List<Dab> get dabs => _dabs;

  void reset() {
    _hasFirstPt = false;
    _dabs.clear();
    _carryDist = 0.0;
    _cumDist = 0.0;
    _prevInputPt = null;
    _prevResampledPt = null;
    _prevAngle = brush.angle;
    _armedDraws = null;
    _rnd = math.Random(seed);
  }

  void addPoint(StrokePoint p) {
    if (!_hasFirstPt) {
      _hasFirstPt = true;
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
    final applyFade = fadeInPx > 0;
    final fadeFactor = applyFade ? _smooth(_cumDist / fadeInPx) : 1.0;
    // Replay the jitter values a preview already showed for this dab, so the
    // committed stroke never jumps on pen lift.
    final rnd = _ReplayRandom(_rnd, _armedDraws);
    _armedDraws = null;
    final dab = _buildDab(
      p: p,
      prevSampled: _prevResampledPt,
      brush: brush,
      baseSize: baseSize,
      opacityMul: _effectiveOpacityMul,
      cr: _cr,
      cg: _cg,
      cb: _cb,
      hsv: _hsv,
      pressureGamma: pressureGamma,
      rnd: rnd,
      sprite: _sprite,
      prevAngle: _prevAngle,
      onAngle: (a) => _prevAngle = a,
      fadeFactor: fadeFactor,
      applyFade: applyFade,
    );
    _dabs.add(dab);
    _prevResampledPt = p;
  }

  /// Non-mutating tip dab at [p] so live preview reaches the exact cursor.
  /// Its jitter draws are recorded and replayed by the next real dab, so the
  /// committed stroke matches what the preview showed.
  Dab previewTip(StrokePoint p) {
    final dist = _prevResampledPt == null
        ? _cumDist
        : _cumDist +
            math.sqrt((p.x - _prevResampledPt!.x) * (p.x - _prevResampledPt!.x) +
                (p.y - _prevResampledPt!.y) * (p.y - _prevResampledPt!.y));
    final applyFade = fadeInPx > 0;
    final fadeFactor = applyFade ? _smooth(dist / fadeInPx) : 1.0;
    final replay = _armedDraws;
    final rnd = _ReplayRandom(_rnd, replay);
    final dab = _buildDab(
      p: p,
      prevSampled: _prevResampledPt,
      brush: brush,
      baseSize: baseSize,
      opacityMul: _effectiveOpacityMul,
      cr: _cr,
      cg: _cg,
      cb: _cb,
      hsv: _hsv,
      pressureGamma: pressureGamma,
      rnd: rnd,
      sprite: _sprite,
      prevAngle: _prevAngle,
      onAngle: (_) {},
      fadeFactor: fadeFactor,
      applyFade: applyFade,
    );
    if (replay == null) _armedDraws = rnd.recorded;
    return dab;
  }
}

Uint8List _blurSrcScratch = Uint8List(0);
Uint8List _blurTmpScratch = Uint8List(0);

@pragma('vm:prefer-inline')
int _effectiveSa(
  int spriteA,
  int opFixed,
  Uint8List? maskBytes,
  int mi,
) {
  var sa = opFixed == 65536
      ? spriteA
      : (spriteA * opFixed + 32768) >> 16;
  if (sa == 0) return 0;
  if (maskBytes != null) {
    final ma = maskBytes[mi];
    if (ma == 0) return 0;
    final t = sa * ma + 128;
    sa = (t + (t >> 8)) >> 8;
    if (sa == 0) return 0;
  }
  return sa;
}

@pragma('vm:prefer-inline')
void _blendFastPixel(
  Uint8List dstBytes,
  int di,
  int spriteA,
  int opFixed,
  Uint8List? maskBytes,
  int mi,
  bool alphaLock,
  bool erase,
  int sr,
  int sg,
  int sb,
) {
  final sa = _effectiveSa(spriteA, opFixed, maskBytes, mi);
  if (sa == 0) return;
  if (erase) {
    if (alphaLock) return;
    final da = dstBytes[di + 3];
    if (da == 0) return;
    if (sa == 255) {
      dstBytes[di] = 0;
      dstBytes[di + 1] = 0;
      dstBytes[di + 2] = 0;
      dstBytes[di + 3] = 0;
    } else {
      // Exact floor of (da * (255 - sa)) / 255 prevents rounding stalls on low alpha.
      final prod = da * (255 - sa);
      final newA = (prod + 1 + ((prod + 1) >> 8)) >> 8;
      if (newA == 0) {
        dstBytes[di] = 0;
        dstBytes[di + 1] = 0;
        dstBytes[di + 2] = 0;
        dstBytes[di + 3] = 0;
      } else {
        dstBytes[di + 3] = newA;
      }
    }
    return;
  }
  if (alphaLock) {
    final da = dstBytes[di + 3];
    if (da == 0) return;
    if (sa == 255) {
      dstBytes[di] = sr;
      dstBytes[di + 1] = sg;
      dstBytes[di + 2] = sb;
    } else {
      final invSa = 255 - sa;
      final t0 = sr * sa + dstBytes[di] * invSa + 128;
      final t1 = sg * sa + dstBytes[di + 1] * invSa + 128;
      final t2 = sb * sa + dstBytes[di + 2] * invSa + 128;
      dstBytes[di] = (t0 + (t0 >> 8)) >> 8;
      dstBytes[di + 1] = (t1 + (t1 >> 8)) >> 8;
      dstBytes[di + 2] = (t2 + (t2 >> 8)) >> 8;
    }
    return;
  }
  if (sa == 255) {
    dstBytes[di] = sr;
    dstBytes[di + 1] = sg;
    dstBytes[di + 2] = sb;
    dstBytes[di + 3] = 255;
    return;
  }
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
    dstBytes[di] = (sr * sa255 + dstBytes[di] * k + halfOa) ~/ oa255;
    dstBytes[di + 1] = (sg * sa255 + dstBytes[di + 1] * k + halfOa) ~/ oa255;
    dstBytes[di + 2] = (sb * sa255 + dstBytes[di + 2] * k + halfOa) ~/ oa255;
    final ta = oa255 + 128;
    dstBytes[di + 3] = (ta + (ta >> 8)) >> 8;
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
  final isPureSmudge = brush.category == BrushCategory.smudge ||
      brush.id.endsWith('_smudge') ||
      brush.id.startsWith('smudge_') ||
      brush.opacity <= 0;
  final colorRate = isPureSmudge
      ? 0.0
      : ((1.0 - brush.smudge) * (brush.opacity > 0 ? brush.opacity : 1.0))
          .clamp(0.0, 1.0);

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
      if (x0 < minX) minX = x0.toDouble();
      if (y0 < minY) minY = y0.toDouble();
      if (x1 > maxX) maxX = x1.toDouble();
      if (y1 > maxY) maxY = y1.toDouble();
      _blurDab(layer, d, x0, y0, x1, y1, cos, sin, brush, mask, alphaLock);
      continue;
    }

    final n = d.sprite.size;
    final halfN = (n - 1) * 0.5;
    final spriteAlpha = d.sprite.alpha;
    // Ensure tiny 1px taps on integer grid boundaries still sample surrounding centers.
    final sampleHalf = half < 0.75 ? 0.75 : half;
    final invHalf = 1.0 / sampleHalf;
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
      var sumSpriteW = 0;
      var sRowU = startRowU, sRowV = startRowV;
      for (var py = y0; py <= y1; py++) {
        var u = sRowU, v = sRowV;
        var di = (py * lw + x0) * 4;
        for (var px = x0; px <= x1; px++, di += 4) {
          if (u >= -1.0 && u <= 1.0 && v >= -1.0 && v <= 1.0) {
            final sx = ((u + 1.0) * halfN + 0.5).toInt();
            final sy = ((v + 1.0) * halfN + 0.5).toInt();
            final spriteA = spriteAlpha[sy * n + sx];
            if (spriteA != 0) {
              sumSpriteW += spriteA;
              final da = dstBytes[di + 3];
              if (da != 0) {
                final aw = spriteA * da;
                sumR += dstBytes[di] * aw;
                sumG += dstBytes[di + 1] * aw;
                sumB += dstBytes[di + 2] * aw;
                sumW += aw;
              }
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
        final pickA = sumSpriteW > 0
            ? (sumW / (sumSpriteW * 255.0)).clamp(0.0, 1.0)
            : 0.0;
        if (carryA > 0) {
          final mix = brush.smudge.clamp(0.0, 1.0);
          final colorMix = mix * pickA;
          carryR += (pickR - carryR) * colorMix;
          carryG += (pickG - carryG) * colorMix;
          carryB += (pickB - carryB) * colorMix;
          carryA += (pickA - carryA) * mix;
        } else {
          carryR = pickR;
          carryG = pickG;
          carryB = pickB;
          carryA = pickA;
        }
      } else {
        carryA *= (1.0 - brush.smudge).clamp(0.0, 0.92);
        if (carryA < 1e-3) {
          carryA = 0.0;
          if (isPureSmudge) continue;
        }
      }

      if (isPureSmudge) {
        if (carryA <= 0) continue;
        sr = carryR.round().clamp(0, 255);
        sg = carryG.round().clamp(0, 255);
        sb = carryB.round().clamp(0, 255);
      } else {
        final sWeight = (1.0 - colorRate) * carryA;
        final totalW = colorRate + sWeight;
        if (totalW <= 0) continue;
        sr = ((d.r * colorRate + carryR * sWeight) / totalW).round().clamp(0, 255);
        sg = ((d.g * colorRate + carryG * sWeight) / totalW).round().clamp(0, 255);
        sb = ((d.b * colorRate + carryB * sWeight) / totalW).round().clamp(0, 255);
      }
    }

    final dabOpacity = isSmudge
        ? (isPureSmudge ? (d.opacity * carryA).clamp(0.0, 1.0) : d.opacity)
        : d.opacity;
    final opFixed = (dabOpacity * 65536).round().clamp(0, 65536);
    if (opFixed == 0) continue;

    if (x0 < minX) minX = x0.toDouble();
    if (y0 < minY) minY = y0.toDouble();
    if (x1 > maxX) maxX = x1.toDouble();
    if (y1 > maxY) maxY = y1.toDouble();

    if (isFastNormalOrErase) {
      final erase = brush.erase;
      if (d.angle == 0.0) {
        final rx0 = math.max(x0, (d.x - sampleHalf - 0.5).ceil());
        final rx1 = math.min(x1, (d.x + sampleHalf - 0.5).floor());
        final ry0 = math.max(y0, (d.y - sampleHalf - 0.5).ceil());
        final ry1 = math.min(y1, (d.y + sampleHalf - 0.5).floor());
        if (rx0 > rx1 || ry0 > ry1) continue;
        final rowStartU = (rx0 + 0.5 - d.x) * invHalf;
        var rowV = (ry0 + 0.5 - d.y) * invHalf;
        for (var py = ry0; py <= ry1; py++, rowV += vyStep) {
          final syRaw = ((rowV + 1.0) * halfN + 0.5).toInt();
          final sy = syRaw < 0 ? 0 : (syRaw >= n ? n - 1 : syRaw);
          final spriteRow = sy * n;
          var u = rowStartU;
          var di = (py * lw + rx0) * 4;
          var mi = maskBytes != null ? (py * maskW + rx0) * 4 + 3 : 0;
          for (var px = rx0; px <= rx1; px++, di += 4, mi += 4, u += uxStep) {
            final sxRaw = ((u + 1.0) * halfN + 0.5).toInt();
            final sx = sxRaw < 0 ? 0 : (sxRaw >= n ? n - 1 : sxRaw);
            final spriteA = spriteAlpha[spriteRow + sx];
            if (spriteA != 0) {
              _blendFastPixel(dstBytes, di, spriteA, opFixed, maskBytes, mi,
                  alphaLock, erase, sr, sg, sb);
            }
          }
        }
      } else {
        var rowU = startRowU, rowV = startRowV;
        for (var py = y0; py <= y1; py++) {
          var u = rowU, v = rowV;
          var di = (py * lw + x0) * 4;
          var mi = maskBytes != null ? (py * maskW + x0) * 4 + 3 : 0;
          for (var px = x0; px <= x1; px++, di += 4, mi += 4) {
            if (u >= -1.0 && u <= 1.0 && v >= -1.0 && v <= 1.0) {
              final sx = ((u + 1.0) * halfN + 0.5).toInt();
              final sy = ((v + 1.0) * halfN + 0.5).toInt();
              final spriteA = spriteAlpha[sy * n + sx];
              if (spriteA != 0) {
                _blendFastPixel(dstBytes, di, spriteA, opFixed, maskBytes, mi,
                    alphaLock, erase, sr, sg, sb);
              }
            }
            u += uxStep;
            v += vxStep;
          }
          rowU += uyStep;
          rowV += vyStep;
        }
      }
    } else {
      final mode = brush.blend;
      var rowU = startRowU, rowV = startRowV;
      for (var py = y0; py <= y1; py++) {
        var u = rowU, v = rowV;
        var di = (py * lw + x0) * 4;
        var mi = maskBytes != null ? (py * maskW + x0) * 4 + 3 : 0;
        for (var px = x0; px <= x1; px++, di += 4, mi += 4) {
          if (u >= -1.0 && u <= 1.0 && v >= -1.0 && v <= 1.0) {
            final sx = ((u + 1.0) * halfN + 0.5).toInt();
            final sy = ((v + 1.0) * halfN + 0.5).toInt();
            final spriteA = spriteAlpha[sy * n + sx];
            if (spriteA != 0) {
              final sa = _effectiveSa(spriteA, opFixed, maskBytes, mi);
              if (sa != 0) {
                if (alphaLock) {
                  final da = dstBytes[di + 3];
                  if (da != 0) {
                    dstBytes[di + 3] = 255;
                    layer.blendPixelMode(px, py, sr, sg, sb, sa, mode);
                    dstBytes[di + 3] = da;
                  }
                } else {
                  layer.blendPixelMode(px, py, sr, sg, sb, sa, mode);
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
    }
  }
  if (minX == double.infinity || minX > maxX || minY > maxY) return Rect.zero;
  return Rect.fromLTRB(minX, minY, maxX, maxY);
}

void _blurDab(Raster layer, Dab d, int x0, int y0, int x1, int y1, double cos,
    double sin, BrushDef brush, Raster? mask, bool alphaLock) {
  final w = x1 - x0 + 1, h = y1 - y0 + 1;
  if (w <= 2 || h <= 2) return;
  final radius = math.max(1, (d.size * 0.12 * brush.blurAmount).round());
  final needed = w * h * 4;
  if (_blurSrcScratch.length < needed) _blurSrcScratch = Uint8List(needed);
  if (_blurTmpScratch.length < needed) _blurTmpScratch = Uint8List(needed);
  final src = _blurSrcScratch;
  final tmp = _blurTmpScratch;

  final lw = layer.width;
  final dstBytes = layer.bytes;
  for (var y = 0; y < h; y++) {
    var si = ((y0 + y) * lw + x0) * 4;
    var o = y * w * 4;
    for (var x = 0; x < w; x++, si += 4, o += 4) {
      final a = dstBytes[si + 3];
      if (a == 0) {
        src[o] = 0;
        src[o + 1] = 0;
        src[o + 2] = 0;
        src[o + 3] = 0;
      } else if (a == 255) {
        src[o] = dstBytes[si];
        src[o + 1] = dstBytes[si + 1];
        src[o + 2] = dstBytes[si + 2];
        src[o + 3] = 255;
      } else {
        final t0 = dstBytes[si] * a + 128;
        final t1 = dstBytes[si + 1] * a + 128;
        final t2 = dstBytes[si + 2] * a + 128;
        src[o] = (t0 + (t0 >> 8)) >> 8;
        src[o + 1] = (t1 + (t1 >> 8)) >> 8;
        src[o + 2] = (t2 + (t2 >> 8)) >> 8;
        src[o + 3] = a;
      }
    }
  }
  _boxPass(src, tmp, w, h, radius, true);
  _boxPass(tmp, src, w, h, radius, false);

  final n = d.sprite.size;
  final halfN = (n - 1) * 0.5;
  final spriteAlpha = d.sprite.alpha;
  final half = d.size * 0.5;
  final invHalf = 1.0 / (half < 0.75 ? 0.75 : half);
  final uxStep = cos * invHalf;
  final uyStep = sin * invHalf;
  final vxStep = -sin * invHalf;
  final vyStep = cos * invHalf;
  final dx0 = x0 + 0.5 - d.x;
  final dy0 = y0 + 0.5 - d.y;
  var rowU = (dx0 * cos + dy0 * sin) * invHalf;
  var rowV = (-dx0 * sin + dy0 * cos) * invHalf;
  final maskBytes = mask?.bytes;
  final maskW = mask?.width ?? 0;
  final dabOp = d.opacity;

  for (var y = 0; y < h; y++) {
    var u = rowU, v = rowV;
    var di = ((y0 + y) * lw + x0) * 4;
    var mi = maskBytes != null ? ((y0 + y) * maskW + x0) * 4 + 3 : 0;
    var o = y * w * 4;
    for (var x = 0; x < w; x++, di += 4, mi += 4, o += 4) {
      if (u >= -1.0 && u <= 1.0 && v >= -1.0 && v <= 1.0) {
        final sx = ((u + 1.0) * halfN + 0.5).toInt();
        final sy = ((v + 1.0) * halfN + 0.5).toInt();
        final spriteA = spriteAlpha[sy * n + sx];
        if (spriteA != 0) {
          var wgt = (spriteA / 255.0) * dabOp;
          if (maskBytes != null) wgt *= maskBytes[mi] / 255.0;
          if (wgt > 0) {
            final invWgt = 1.0 - wgt;
            final da = dstBytes[di + 3];
            final ba = src[o + 3];
            if (alphaLock) {
              if (da != 0 && ba != 0) {
                final invBa = 255.0 / ba;
                final bR = src[o] * invBa;
                final bG = src[o + 1] * invBa;
                final bB = src[o + 2] * invBa;
                dstBytes[di] =
                    (bR * wgt + dstBytes[di] * invWgt).round().clamp(0, 255);
                dstBytes[di + 1] =
                    (bG * wgt + dstBytes[di + 1] * invWgt).round().clamp(0, 255);
                dstBytes[di + 2] =
                    (bB * wgt + dstBytes[di + 2] * invWgt).round().clamp(0, 255);
              }
            } else {
              final outA = (ba * wgt + da * invWgt).round().clamp(0, 255);
              if (outA == 0) {
                dstBytes[di] = 0;
                dstBytes[di + 1] = 0;
                dstBytes[di + 2] = 0;
                dstBytes[di + 3] = 0;
              } else {
                final dPreR = (dstBytes[di] * da) / 255.0;
                final dPreG = (dstBytes[di + 1] * da) / 255.0;
                final dPreB = (dstBytes[di + 2] * da) / 255.0;
                final outPreR = src[o] * wgt + dPreR * invWgt;
                final outPreG = src[o + 1] * wgt + dPreG * invWgt;
                final outPreB = src[o + 2] * wgt + dPreB * invWgt;
                final invOutA = 255.0 / outA;
                dstBytes[di] = (outPreR * invOutA).round().clamp(0, 255);
                dstBytes[di + 1] = (outPreG * invOutA).round().clamp(0, 255);
                dstBytes[di + 2] = (outPreB * invOutA).round().clamp(0, 255);
                dstBytes[di + 3] = outA;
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
}

void _boxPass(Uint8List src, Uint8List dst, int w, int h, int r, bool horiz) {
  final len = horiz ? w : h;
  final lines = horiz ? h : w;
  final step = horiz ? 4 : w * 4;
  final lineStride = horiz ? w * 4 : 4;
  final div = 2 * r + 1;
  final last = len - 1;
  for (var line = 0; line < lines; line++) {
    final base = line * lineStride;
    var sum0 = 0, sum1 = 0, sum2 = 0, sum3 = 0;
    for (var t = -r; t <= r; t++) {
      final c = t < 0 ? 0 : (t > last ? last : t);
      final i = base + c * step;
      sum0 += src[i];
      sum1 += src[i + 1];
      sum2 += src[i + 2];
      sum3 += src[i + 3];
    }
    var o = base;
    for (var t = 0; t < len; t++, o += step) {
      dst[o] = sum0 ~/ div;
      dst[o + 1] = sum1 ~/ div;
      dst[o + 2] = sum2 ~/ div;
      dst[o + 3] = sum3 ~/ div;
      final addIdx = t + r + 1;
      final remIdx = t - r;
      final ia = base + (addIdx > last ? last : addIdx) * step;
      final rem = base + (remIdx < 0 ? 0 : remIdx) * step;
      sum0 += src[ia] - src[rem];
      sum1 += src[ia + 1] - src[rem + 1];
      sum2 += src[ia + 2] - src[rem + 2];
      sum3 += src[ia + 3] - src[rem + 3];
    }
  }
}