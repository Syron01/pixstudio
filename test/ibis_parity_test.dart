import 'dart:typed_data';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pixstudio/core/raster.dart';
import 'package:pixstudio/engine/filters.dart';
import 'package:pixstudio/engine/selection.dart';
import 'package:pixstudio/state/editor_controller.dart';

import 'feature_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  void fillSolid(Raster r, int v) {
    for (var i = 0; i < r.bytes.length; i += 4) {
      r.bytes[i] = v;
      r.bytes[i + 1] = v;
      r.bytes[i + 2] = v;
      r.bytes[i + 3] = 255;
    }
  }

  test('lasso fill paints only the enclosed loop', () async {
    final c = makeEditor();
    c.setColor(const Color(0xFFFF0000));
    c.setTool(ToolType.lassoFill);
    c.pointerDown(const Offset(10, 10), 1);
    c.pointerMove(const Offset(30, 10), 1);
    c.pointerMove(const Offset(30, 30), 1);
    c.pointerMove(const Offset(10, 30), 1);
    await c.pointerUp(const Offset(10, 10));
    final r = c.doc.activeLayer.raster;
    expect(r.bytes[r.idx(20, 20) + 3], 255);
    expect(r.bytes[r.idx(50, 50) + 3], 0);
    c.dispose();
  });

  test('lasso eraser clears the enclosed loop', () async {
    final c = makeEditor();
    final r = c.doc.activeLayer.raster;
    fillSolid(r, 200);
    c.setTool(ToolType.lassoEraser);
    c.pointerDown(const Offset(10, 10), 1);
    c.pointerMove(const Offset(30, 10), 1);
    c.pointerMove(const Offset(30, 30), 1);
    c.pointerMove(const Offset(10, 30), 1);
    await c.pointerUp(const Offset(10, 10));
    expect(r.bytes[r.idx(20, 20) + 3], 0);
    expect(r.bytes[r.idx(50, 50) + 3], 255);
    c.dispose();
  });

  test('surrounding fill keeps the tapped region untouched', () async {
    final c = makeEditor();
    final r = c.doc.activeLayer.raster;
    fillSolid(r, 255);
    // Blue barrier rectangle around the centre.
    for (var p = 20; p <= 44; p++) {
      for (final (x, y) in [(p, 20), (p, 44), (20, p), (44, p)]) {
        r.setPixel(x, y, 0, 0, 255, 255);
      }
    }
    c.setColor(const Color(0xFF00FF00));
    c.fillOutside = true;
    await c.fillAt(const Offset(32, 32));
    expect(r.bytes[r.idx(5, 5) + 3], 255);
    expect(r.bytes[r.idx(5, 5) + 1], 255);
    expect(r.bytes[r.idx(5, 5)], 0);
    // The enclosed area stays white.
    final mid = r.idx(32, 32);
    expect(r.bytes[mid], 255);
    expect(r.bytes[mid + 1], 255);
    c.dispose();
  });

  test('erase fill clears the tapped region', () async {
    final c = makeEditor();
    final r = c.doc.activeLayer.raster;
    fillSolid(r, 180);
    for (var p = 20; p <= 44; p++) {
      for (final (x, y) in [(p, 20), (p, 44), (20, p), (44, p)]) {
        r.setPixel(x, y, 0, 0, 255, 255);
      }
    }
    c.fillErase = true;
    await c.fillAt(const Offset(32, 32));
    expect(r.bytes[r.idx(32, 32) + 3], 0);
    expect(r.bytes[r.idx(2, 2) + 3], 255);
    c.dispose();
  });

  test('global wand selects matching pixels everywhere', () async {
    final c = makeEditor(w: 60, h: 20);
    final r = c.doc.activeLayer.raster;
    for (var y = 2; y < 8; y++) {
      for (var x = 2; x < 8; x++) {
        r.setPixel(x, y, 255, 0, 0, 255);
        r.setPixel(x + 40, y, 255, 0, 0, 255);
      }
    }
    c.selectShape = SelectShape.wand;
    c.wandContiguous = false;
    c.wandTolerance = 0;
    c.setTool(ToolType.select);
    c.pointerDown(const Offset(4, 4), 1);
    await c.pointerUp(const Offset(4, 4));
    final sel = c.selection!;
    expect(sel.bytes[sel.idx(4, 4) + 3], 255);
    expect(sel.bytes[sel.idx(44, 4) + 3], 255);
    expect(sel.bytes[sel.idx(20, 10) + 3], 0);
    c.dispose();
  });

  test('expandMask grows and contracts the edge', () {
    final m = Raster(40, 40);
    for (var y = 10; y < 20; y++) {
      for (var x = 10; x < 20; x++) {
        m.bytes[m.idx(x, y) + 3] = 255;
      }
    }
    expandMask(m, 3);
    expect(m.bytes[m.idx(8, 15) + 3], 255);
    expect(m.bytes[m.idx(15, 8) + 3], 255);
    expandMask(m, -6);
    expect(m.bytes[m.idx(8, 15) + 3], 0);
    expect(m.bytes[m.idx(13, 15) + 3], 255);
  });

  test('tone curve bends shadows, midtones and highlights independently', () {
    final base = [32, 32, 32, 255, 128, 128, 128, 255, 240, 240, 240, 255];
    Uint8List run(Map<String, double> params) => runFilter(FilterJob(
        Uint8List.fromList(base), 3, 1, 'tone_curve', params));

    expect(run({'shadows': -1})[0], lessThan(32));
    final midUp = run({'midtones': 1});
    final midDown = run({'midtones': -1});
    expect(midUp[4], greaterThan(128));
    expect(midDown[4], lessThan(128));
    final hiUp = run({'highlights': 1});
    final hiDown = run({'highlights': -1});
    expect(hiUp[8], greaterThan(hiDown[8]));
    expect(hiDown[0], lessThanOrEqualTo(32),
        reason: 'highlights must not brighten the shadows');
  });

  test('polygon and arrow shapes paint pixels', () async {
    for (final kind in [ShapeKind.polygon, ShapeKind.arrow]) {
      final c = makeEditor();
      c.setColor(const Color(0xFFFF0000));
      c.setTool(ToolType.shape);
      c.shapeKind = kind;
      c.shapeFill = true;
      c.pointerDown(const Offset(10, 10), 1);
      c.pointerMove(const Offset(50, 40), 1);
      await c.pointerUp(const Offset(50, 40));
      expect(alphaSum(c.doc.activeLayer.raster), greaterThan(0),
          reason: '$kind should paint');
      c.dispose();
    }
  });

  test('speech bubble shape paints pixels', () async {
    final c = makeEditor();
    c.setColor(const Color(0xFFFF0000));
    c.setTool(ToolType.shape);
    c.shapeKind = ShapeKind.speechBubble;
    c.shapeFill = true;
    c.pointerDown(const Offset(8, 8), 1);
    c.pointerMove(const Offset(56, 48), 1);
    await c.pointerUp(const Offset(56, 48));
    expect(alphaSum(c.doc.activeLayer.raster), greaterThan(0));
    c.dispose();
  });
}
