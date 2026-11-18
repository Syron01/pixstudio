import 'dart:math' as math;
import 'dart:ui' as ui;

/// Layer blend modes (Photoshop set, 28 modes).
///
/// Order matters: the index is persisted in persistence.dart. Existing values
/// keep their position and new values are appended at the end.
enum PixBlend {
  normal,
  multiply,
  screen,
  overlay,
  darken,
  lighten,
  colorDodge,
  colorBurn,
  hardLight,
  softLight,
  difference,
  exclusion,
  hue,
  saturation,
  color,
  luminosity,

  /// Photoshop "Linear Dodge (Add)".
  add,
  linearBurn,
  darkerColor,
  lighterColor,
  vividLight,
  linearLight,
  pinLight,
  hardMix,
  subtract,
  divide,
  dissolve,
  behind,
}

/// Flutter (Skia) equivalents used for on-canvas preview.
///
/// Flutter has no native linear / vivid / pin / hard mix / subtract / divide /
/// darker-lighter color modes, so those map to the nearest native mode here.
/// Exact results come from [blendChannels] (the CPU compositor). Dissolve is a
/// compositing behaviour and previews as normal. Behind paints behind existing
/// pixels ([ui.BlendMode.dstOver]).
const Map<PixBlend, ui.BlendMode> pixBlendToUi = {
  PixBlend.normal: ui.BlendMode.srcOver,
  PixBlend.multiply: ui.BlendMode.multiply,
  PixBlend.screen: ui.BlendMode.screen,
  PixBlend.overlay: ui.BlendMode.overlay,
  PixBlend.darken: ui.BlendMode.darken,
  PixBlend.lighten: ui.BlendMode.lighten,
  PixBlend.colorDodge: ui.BlendMode.colorDodge,
  PixBlend.colorBurn: ui.BlendMode.colorBurn,
  PixBlend.hardLight: ui.BlendMode.hardLight,
  PixBlend.softLight: ui.BlendMode.softLight,
  PixBlend.difference: ui.BlendMode.difference,
  PixBlend.exclusion: ui.BlendMode.exclusion,
  PixBlend.hue: ui.BlendMode.hue,
  PixBlend.saturation: ui.BlendMode.saturation,
  PixBlend.color: ui.BlendMode.color,
  PixBlend.luminosity: ui.BlendMode.luminosity,
  PixBlend.add: ui.BlendMode.plus,
  PixBlend.linearBurn: ui.BlendMode.multiply,
  PixBlend.darkerColor: ui.BlendMode.darken,
  PixBlend.lighterColor: ui.BlendMode.lighten,
  PixBlend.vividLight: ui.BlendMode.hardLight,
  PixBlend.linearLight: ui.BlendMode.overlay,
  PixBlend.pinLight: ui.BlendMode.softLight,
  PixBlend.hardMix: ui.BlendMode.hardLight,
  PixBlend.subtract: ui.BlendMode.difference,
  PixBlend.divide: ui.BlendMode.colorDodge,
  PixBlend.dissolve: ui.BlendMode.srcOver,
  PixBlend.behind: ui.BlendMode.dstOver,
};

double _clamp01(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);

// ---- W3C compositing helpers (cb = backdrop, cs = source, both 0..1) ----

double _multiply(double cb, double cs) => cb * cs;

double _screen(double cb, double cs) => cb + cs - cb * cs;

double _hardLight(double cb, double cs) =>
    cs <= 0.5 ? _multiply(cb, 2 * cs) : _screen(cb, 2 * cs - 1);

double _overlay(double cb, double cs) => _hardLight(cs, cb);

double _colorDodge(double cb, double cs) {
  if (cb <= 0) return 0;
  if (cs >= 1) return 1;
  return math.min(1, cb / (1 - cs));
}

double _colorBurn(double cb, double cs) {
  if (cb >= 1) return 1;
  if (cs <= 0) return 0;
  return 1 - math.min(1, (1 - cb) / cs);
}

double _linearBurn(double cb, double cs) => _clamp01(cb + cs - 1);

double _linearDodge(double cb, double cs) => _clamp01(cb + cs);

double _softLight(double cb, double cs) {
  if (cs <= 0.5) return cb - (1 - 2 * cs) * cb * (1 - cb);
  final d = cb <= 0.25
      ? ((16 * cb - 12) * cb + 4) * cb
      : math.sqrt(cb);
  return cb + (2 * cs - 1) * (d - cb);
}

double _vividLight(double cb, double cs) => cs <= 0.5
    ? _colorBurn(cb, 2 * cs)
    : _colorDodge(cb, 2 * cs - 1);

double _linearLight(double cb, double cs) => cs <= 0.5
    ? _linearBurn(cb, 2 * cs)
    : _linearDodge(cb, 2 * cs - 1);

double _pinLight(double cb, double cs) => cs <= 0.5
    ? math.min(cb, 2 * cs)
    : math.max(cb, 2 * cs - 1);

double _hardMix(double cb, double cs) => cb + cs >= 1 ? 1 : 0;

double _divide(double cb, double cs) {
  if (cb <= 0) return 0;
  if (cs <= 0) return 1;
  return math.min(1, cb / cs);
}

// ---- Non-separable helpers (W3C spec) ----

double _lum(double r, double g, double b) => 0.3 * r + 0.59 * g + 0.11 * b;

double _sat(double r, double g, double b) {
  final mx = math.max(r, math.max(g, b));
  final mn = math.min(r, math.min(g, b));
  return mx - mn;
}

List<double> _clipColor(List<double> c) {
  final l = _lum(c[0], c[1], c[2]);
  final mn = math.min(c[0], math.min(c[1], c[2]));
  final mx = math.max(c[0], math.max(c[1], c[2]));
  if (mn < 0 && l - mn > 0) {
    for (var i = 0; i < 3; i++) {
      c[i] = l + (c[i] - l) * l / (l - mn);
    }
  }
  if (mx > 1 && mx - l > 0) {
    for (var i = 0; i < 3; i++) {
      c[i] = l + (c[i] - l) * (1 - l) / (mx - l);
    }
  }
  return c;
}

List<double> _setLum(List<double> c, double l) {
  final d = l - _lum(c[0], c[1], c[2]);
  return _clipColor([c[0] + d, c[1] + d, c[2] + d]);
}

List<double> _setSat(List<double> c, double s) {
  final out = <double>[0, 0, 0];
  var imax = 0, imin = 0;
  for (var i = 1; i < 3; i++) {
    if (c[i] > c[imax]) imax = i;
    if (c[i] < c[imin]) imin = i;
  }
  if (c[imax] == c[imin]) return out;
  final imid = 3 - imax - imin;
  out[imid] = (c[imid] - c[imin]) * s / (c[imax] - c[imin]);
  out[imax] = s;
  out[imin] = 0;
  return out;
}

/// Blend function on straight (non-premultiplied) channel values in 0..1.
/// [s] is the source (layer being painted), [b] the backdrop. Returns the
/// blended color B(cb, cs) per channel; the caller applies alpha compositing.
///
/// [PixBlend.dissolve] and [PixBlend.behind] return the source color: their
/// visible effect is in compositing (see [dissolveKeeps] and the raster's
/// behind handling), not in the color function.
List<double> blendChannels(PixBlend mode, List<double> s, List<double> b) {
  switch (mode) {
    case PixBlend.normal:
    case PixBlend.dissolve:
    case PixBlend.behind:
      return [s[0], s[1], s[2]];
    case PixBlend.multiply:
      return _sep(s, b, _multiply);
    case PixBlend.screen:
      return _sep(s, b, _screen);
    case PixBlend.overlay:
      return _sep(s, b, _overlay);
    case PixBlend.darken:
      return _sep(s, b, (cb, cs) => math.min(cb, cs));
    case PixBlend.lighten:
      return _sep(s, b, (cb, cs) => math.max(cb, cs));
    case PixBlend.colorDodge:
      return _sep(s, b, _colorDodge);
    case PixBlend.colorBurn:
      return _sep(s, b, _colorBurn);
    case PixBlend.hardLight:
      return _sep(s, b, _hardLight);
    case PixBlend.softLight:
      return _sep(s, b, _softLight);
    case PixBlend.difference:
      return _sep(s, b, (cb, cs) => (cb - cs).abs());
    case PixBlend.exclusion:
      return _sep(s, b, (cb, cs) => cb + cs - 2 * cb * cs);
    case PixBlend.add:
      return _sep(s, b, _linearDodge);
    case PixBlend.linearBurn:
      return _sep(s, b, _linearBurn);
    case PixBlend.vividLight:
      return _sep(s, b, _vividLight);
    case PixBlend.linearLight:
      return _sep(s, b, _linearLight);
    case PixBlend.pinLight:
      return _sep(s, b, _pinLight);
    case PixBlend.hardMix:
      return _sep(s, b, _hardMix);
    case PixBlend.subtract:
      return _sep(s, b, (cb, cs) => _clamp01(cb - cs));
    case PixBlend.divide:
      return _sep(s, b, _divide);
    case PixBlend.darkerColor:
      return _sum(s) < _sum(b) ? [s[0], s[1], s[2]] : [b[0], b[1], b[2]];
    case PixBlend.lighterColor:
      return _sum(s) > _sum(b) ? [s[0], s[1], s[2]] : [b[0], b[1], b[2]];
    case PixBlend.hue:
      return _clamped(_setLum(_setSat(s, _sat(b[0], b[1], b[2])), _lum(b[0], b[1], b[2])));
    case PixBlend.saturation:
      return _clamped(_setLum(_setSat(b, _sat(s[0], s[1], s[2])), _lum(b[0], b[1], b[2])));
    case PixBlend.color:
      return _clamped(_setLum(s, _lum(b[0], b[1], b[2])));
    case PixBlend.luminosity:
      return _clamped(_setLum(b, _lum(s[0], s[1], s[2])));
  }
}

/// Deterministic per-pixel threshold for [PixBlend.dissolve]. Returns true if
/// the source pixel at (x, y) should be kept at coverage [alpha] (0..1). The
/// compositor should use this instead of a fractional alpha for dissolve.
bool dissolveKeeps(int x, int y, double alpha) {
  if (alpha >= 1) return true;
  if (alpha <= 0) return false;
  final h = ((x * 73856093) ^ (y * 19349663)) & 0xFFFF;
  return (h + 0.5) / 65536.0 < alpha;
}

List<double> _clamped(List<double> c) =>
    [_clamp01(c[0]), _clamp01(c[1]), _clamp01(c[2])];

List<double> _sep(
    List<double> s, List<double> b, double Function(double, double) f) {
  return [f(b[0], s[0]), f(b[1], s[1]), f(b[2], s[2])];
}

double _sum(List<double> c) => c[0] + c[1] + c[2];
