import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pixstudio/core/stroke.dart';
import 'package:pixstudio/engine/dabs.dart';
import 'package:pixstudio/engine/brush.dart';
import 'package:pixstudio/engine/selection.dart';
import 'package:pixstudio/state/editor_controller.dart';

import 'feature_support.dart';

double _maxSize(List<Dab> dabs) =>
    dabs.map((d) => d.size).reduce(math.max);

void main() {
  group('selection shapes', () {
    test('rectangle drag selects exactly the dragged area', () async {
      final c = makeEditor();
      c.setTool(ToolType.select);
      c.selectShape = SelectShape.rect;
      c.pointerDown(const Offset(10, 10), 1);
      c.pointerMove(const Offset(30, 20), 1);
      await c.pointerUp(const Offset(30, 20));
      expect(opaqueCount(c.selection!), 20 * 10);
      expect(c.selectionBoundary, isNotEmpty);
      c.dispose();
    });

    test('ellipse drag selects roughly pi * r^2 pixels', () async {
      final c = makeEditor();
      c.setTool(ToolType.select);
      c.selectShape = SelectShape.ellipse;
      c.pointerDown(const Offset(0, 0), 1);
      c.pointerMove(const Offset(40, 40), 1);
      await c.pointerUp(const Offset(40, 40));
      final area = opaqueCount(c.selection!);
      expect(area, closeTo(math.pi * 20 * 20, 0.05 * math.pi * 400));
      c.dispose();
    });

    test('lasso selects the polygon interior (triangle is half the box)', () async {
      final c = makeEditor();
      c.setTool(ToolType.select);
      c.selectShape = SelectShape.lasso;
      c.pointerDown(const Offset(10, 10), 1);
      c.pointerMove(const Offset(50, 10), 1);
      c.pointerMove(const Offset(30, 50), 1);
      await c.pointerUp(const Offset(30, 50));
      expect(opaqueCount(c.selection!), closeTo(800, 80));
      c.dispose();
    });

    test('magic wand selects the connected run of similar colour', () async {
      final c = makeEditor();
      final r = c.doc.activeLayer.raster;
      for (var y = 10; y < 20; y++) {
        for (var x = 10; x < 20; x++) {
          r.setPixel(x, y, 200, 30, 30, 255);
        }
      }
      // A separate, identical-looking patch that is not connected.
      for (var y = 40; y < 45; y++) {
        for (var x = 40; x < 45; x++) {
          r.setPixel(x, y, 200, 30, 30, 255);
        }
      }
      c.setTool(ToolType.select);
      c.selectShape = SelectShape.wand;
      c.wandTolerance = 10;
      c.pointerDown(const Offset(15, 15), 1);
      await c.pointerUp(const Offset(15, 15));
      expect(opaqueCount(c.selection!), 100);
      expect(c.selection!.bytes[c.selection!.idx(42, 42) + 3], 0);
      c.dispose();
    });

    test('a tap that selects nothing deselects', () async {
      final c = makeEditor();
      c.selectAll();
      expect(c.selection, isNotNull);
      c.setTool(ToolType.select);
      c.selectShape = SelectShape.rect;
      c.pointerDown(const Offset(5, 5), 1);
      await c.pointerUp(const Offset(5, 5));
      expect(c.selection, isNull);
      expect(c.selectionBoundary, isEmpty);
      c.dispose();
    });

    test('invert keeps the total pixel count and flips the selection', () async {
      final c = makeEditor();
      c.setTool(ToolType.select);
      c.selectShape = SelectShape.rect;
      c.pointerDown(const Offset(0, 0), 1);
      c.pointerMove(const Offset(16, 16), 1);
      await c.pointerUp(const Offset(16, 16));
      final inside = opaqueCount(c.selection!);
      c.invertSelection();
      expect(opaqueCount(c.selection!), 64 * 64 - inside);
      expect(c.selection!.bytes[c.selection!.idx(1, 1) + 3], 0);
      c.dispose();
    });

    test('invert with no selection selects everything', () {
      final c = makeEditor();
      c.invertSelection();
      expect(opaqueCount(c.selection!), 64 * 64);
      c.dispose();
    });

    test('deselect and clearSelection both remove the selection without touching pixels', () {
      final c = makeEditor();
      c.doc.activeLayer.raster.setPixel(3, 3, 9, 9, 9, 255);
      c.selectAll();
      c.deselect();
      expect(c.selection, isNull);
      expect(c.doc.activeLayer.raster.bytes[c.doc.activeLayer.raster.idx(3, 3) + 3], 255);
      c.selectAll();
      c.clearSelection();
      expect(c.selection, isNull);
      c.dispose();
    });

    test('delete (clear content) only erases selected pixels', () {
      final c = makeEditor();
      final r = c.doc.activeLayer.raster;
      for (var i = 3; i < r.bytes.length; i += 4) {
        r.bytes[i] = 255;
      }
      c.selection = rectMask(64, 64, const Rect.fromLTRB(0, 0, 10, 10));
      c.selectionBoundary = maskBoundary(c.selection!);
      c.deleteSelected();
      expect(r.bytes[r.idx(5, 5) + 3], 0);
      expect(r.bytes[r.idx(30, 30) + 3], 255);
      c.dispose();
    });
  });

  group('quick eyedropper (long-press)', () {
    test('samples under the finger, switches tool, and restores it on release', () {
      final c = makeEditor();
      c.setTool(ToolType.brush);
      c.doc.activeLayer.raster.setPixel(5, 5, 10, 200, 30, 255);
      c.startQuickPick(const Offset(5, 5));
      expect(c.tool, ToolType.picker);
      expect(c.color, const Color(0xFF0AC81E));
      expect(c.quickPickColor, const Color(0xFF0AC81E));
      c.endQuickPick();
      expect(c.tool, ToolType.brush);
      expect(c.quickPickColor, isNull);
      expect(c.recent.first, const Color(0xFF0AC81E));
      c.dispose();
    });

    test('dragging updates the sample; a transparent pixel keeps the previous colour', () {
      final c = makeEditor();
      c.setColor(const Color(0xFF123456));
      c.doc.activeLayer.raster.setPixel(8, 8, 255, 0, 0, 255);
      c.startQuickPick(const Offset(1, 1)); // transparent
      expect(c.quickPickColor, isNull);
      expect(c.color, const Color(0xFF123456));
      c.updateQuickPick(const Offset(8, 8));
      expect(c.color, const Color(0xFFFF0000));
      c.endQuickPick();
      expect(c.tool, ToolType.brush);
      c.dispose();
    });

    test('pickColorAt returns null for transparent and the colour otherwise', () {
      final c = makeEditor();
      expect(c.pickColorAt(const Offset(2, 2)), isNull);
      c.doc.activeLayer.raster.setPixel(2, 2, 1, 2, 3, 255);
      expect(c.pickColorAt(const Offset(2, 2)), const Color(0xFF010203));
      c.dispose();
    });

    test('is ignored while a stroke is active', () {
      final c = makeEditor();
      c.setTool(ToolType.brush);
      c.pointerDown(const Offset(4, 4), 1);
      c.startQuickPick(const Offset(4, 4));
      expect(c.tool, ToolType.brush);
      c.cancelStroke();
      c.dispose();
    });
  });

  group('pressure toggle', () {
    test('with pressure on, light pressure draws smaller dabs', () {
      final c = makeEditor();
      c.brush = kBrushCatalog.first; // pressureSize true
      c.brushSize = 20;
      c.pressureEnabled = true;
      c.setTool(ToolType.brush);
      c.pointerDown(const Offset(10, 10), 1.0);
      c.pointerMove(const Offset(40, 10), 1.0);
      final heavy = _maxSize(c.liveDabs);
      c.cancelStroke();
      c.pointerDown(const Offset(10, 10), 0.1);
      c.pointerMove(const Offset(40, 10), 0.1);
      final light = _maxSize(c.liveDabs);
      c.cancelStroke();
      expect(light, lessThan(heavy));
      c.dispose();
    });

    test('with pressure off, the pen pressure is ignored', () {
      final c = makeEditor();
      c.brush = kBrushCatalog.first;
      c.brushSize = 20;
      c.pressureEnabled = false;
      c.setTool(ToolType.brush);
      c.pointerDown(const Offset(10, 10), 1.0);
      c.pointerMove(const Offset(40, 10), 1.0);
      final a = _maxSize(c.liveDabs);
      c.cancelStroke();
      c.pointerDown(const Offset(10, 10), 0.05);
      c.pointerMove(const Offset(40, 10), 0.05);
      final b = _maxSize(c.liveDabs);
      c.cancelStroke();
      expect(b, closeTo(a, 1e-9));
      c.dispose();
    });
  });

  group('stabilizer modes', () {
    test('real-time smoothing lags behind a sudden jump', () {
      final c = makeEditor();
      c.brush = kBrushCatalog.first;
      c.stabilizer = 5;
      c.stabilizerMode = StabilizerMode.realtime;
      c.setTool(ToolType.brush);
      c.pointerDown(const Offset(10, 10), 1);
      c.pointerMove(const Offset(50, 10), 1);
      final tip = c.liveDabs.last;
      expect((tip.x - 50).abs(), greaterThan(1), reason: 'lagging behind pen');
      c.cancelStroke();
      c.dispose();
    });

    test('post-correction previews the raw path (no lag)', () {
      final c = makeEditor();
      c.brush = kBrushCatalog.first;
      c.stabilizer = 5;
      c.stabilizerMode = StabilizerMode.postCorrection;
      c.setTool(ToolType.brush);
      c.pointerDown(const Offset(10, 10), 1);
      c.pointerMove(const Offset(50, 10), 1);
      final tip = c.liveDabs.last;
      expect(tip.x, closeTo(50, 1e-6));
      c.cancelStroke();
      c.dispose();
    });

    test('centred smoothing reduces zigzag but keeps the endpoints', () {
      final raw = [
        for (var i = 0; i < 21; i++)
          StrokePoint(i * 2.0, (i.isEven ? 0 : 8).toDouble()),
      ];
      final s = smoothPathCentered(raw, 3);
      expect(s.length, raw.length);
      expect(s.first.y, raw.first.y);
      expect(s.last.y, raw.last.y);
      double maxJitter(List<StrokePoint> p) {
        var m = 0.0;
        for (var i = 2; i < p.length - 2; i++) {
          m = math.max(m, (p[i].y - (p[i - 1].y + p[i + 1].y) / 2).abs());
        }
        return m;
      }

      expect(maxJitter(s), lessThan(maxJitter(raw)));
    });

    test('level 0 is a no-op for post-correction', () {
      final raw = [const StrokePoint(0, 0), const StrokePoint(5, 9), const StrokePoint(10, 0)];
      final s = smoothPathCentered(raw, 0);
      expect(s.map((p) => p.y).toList(), [0, 9, 0]);
    });
  });

  group('fade in / fade out taper', () {
    final brush = kBrushCatalog.first;
    final pts = [for (var i = 0; i <= 40; i++) StrokePoint(i * 2.0, 0)];

    test('fade in starts transparent and reaches full opacity', () {
      final dabs = generateDabs(pts, brush, 10, 1, 0xFF000000,
          seed: 1, fadeInPx: 20);
      expect(dabs.first.opacity, closeTo(0, 1e-9));
      expect(dabs.last.opacity, closeTo(1, 1e-9));
      expect(dabs.first.size, lessThan(dabs.last.size));
    });

    test('fade out ends transparent and keeps the middle full', () {
      final dabs = generateDabs(pts, brush, 10, 1, 0xFF000000,
          seed: 1, fadeOutPx: 20);
      expect(dabs.last.opacity, closeTo(0, 1e-9));
      expect(dabs[dabs.length ~/ 2].opacity, closeTo(1, 1e-9));
    });

    test('without fade parameters the dabs are unchanged', () {
      final plain = generateDabs(pts, brush, 10, 1, 0xFF000000, seed: 1);
      expect(plain.first.opacity, greaterThan(0));
      expect(plain.last.opacity, greaterThan(0));
    });

    test('a single-point tap is not faded to nothing', () {
      final dabs = generateDabs(const [StrokePoint(5, 5)], brush, 10, 1,
          0xFF000000, seed: 1, fadeInPx: 20, fadeOutPx: 20);
      expect(dabs.single.opacity, greaterThan(0));
    });

    test('controller fade-in applies while drawing; fade-out only at commit', () {
      final c = makeEditor();
      c.brush = brush;
      c.brushSize = 10;
      c.fadeIn = true;
      c.fadeOut = true;
      c.setTool(ToolType.brush);
      c.pointerDown(const Offset(10, 10), 1);
      c.pointerMove(const Offset(60, 10), 1);
      expect(c.liveDabs.first.opacity, closeTo(0, 1e-9));
      expect(c.liveDabs.last.opacity, closeTo(1, 1e-9), reason: 'no fade-out yet');
      c.cancelStroke();
      c.dispose();
    });
  });
}
