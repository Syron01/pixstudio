import 'dart:math' as math;
import 'dart:ui' as ui;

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
  add,
}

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
};

double _lum(double r, double g, double b) => 0.3 * r + 0.59 * g + 0.11 * b;

double _sat(double r, double g, double b) {
  final mx = r > g ? (r > b ? r : b) : (g > b ? g : b);
  final mn = r < g ? (r < b ? r : b) : (g < b ? g : b);
  return mx - mn;
}

List<double> _clipColor(List<double> c) {
  final l = _lum(c[0], c[1], c[2]);
  final mn = c[0] < c[1] ? (c[0] < c[2] ? c[0] : c[2]) : (c[1] < c[2] ? c[1] : c[2]);
  final mx = c[0] > c[1] ? (c[0] > c[2] ? c[0] : c[2]) : (c[1] > c[2] ? c[1] : c[2]);
  if (mn < 0) {
    for (var i = 0; i < 3; i++) {
      c[i] = l + (c[i] - l) * l / (l - mn);
    }
  }
  if (mx > 1) {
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
  final out = List<double>.filled(3, 0);
  var mn = 0, mx = 0;
  if (c[1] < c[mn]) mn = 1;
  if (c[2] < c[mn]) mn = 2;
  if (c[1] > c[mx]) mx = 1;
  if (c[2] > c[mx]) mx = 2;
  if (mx == mn) return out;
  final mid = 3 - mn - mx;
  out[mn] = 0;
  out[mx] = s;
  out[mid] = (c[mid] - c[mn]) * s / (c[mx] - c[mn]);
  return out;
}

/// Separable / non-separable blend function on straight (non-premultiplied)
/// channel values in 0..1. [s] source, [b] backdrop.
List<double> blendChannels(PixBlend mode, List<double> s, List<double> b) {
  switch (mode) {
    case PixBlend.normal:
      return s;
    case PixBlend.multiply:
      return [s[0] * b[0], s[1] * b[1], s[2] * b[2]];
    case PixBlend.screen:
      return [
        s[0] + b[0] - s[0] * b[0],
        s[1] + b[1] - s[1] * b[1],
        s[2] + b[2] - s[2] * b[2],
      ];
    case PixBlend.overlay:
      return [
        _overlay(b[0], s[0]),
        _overlay(b[1], s[1]),
        _overlay(b[2], s[2]),
      ];
    case PixBlend.darken:
      return [
        s[0] < b[0] ? s[0] : b[0],
        s[1] < b[1] ? s[1] : b[1],
        s[2] < b[2] ? s[2] : b[2],
      ];
    case PixBlend.lighten:
      return [
        s[0] > b[0] ? s[0] : b[0],
        s[1] > b[1] ? s[1] : b[1],
        s[2] > b[2] ? s[2] : b[2],
      ];
    case PixBlend.colorDodge:
      return [_dodge(b[0], s[0]), _dodge(b[1], s[1]), _dodge(b[2], s[2])];
    case PixBlend.colorBurn:
      return [_burn(b[0], s[0]), _burn(b[1], s[1]), _burn(b[2], s[2])];
    case PixBlend.hardLight:
      return [
        _overlay(s[0], b[0]),
        _overlay(s[1], b[1]),
        _overlay(s[2], b[2]),
      ];
    case PixBlend.softLight:
      return [
        _softLight(b[0], s[0]),
        _softLight(b[1], s[1]),
        _softLight(b[2], s[2]),
      ];
    case PixBlend.difference:
      return [
        (s[0] - b[0]).abs(),
        (s[1] - b[1]).abs(),
        (s[2] - b[2]).abs(),
      ];
    case PixBlend.exclusion:
      return [
        s[0] + b[0] - 2 * s[0] * b[0],
        s[1] + b[1] - 2 * s[1] * b[1],
        s[2] + b[2] - 2 * s[2] * b[2],
      ];
    case PixBlend.add:
      return [
        (s[0] + b[0]).clamp(0, 1),
        (s[1] + b[1]).clamp(0, 1),
        (s[2] + b[2]).clamp(0, 1),
      ];
    case PixBlend.hue:
      return _setLum(_setSat(s, _sat(b[0], b[1], b[2])), _lum(b[0], b[1], b[2]));
    case PixBlend.saturation:
      return _setLum(_setSat(b, _sat(s[0], s[1], s[2])), _lum(b[0], b[1], b[2]));
    case PixBlend.color:
      return _setLum(s, _lum(b[0], b[1], b[2]));
    case PixBlend.luminosity:
      return _setLum(b, _lum(s[0], s[1], s[2]));
  }
}

double _overlay(double b, double s) =>
    b <= 0.5 ? 2 * s * b : 1 - 2 * (1 - s) * (1 - b);

double _dodge(double b, double s) => s >= 1 ? 1 : (b / (1 - s)).clamp(0, 1);

double _burn(double b, double s) => s <= 0 ? 0 : 1 - ((1 - b) / s).clamp(0, 1);

double _softLight(double b, double s) {
  if (s <= 0.5) return b - (1 - 2 * s) * b * (1 - b);
  final d = b <= 0.25 ? ((16 * b - 12) * b + 4) * b : _sqrt(b);
  return b + (2 * s - 1) * (d - b);
}

double _sqrt(double x) => math.sqrt(x);