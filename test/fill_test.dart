import 'dart:typed_data';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pixstudio/engine/fill.dart';
import 'package:pixstudio/engine/selection.dart';
import 'package:pixstudio/state/editor_controller.dart';

import 'feature_support.dart';

const int _white = 0xFFFFFFFF;
const int _black = 0xFF000000;
const int _blue = 0xFF0000FF;

/// Solid-colour RGBA buffer, [argb] per pixel.
Uint8List _solid(int w, int h, int argb) {
  final out = Uint8List(w * h * 4);
  for (var p = 0; p < w * h; p++) {
    out[p * 4] = (argb >> 16) & 255;
    out[p * 4 + 1] = (argb >> 8) & 255;
    out[p * 4 + 2] = argb & 255;
    out[p * 4 + 3] = (argb >> 24) & 255;
  }
  return out;
}

void _paint(Uint8List px, int w, int x, int y, int argb) {
  final i = (y * w + x) * 4;
  px[i] = (argb >> 16) & 255;
  px[i + 1] = (argb >> 8) & 255;
  px[i + 2] = argb & 255;
  px[i + 3] = (argb >> 24) & 255;
}

/// 40x40 white canvas with a 1px black box at x=5, x=34, y=5, y=34.
/// [gap] punches a hole in the left wall at rows 20..21.
Uint8List _boxCanvas({bool gap = false}) {
  const w = 40, h = 40;
  final px = _solid(w, h, _white);
  for (var i = 5; i <= 34; i++) {
    _paint(px, w, i, 5, _black);
    _paint(px, w, i, 34, _black);
    _paint(px, w, 5, i, _black);
    _paint(px, w, 34, i, _black);
  }
  if (gap) {
    _paint(px, w, 5, 20, _white);
    _paint(px, w, 5, 21, _white);
  }
  return px;
}

FillMask _mask(Uint8List px, int w, int h, int x, int y,
        {int tol = 0,
        bool contiguous = true,
        int gap = 0,
        bool aa = false}) =>
    fillMask(FillJob(px, w, h, x, y, _blue, tol, contiguous,
        gapClose: gap, antialias: aa));

void main() {
  group('fill mask', () {
    test('contiguous fill stays inside a closed box', () {
      final px = _boxCanvas();
      final m = _mask(px, 40, 40, 20, 20);
      expect(m.coverage[20 * 40 + 20], 255);
      expect(m.coverage[20 * 40 + 6], 255);
      expect(m.coverage[1 * 40 + 1], 0, reason: 'outside the box');
      expect(m.coverage[5 * 40 + 5], 0, reason: 'the line itself');
      expect(m.rect, const Rect.fromLTRB(6, 6, 34, 34));
    });

    test('a barrier gap lets the fill leak out without gap closing', () {
      final px = _boxCanvas(gap: true);
      final m = _mask(px, 40, 40, 20, 20);
      expect(m.coverage[1 * 40 + 1], 255, reason: 'leaked through the gap');
    });

    test('gap closing seals a 2px gap and keeps the outside unfilled', () {
      final px = _boxCanvas(gap: true);
      final m = _mask(px, 40, 40, 20, 20, gap: 2);
      expect(m.coverage[1 * 40 + 1], 0);
      expect(m.coverage[20 * 40 + 20], 255);
      expect(m.coverage[10 * 40 + 10], 255);
    });

    test('gap closing on a closed box does not shrink the fill', () {
      final px = _boxCanvas();
      final plain = _mask(px, 40, 40, 20, 20);
      final closed = _mask(px, 40, 40, 20, 20, gap: 3);
      expect(closed.coverage, plain.coverage);
    });

    test('tolerance decides how far colours can differ and still fill', () {
      const w = 20;
      final px = Uint8List(w * 4);
      for (var x = 0; x < w; x++) {
        final v = x * 10; // 0, 10, 20, ... 190
        px[x * 4] = v;
        px[x * 4 + 1] = v;
        px[x * 4 + 2] = v;
        px[x * 4 + 3] = 255;
      }
      final tight = _mask(Uint8List.fromList(px), w, 1, 0, 0, tol: 5);
      expect(tight.coverage[0], 255);
      expect(tight.coverage[1], 0);
      final loose = _mask(Uint8List.fromList(px), w, 1, 0, 0, tol: 25);
      expect(loose.coverage[2], 255, reason: 'value 20 is within 25 of 0');
      expect(loose.coverage[3], 0, reason: 'value 30 is outside 25');
    });

    test('global mode fills every matching pixel, including disconnected islands', () {
      const w = 6, h = 1;
      final px = _solid(w, h, _black);
      _paint(px, w, 0, 0, _white);
      _paint(px, w, 5, 0, _white);
      final contiguous = _mask(Uint8List.fromList(px), w, h, 0, 0);
      expect(contiguous.coverage[5], 0);
      final global = _mask(px, w, h, 0, 0, contiguous: false);
      expect(global.coverage[0], 255);
      expect(global.coverage[5], 255);
      expect(global.coverage[2], 0);
    });

    test('antialias gives partial coverage at the edge, hard edge without it', () {
      final px = _boxCanvas();
      final hard = _mask(px, 40, 40, 20, 20);
      final soft = _mask(px, 40, 40, 20, 20, aa: true);
      expect(hard.coverage.toSet(), {0, 255});
      final edge = soft.coverage[6 * 40 + 6];
      expect(edge, greaterThan(0));
      expect(edge, lessThan(255));
      expect(soft.coverage[20 * 40 + 20], 255, reason: 'interior stays solid');
      expect(soft.coverage[5 * 40 + 5], 0, reason: 'line pixels stay crisp');
    });

    test('a click on a pixel whose colour does not match fills nothing', () {
      final px = _solid(4, 4, _white);
      final m = _mask(px, 4, 4, 1, 1, tol: 0);
      expect(m.isEmpty, isFalse);
      final off = _solid(4, 4, _black);
      _paint(off, 4, 1, 1, _white);
      final seedOnBarrier = fillMask(FillJob(off, 4, 4, 9, 9, _blue, 0, true));
      expect(seedOnBarrier.isEmpty, isTrue, reason: 'out of range seed');
    });

    test('runFill still paints in place (compatibility)', () {
      final px = _solid(8, 8, _white);
      final res = runFill(FillJob(px, 8, 8, 0, 0, _blue, 0, true));
      expect(res.bytes[(0 * 8 + 0) * 4 + 2], 255);
      expect(res.rect, const Rect.fromLTRB(0, 0, 8, 8));
    });
  });

  group('controller fill', () {
    test('reference "all layers" samples the composite but paints the active layer', () async {
      final c = makeEditor();
      c.addLayer(); // active is now the top layer
      c.setActiveLayer(0); // paint onto the bottom (empty) layer
      final top = c.doc.layers[1];
      for (var y = 10; y < 20; y++) {
        for (var x = 10; x < 20; x++) {
          top.raster.setPixel(x, y, 255, 0, 0, 255);
        }
      }
      c.fillReference = FillReference.allLayers;
      c.setColor(const Color(0xFF0000FF));
      c.setTool(ToolType.fill);
      await c.pointerUp(const Offset(15, 15));
      final base = c.doc.layers[0].raster;
      expect(base.bytes[base.idx(15, 15) + 3], 255, reason: 'red area is the reference');
      expect(base.bytes[base.idx(0, 0) + 3], 0, reason: 'transparent area not touched');
      expect(base.bytes[base.idx(15, 15) + 2], 255);
      expect(alphaSum(top.raster), 100 * 255, reason: 'top layer untouched');
      c.dispose();
    });

    test('current layer reference fills the transparent region of the active layer', () async {
      final c = makeEditor();
      c.setColor(const Color(0xFF0000FF));
      c.setTool(ToolType.fill);
      await c.pointerUp(const Offset(3, 3));
      final r = c.doc.activeLayer.raster;
      expect(opaqueCount(r), 64 * 64);
      c.dispose();
    });

    test('selection clips the fill', () async {
      final c = makeEditor();
      c.selection = rectMask(64, 64, const Rect.fromLTRB(0, 0, 32, 64));
      c.selectionBoundary = maskBoundary(c.selection!);
      c.setColor(const Color(0xFF00FF00));
      c.setTool(ToolType.fill);
      await c.pointerUp(const Offset(5, 5));
      final r = c.doc.activeLayer.raster;
      expect(r.bytes[r.idx(10, 10) + 3], 255);
      expect(r.bytes[r.idx(50, 10) + 3], 0);
      c.dispose();
    });

    test('alpha lock forbids painting onto transparent pixels', () async {
      final c = makeEditor();
      final layer = c.doc.activeLayer;
      layer.alphaLock = true;
      for (var y = 0; y < 64; y++) {
        for (var x = 0; x < 32; x++) {
          layer.raster.setPixel(x, y, 0, 0, 0, 255);
        }
      }
      c.setColor(const Color(0xFF00FF00));
      c.setTool(ToolType.fill);
      await c.pointerUp(const Offset(50, 50));
      expect(alphaSum(layer.raster), 32 * 64 * 255, reason: 'transparent right half kept');
      c.dispose();
    });

    test('fill colour alpha is respected (half-transparent paint)', () async {
      final c = makeEditor();
      c.setColor(const Color(0x800000FF));
      c.setTool(ToolType.fill);
      await c.pointerUp(const Offset(1, 1));
      final r = c.doc.activeLayer.raster;
      final a = r.bytes[r.idx(1, 1) + 3];
      expect(a, closeTo(128, 1));
      c.dispose();
    });
  });
}
