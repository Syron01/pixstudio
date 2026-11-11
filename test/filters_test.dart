import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pixstudio/engine/filters.dart';

Uint8List _solid(int w, int h, int r, int g, int b, [int a = 255]) {
  final px = Uint8List(w * h * 4);
  for (var i = 0; i < px.length; i += 4) {
    px[i] = r;
    px[i + 1] = g;
    px[i + 2] = b;
    px[i + 3] = a;
  }
  return px;
}

Uint8List _random(int w, int h, int seed) {
  final rnd = math.Random(seed);
  final px = Uint8List(w * h * 4);
  for (var i = 0; i < px.length; i++) {
    px[i] = rnd.nextInt(256);
  }
  return px;
}

Uint8List _run(Uint8List px, int w, int h, String name,
        [Map<String, double> params = const {}]) =>
    runFilter(FilterJob(Uint8List.fromList(px), w, h, name, params));

/// Left half black, right half white, RGB only.
Uint8List _step(int w, int h) {
  final px = Uint8List(w * h * 4);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final o = (y * w + x) * 4;
      final v = x < w ~/ 2 ? 0 : 255;
      px[o] = v;
      px[o + 1] = v;
      px[o + 2] = v;
      px[o + 3] = 255;
    }
  }
  return px;
}

void main() {
  const w = 17, h = 13;

  test('every registered filter runs and keeps buffer length', () {
    final src = _random(w, h, 1);
    for (final name in kFilterNames) {
      final out = _run(src, w, h, name);
      expect(out.length, src.length, reason: name);
    }
  });

  test('unknown filter name leaves pixels unchanged', () {
    final src = _random(w, h, 2);
    expect(_run(src, w, h, 'does_not_exist'), src);
  });

  test('uniform image stays uniform under blur-type filters', () {
    final src = _solid(w, h, 90, 140, 200);
    for (final name in [
      'gaussian_blur',
      'motion_blur',
      'radial_blur',
      'oil_paint',
      'unsharp_mask',
    ]) {
      final out = _run(src, w, h, name);
      for (var i = 0; i < out.length; i += 4) {
        expect(out[i], closeTo(90, 1), reason: name);
        expect(out[i + 1], closeTo(140, 1), reason: name);
        expect(out[i + 2], closeTo(200, 1), reason: name);
      }
    }
  });

  test('gaussian blur spreads a single bright pixel', () {
    final src = _solid(w, h, 0, 0, 0);
    final c = (6 * w + 8) * 4;
    src[c] = 255;
    src[c + 1] = 255;
    src[c + 2] = 255;
    final out = _run(src, w, h, 'gaussian_blur', {'radius': 2});
    expect(out[c], lessThan(255));
    expect(out[c - 4], greaterThan(0)); // left neighbour gets light
    expect(out[c + 4], greaterThan(0)); // right neighbour gets light
    expect(out[c + 3], 255); // opaque source stays opaque
  });

  test('unsharp mask with zero amount is identity', () {
    final src = _random(w, h, 3);
    final out = _run(src, w, h, 'unsharp_mask', {'amount': 0});
    expect(out, src);
  });

  test('edge detect is zero on flat areas and nonzero on a step', () {
    final flat = _run(_solid(w, h, 60, 60, 60), w, h, 'edge_detect');
    for (var i = 0; i < flat.length; i += 4) {
      expect(flat[i], 0);
    }

    final out = _run(_step(w, h), w, h, 'edge_detect');
    final mid = (6 * w + w ~/ 2) * 4; // on the edge
    expect(out[mid], greaterThan(200));
    final far = (6 * w + 1) * 4;
    expect(out[far], 0);
  });

  test('emboss is mid-grey on flat areas', () {
    final out = _run(_solid(w, h, 77, 77, 77), w, h, 'emboss');
    expect(out[(5 * w + 5) * 4], 128);
    expect(out[(5 * w + 5) * 4 + 1], 128);
  });

  test('solarize inverts only values at or above threshold', () {
    final px = Uint8List.fromList([10, 200, 130, 255]);
    final out = runFilter(FilterJob(px, 1, 1, 'solarize', {'threshold': 128}));
    expect(out[0], 10);
    expect(out[1], 55);
    expect(out[2], 125);
    expect(out[3], 255);
  });

  test('auto levels stretches a low-contrast image to full range', () {
    final px = Uint8List(w * h * 4);
    for (var p = 0; p < w * h; p++) {
      final v = 100 + (p % 50); // 100..149
      px[p * 4] = v;
      px[p * 4 + 1] = v;
      px[p * 4 + 2] = v;
      px[p * 4 + 3] = 255;
    }
    final out = runFilter(FilterJob(px, w, h, 'auto_levels', {}));
    var mn = 255, mx = 0;
    for (var p = 0; p < w * h; p++) {
      mn = math.min(mn, out[p * 4]);
      mx = math.max(mx, out[p * 4]);
    }
    expect(mn, 0);
    expect(mx, 255);
  });

  test('remove white turns white transparent and keeps black opaque', () {
    final px = Uint8List.fromList([
      255, 255, 255, 255, // white
      0, 0, 0, 255, // black
      128, 128, 128, 255, // mid grey
    ]);
    final out = runFilter(FilterJob(px, 3, 1, 'remove_white', {}));
    expect(out[3], 0);
    expect(out[7], 255);
    expect(out[4], 0); // black stays black
    expect(out[11], greaterThan(0));
    expect(out[11], lessThan(255));
    expect(out[8], lessThan(40)); // grey becomes dark, not white
  });

  test('channel shift moves red right and blue left', () {
    // 5x1: a single pure-red and pure-blue pixel both at x=2.
    final px = Uint8List(5 * 4)..fillRange(0, 5 * 4, 0);
    for (var x = 0; x < 5; x++) {
      px[x * 4 + 3] = 255;
    }
    px[2 * 4] = 255; // red at x=2
    px[2 * 4 + 2] = 255; // blue at x=2
    final out =
        runFilter(FilterJob(px, 5, 1, 'channel_shift', {'dx': 1, 'dy': 0}));
    expect(out[3 * 4], 255); // red moved right to x=3
    expect(out[2 * 4], 0);
    expect(out[1 * 4 + 2], 255); // blue moved left to x=1
    expect(out[2 * 4 + 2], 0);
  });

  test('halftone maps white to paper and black to solid ink', () {
    final white = runFilter(
        FilterJob(_solid(w, h, 255, 255, 255), w, h, 'halftone', {'cell': 4}));
    for (var i = 0; i < white.length; i += 4) {
      expect(white[i], 255);
    }
    final black = runFilter(
        FilterJob(_solid(w, h, 0, 0, 0), w, h, 'halftone', {'cell': 4}));
    for (var i = 0; i < black.length; i += 4) {
      expect(black[i], 0);
    }
  });

  test('dither with two levels yields only pure black or white', () {
    final out = _run(_random(w, h, 5), w, h, 'dither', {'levels': 2});
    for (var i = 0; i < out.length; i += 4) {
      expect(out[i] == 0 || out[i] == 255, isTrue);
      expect(out[i], out[i + 1]);
    }
  });

  test('pixel grid darkens block edges only', () {
    final src = _solid(w, h, 200, 200, 200);
    final out = _run(src, w, h, 'pixel_grid', {'size': 4, 'line': 0.5});
    expect(out[(0 * w + 0) * 4], 100); // block corner: on grid line
    expect(out[(1 * w + 1) * 4], 200); // interior: untouched
  });

  test('crosshatch produces only ink or paper', () {
    final out = _run(_random(w, h, 6), w, h, 'crosshatch', {'spacing': 4});
    for (var i = 0; i < out.length; i += 4) {
      expect(out[i] == 24 || out[i] == 255, isTrue);
    }
  });

  test('cartoon keeps colours within the posterised palette', () {
    final out = _run(_solid(w, h, 128, 128, 128), w, h, 'cartoon',
        {'levels': 4, 'edge': 0});
    // With 4 levels, 128 quantises to 170 (255/3 steps: 0, 85, 170, 255).
    expect(out[(5 * w + 5) * 4], anyOf(85, 170));
  });
}
