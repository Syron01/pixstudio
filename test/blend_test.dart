import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:pixstudio/core/blend.dart';

void expectRgb(List<double> actual, List<double> expected) {
  expect(actual.length, 3);
  for (var i = 0; i < 3; i++) {
    expect(actual[i], closeTo(expected[i], 1e-6), reason: 'channel $i');
  }
}

List<double> blend(PixBlend m, double cb, double cs) =>
    blendChannels(m, [cs, cs, cs], [cb, cb, cb]);

void main() {
  test('enum has 28 modes and existing indices are unchanged', () {
    expect(PixBlend.values.length, 28);
    expect(PixBlend.normal.index, 0);
    expect(PixBlend.luminosity.index, 15);
    expect(PixBlend.add.index, 16);
  });

  test('every mode has a Flutter preview mapping', () {
    for (final m in PixBlend.values) {
      expect(pixBlendToUi.containsKey(m), isTrue, reason: m.name);
    }
  });

  test('normal, dissolve and behind return the source color', () {
    for (final m in [PixBlend.normal, PixBlend.dissolve, PixBlend.behind]) {
      expectRgb(blendChannels(m, [0.2, 0.5, 0.9], [0.9, 0.4, 0.1]),
          [0.2, 0.5, 0.9]);
    }
  });

  test('separable formulas', () {
    expect(blend(PixBlend.multiply, 0.5, 0.5)[0], closeTo(0.25, 1e-9));
    expect(blend(PixBlend.screen, 0.5, 0.5)[0], closeTo(0.75, 1e-9));
    expect(blend(PixBlend.darken, 0.3, 0.6)[0], closeTo(0.3, 1e-9));
    expect(blend(PixBlend.lighten, 0.3, 0.6)[0], closeTo(0.6, 1e-9));
    expect(blend(PixBlend.difference, 0.7, 0.2)[0], closeTo(0.5, 1e-9));
    expect(blend(PixBlend.exclusion, 0.5, 0.5)[0], closeTo(0.5, 1e-9));
    expect(blend(PixBlend.add, 0.6, 0.7)[0], closeTo(1, 1e-9));
    expect(blend(PixBlend.subtract, 0.7, 0.2)[0], closeTo(0.5, 1e-9));
    expect(blend(PixBlend.subtract, 0.2, 0.7)[0], closeTo(0, 1e-9));
  });

  test('overlay and hard light', () {
    // overlay(cb=0.25, cs=0.5): cb <= 0.5 -> 2*cb*cs
    expect(blend(PixBlend.overlay, 0.25, 0.5)[0], closeTo(0.25, 1e-9));
    // overlay(cb=0.75, cs=0.25): cb > 0.5 -> screen(cs, 2cb-1)
    expect(blend(PixBlend.overlay, 0.75, 0.25)[0], closeTo(0.625, 1e-9));
    // hardLight(cb=0.25, cs=0.75): cs > 0.5 -> screen(cb, 2cs-1)
    expect(blend(PixBlend.hardLight, 0.25, 0.75)[0], closeTo(0.625, 1e-9));
    // hardLight(cb=0.25, cs=0.25): cs <= 0.5 -> 2*cb*cs
    expect(blend(PixBlend.hardLight, 0.25, 0.25)[0], closeTo(0.125, 1e-9));
  });

  test('dodge and burn', () {
    expect(blend(PixBlend.colorDodge, 0.5, 0.5)[0], closeTo(1, 1e-9));
    expect(blend(PixBlend.colorDodge, 0, 0.5)[0], closeTo(0, 1e-9));
    expect(blend(PixBlend.colorDodge, 0.3, 1)[0], closeTo(1, 1e-9));
    expect(blend(PixBlend.colorBurn, 0.5, 0.5)[0], closeTo(0, 1e-9));
    expect(blend(PixBlend.colorBurn, 0.8, 0.5)[0], closeTo(0.6, 1e-9));
    expect(blend(PixBlend.colorBurn, 1, 0.5)[0], closeTo(1, 1e-9));
    expect(blend(PixBlend.linearBurn, 0.6, 0.7)[0], closeTo(0.3, 1e-9));
    expect(blend(PixBlend.linearBurn, 0.2, 0.3)[0], closeTo(0, 1e-9));
  });

  test('soft light matches W3C at a known point', () {
    // cs <= 0.5: cb - (1-2cs)*cb*(1-cb) = 0.5 - 0*... with cs=0.5 -> cb
    expect(blend(PixBlend.softLight, 0.4, 0.5)[0], closeTo(0.4, 1e-9));
    // cs > 0.5, cb > 0.25: cb + (2cs-1)*(sqrt(cb)-cb)
    expect(blend(PixBlend.softLight, 0.25, 0.75)[0],
        closeTo(0.25 + 0.5 * (0.5 - 0.25), 1e-9));
  });

  test('vivid, linear, pin and hard mix', () {
    expect(blend(PixBlend.vividLight, 0.5, 0.25)[0], closeTo(0, 1e-9));
    expect(blend(PixBlend.vividLight, 0.5, 0.75)[0], closeTo(1, 1e-9));
    expect(blend(PixBlend.linearLight, 0.6, 0.4)[0], closeTo(0.4, 1e-9));
    expect(blend(PixBlend.linearLight, 0.5, 0.75)[0], closeTo(1, 1e-9));
    expect(blend(PixBlend.pinLight, 0.3, 0.8)[0], closeTo(0.6, 1e-9));
    expect(blend(PixBlend.pinLight, 0.7, 0.2)[0], closeTo(0.4, 1e-9));
    expect(blend(PixBlend.hardMix, 0.6, 0.5)[0], closeTo(1, 1e-9));
    expect(blend(PixBlend.hardMix, 0.3, 0.3)[0], closeTo(0, 1e-9));
  });

  test('divide', () {
    expect(blend(PixBlend.divide, 0.25, 0.5)[0], closeTo(0.5, 1e-9));
    expect(blend(PixBlend.divide, 0.5, 0)[0], closeTo(1, 1e-9));
    expect(blend(PixBlend.divide, 0, 0.5)[0], closeTo(0, 1e-9));
  });

  test('darker and lighter color pick whole colors by channel sum', () {
    expectRgb(
        blendChannels(PixBlend.darkerColor, [0.9, 0.1, 0.1], [0.2, 0.3, 0.3]),
        [0.2, 0.3, 0.3]);
    expectRgb(
        blendChannels(PixBlend.lighterColor, [0.9, 0.1, 0.1], [0.2, 0.3, 0.3]),
        [0.9, 0.1, 0.1]);
  });

  test('color keeps backdrop luminosity (W3C SetLum with clipping)', () {
    final out = blendChannels(PixBlend.color, [1, 0, 0], [0.5, 0.5, 0.5]);
    expectRgb(out, [1, 0.5 - 0.3 * 0.5 / 0.7, 0.5 - 0.3 * 0.5 / 0.7]);
    expect(_lumOf(out), closeTo(0.5, 1e-6));
  });

  test('hue, saturation and luminosity on gray backdrop', () {
    // Gray backdrop has zero saturation: saturation mode yields gray.
    final sat = blendChannels(PixBlend.saturation, [1, 0, 0], [0.5, 0.5, 0.5]);
    expectRgb(sat, [0.5, 0.5, 0.5]);
    // Luminosity takes source luminance onto backdrop colour.
    final lum = blendChannels(PixBlend.luminosity, [0.5, 0.5, 0.5], [1, 0, 0]);
    expect(_lumOf(lum), closeTo(0.5, 1e-6));
  });

  test('dissolve threshold keeps about alpha fraction of pixels', () {
    var kept = 0;
    const n = 100;
    for (var x = 0; x < n; x++) {
      for (var y = 0; y < n; y++) {
        if (dissolveKeeps(x, y, 0.3)) kept++;
      }
    }
    expect(kept / (n * n), closeTo(0.3, 0.03));
    expect(dissolveKeeps(0, 0, 0), isFalse);
    expect(dissolveKeeps(0, 0, 1), isTrue);
  });

  test('all modes stay in range for random inputs', () {
    final rnd = math.Random(42);
    for (final m in PixBlend.values) {
      for (var i = 0; i < 300; i++) {
        final s = [rnd.nextDouble(), rnd.nextDouble(), rnd.nextDouble()];
        final b = [rnd.nextDouble(), rnd.nextDouble(), rnd.nextDouble()];
        for (final v in blendChannels(m, s, b)) {
          expect(v.isNaN, isFalse, reason: m.name);
          expect(v, inInclusiveRange(0, 1), reason: m.name);
        }
      }
    }
  });
}

double _lumOf(List<double> c) => 0.3 * c[0] + 0.59 * c[1] + 0.11 * c[2];
