import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:pixstudio/core/blend.dart';
import 'package:pixstudio/core/colorx.dart';
import 'package:pixstudio/core/raster.dart';
import 'package:pixstudio/core/stroke.dart';
import 'package:pixstudio/engine/brush.dart';
import 'package:pixstudio/engine/dabs.dart';
import 'package:pixstudio/engine/document.dart';
import 'package:pixstudio/engine/fill.dart';
import 'package:pixstudio/engine/filters.dart';
import 'package:pixstudio/engine/selection.dart';
import 'package:pixstudio/engine/transform.dart';

void main() {
  test('raster src-over compositing', () {
    final dst = Raster(4, 4);
    dst.setPixel(1, 1, 255, 0, 0, 255);
    dst.blendPixel(1, 1, 0, 0, 255, 128);
    final i = dst.idx(1, 1);
    expect(dst.bytes[i + 3], 255);
    expect(dst.bytes[i], lessThan(200));
    expect(dst.bytes[i + 2], greaterThan(50));
  });

  test('raster erase reduces alpha', () {
    final r = Raster(4, 4);
    r.setPixel(0, 0, 10, 20, 30, 255);
    r.blendPixel(0, 0, 0, 0, 0, 255, erase: true);
    expect(r.bytes[r.idx(0, 0) + 3], 0);
  });

  test('blend modes stay in range', () {
    for (final m in PixBlend.values) {
      final out = blendChannels(m, [0.2, 0.5, 0.9], [0.9, 0.4, 0.1]);
      for (final v in out) {
        expect(v, inInclusiveRange(0, 1));
      }
    }
  });

  test('hsv roundtrip', () {
    final hsv = ColorX.rgbToHsv(200, 100, 50);
    final rgb = ColorX.hsvToRgb(hsv[0], hsv[1], hsv[2]);
    expect(rgb[0], closeTo(200, 1));
    expect(rgb[1], closeTo(100, 1));
    expect(rgb[2], closeTo(50, 1));
  });

  test('hex parse', () {
    final c = ColorX.fromHex('#F6C9D4')!;
    expect((c.r * 255).round(), 0xF6);
    expect(ColorX.toHex(c), '#F6C9D4');
  });

  test('stabilizer smooths jitter', () {
    final s = Stabilizer(5);
    var last = s.feed(const StrokePoint(0, 0));
    var maxJump = 0.0;
    for (var i = 1; i < 40; i++) {
      final p = s.feed(StrokePoint(i * 2.0, (i % 2) * 6.0));
      maxJump = (p.y - last.y).abs() > maxJump ? (p.y - last.y).abs() : maxJump;
      last = p;
    }
    expect(maxJump, lessThan(6));
  });

  test('resample spacing', () {
    final pts = [const StrokePoint(0, 0), const StrokePoint(100, 0)];
    final out = resample(pts, 10);
    expect(out.length, greaterThanOrEqualTo(10));
    for (var i = 1; i < out.length - 1; i++) {
      final d = (out[i].x - out[i - 1].x).abs();
      expect(d, closeTo(10, 0.01));
    }
  });

  test('flood fill contiguous', () {
    final r = Raster(8, 8);
    for (var y = 0; y < 8; y++) {
      for (var x = 0; x < 8; x++) {
        r.setPixel(x, y, 255, 255, 255, 255);
      }
    }
    r.setPixel(4, 4, 0, 0, 0, 255);
    final job = FillJob(Uint8List.fromList(r.bytes), 8, 8, 0, 0,
        0xFF00FF00, 10, true);
    final res = runFill(job);
    expect(res.bytes[(0 * 8 + 0) * 4 + 1], 255);
    expect(res.bytes[(4 * 8 + 4) * 4 + 1], 0);
  });

  test('flood fill global', () {
    final r = Raster(4, 4);
    r.setPixel(0, 0, 255, 0, 0, 255);
    r.setPixel(3, 3, 255, 0, 0, 255);
    final job = FillJob(Uint8List.fromList(r.bytes), 4, 4, 0, 0,
        0xFF0000FF, 0, false);
    final res = runFill(job);
    expect(res.bytes[(3 * 4 + 3) * 4 + 2], 255);
  });

  test('filters invert and grayscale', () {
    final bytes = Uint8List.fromList([10, 20, 30, 255]);
    final inv = runFilter(FilterJob(bytes, 1, 1, 'invert', {}));
    expect(inv[0], 245);
    final gray = runFilter(
        FilterJob(Uint8List.fromList([10, 20, 30, 255]), 1, 1, 'grayscale', {}));
    expect(gray[0], gray[1]);
    expect(gray[1], gray[2]);
  });

  test('blur preserves alpha and smooths', () {
    final r = Raster(16, 16);
    for (var x = 0; x < 8; x++) {
      for (var y = 0; y < 16; y++) {
        r.setPixel(x, y, 0, 0, 0, 255);
      }
    }
    final out = runFilter(FilterJob(Uint8List.fromList(r.bytes), 16, 16,
        'blur', {'radius': 2}));
    expect(out[(8 * 16 + 8) * 4 + 3], greaterThan(0));
    expect(out[(8 * 16 + 8) * 4 + 3], lessThan(255));
  });

  test('selection masks', () {
    final m = rectMask(10, 10, const Rect.fromLTWH(2, 2, 4, 4));
    expect(m.bytes[m.idx(3, 3) + 3], 255);
    expect(m.bytes[m.idx(0, 0) + 3], 0);
    invertMask(m);
    expect(m.bytes[m.idx(0, 0) + 3], 255);
    final e = ellipseMask(10, 10, const Rect.fromLTWH(0, 0, 10, 10));
    expect(e.bytes[e.idx(5, 5) + 3], 255);
    expect(e.bytes[e.idx(0, 0) + 3], 0);
    final p = polygonMask(10, 10, const [
      Offset(1, 1),
      Offset(8, 1),
      Offset(8, 8),
      Offset(1, 8),
    ]);
    expect(p.bytes[p.idx(4, 4) + 3], 255);
    expect(maskBounds(p).width, 8);
  });

  test('affine translate and scale', () {
    final r = Raster(8, 8);
    r.setPixel(2, 2, 255, 255, 255, 255);
    final moved = const Affine.identity().translate(2, 2).apply(r);
    expect(moved.bytes[moved.idx(4, 4) + 3], 255);
    expect(moved.bytes[moved.idx(2, 2) + 3], 0);
  });

  test('dab generation deterministic and spaced', () {
    final brush = brushById('dip_hard');
    final pts = [const StrokePoint(10, 10, 0.8), const StrokePoint(110, 10, 0.8)];
    final a = generateDabs(pts, brush, 20, 1, 0xFF000000, seed: 7);
    final b = generateDabs(pts, brush, 20, 1, 0xFF000000, seed: 7);
    expect(a.length, b.length);
    expect(a.length, greaterThan(5));
    for (var i = 0; i < a.length; i++) {
      expect(a[i].x, b[i].x);
      expect(a[i].opacity, b[i].opacity);
    }
  });

  test('stamp dabs paints and erases', () {
    final layer = Raster(64, 64);
    final brush = brushById('dip_hard');
    final dabs = generateDabs(
        [const StrokePoint(10, 32, 1), const StrokePoint(54, 32, 1)],
        brush, 12, 1, 0xFF202020);
    final rect = stampDabs(layer, dabs, brush);
    expect(rect.width, greaterThan(30));
    expect(layer.bytes[layer.idx(32, 32) + 3], greaterThan(200));
    final eraser = brushById('eraser_hard');
    final ed = generateDabs(
        [const StrokePoint(32, 32, 1)], eraser, 20, 1, 0);
    stampDabs(layer, ed, eraser);
    expect(layer.bytes[layer.idx(32, 32) + 3], lessThan(40));
  });

  test('undo restores pixels and structure', () {
    final doc = PaintDocument(
        width: 8,
        height: 8,
        frames: [
          Frame(layers: [
            PaintLayer(id: 'a', name: 'A', raster: Raster(8, 8)),
          ])
        ]);
    final stack = UndoStack();
    stack.push(UndoStack.capture(doc, changedLayers: ['a']));
    doc.activeLayer.raster.setPixel(1, 1, 9, 9, 9, 255);
    doc.activeLayer.bump();
    expect(stack.canUndo, true);
    stack.undo(doc);
    expect(doc.activeLayer.raster.bytes[doc.activeLayer.raster.idx(1, 1) + 3], 0);
    expect(stack.canRedo, true);
    stack.redo(doc);
    expect(doc.activeLayer.raster.bytes[doc.activeLayer.raster.idx(1, 1) + 3], 255);
  });

  test('undo budget evicts oldest', () {
    final doc = PaintDocument(
        width: 4,
        height: 4,
        frames: [
          Frame(layers: [
            PaintLayer(id: 'a', name: 'A', raster: Raster(4, 4)),
          ])
        ]);
    final stack = UndoStack(budgetBytes: 4 * 4 * 4 * 2);
    for (var i = 0; i < 6; i++) {
      stack.push(UndoStack.capture(doc, changedLayers: ['a']));
    }
    expect(stack.undoCount, lessThanOrEqualTo(3));
  });

  test('brush catalog coverage', () {
    expect(kBrushCatalog.length, greaterThanOrEqualTo(60));
    final cats = kBrushCatalog.map((b) => b.category).toSet();
    expect(cats.length, BrushCategory.values.length);
    for (final b in kBrushCatalog) {
      final s = getSprite(b, 16);
      expect(s.alpha.length, s.size * s.size);
    }
  });
}