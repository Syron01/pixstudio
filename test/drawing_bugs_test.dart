import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pixstudio/core/raster.dart';
import 'package:pixstudio/core/stroke.dart';
import 'package:pixstudio/engine/brush.dart';
import 'package:pixstudio/engine/dabs.dart';
import 'package:pixstudio/engine/document.dart';
import 'package:pixstudio/state/editor_controller.dart';

import 'feature_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const pen = BrushDef(
    id: 'test_pen',
    name: 'Test Pen',
    category: BrushCategory.pen,
    hardness: 1,
  );

  test('flow scales dab opacity and stamped alpha', () {
    final full = generateDabs(
        [const StrokePoint(16, 16, 1)], pen.copyWith(flow: 1), 20, 1, 0xFFFF0000);
    final half = generateDabs(
        [const StrokePoint(16, 16, 1)], pen.copyWith(flow: 0.5), 20, 1, 0xFFFF0000);
    expect(full, isNotEmpty);
    expect(half, isNotEmpty);
    expect(half.first.opacity, closeTo(full.first.opacity * 0.5, 0.02));

    final r1 = Raster(32, 32);
    stampDabs(r1, full, pen.copyWith(flow: 1));
    final r2 = Raster(32, 32);
    stampDabs(r2, half, pen.copyWith(flow: 0.5));
    expect(alphaSum(r2), lessThan(alphaSum(r1)));
  });

  test('real-time stabilizer tail reaches the pen lift point', () async {
    final c = makeEditor(w: 160, h: 64);
    c.setColor(const Color(0xFFFF0000));
    c.setTool(ToolType.brush);
    c.brushSize = 6;
    c.stabilizer = 4;
    c.stabilizerMode = StabilizerMode.realtime;
    c.pointerDown(const Offset(40, 32), 1);
    for (var x = 44; x <= 120; x += 4) {
      c.pointerMove(Offset(x.toDouble(), 32), 1);
    }
    await c.pointerUp(const Offset(120, 32));
    final r = c.doc.activeLayer.raster;
    expect(r.bytes[r.idx(119, 32) + 3], greaterThan(0),
        reason: 'stroke must not stop short of the lift point');
    c.dispose();
  });

  test('line shape draws pixels even when "fill shape" is on', () async {
    final c = makeEditor();
    c.setColor(const Color(0xFFFF0000));
    c.setTool(ToolType.shape);
    c.shapeKind = ShapeKind.line;
    c.shapeFill = true;
    c.shapeWidth = 4;
    c.pointerDown(const Offset(10, 10), 1);
    c.pointerMove(const Offset(50, 50), 1);
    await c.pointerUp(const Offset(50, 50));
    expect(alphaSum(c.doc.activeLayer.raster), greaterThan(0));
    c.dispose();
  });

  test('clipped layer masks to base alpha without double-drawing base',
      () {
    final c = makeEditor(w: 40, h: 40);
    final base = c.doc.layers.first.raster;
    for (var i = 0; i < base.bytes.length; i += 4) {
      base.bytes[i + 3] = 128;
    }
    final child = Raster(40, 40);
    for (var y = 10; y < 30; y++) {
      for (var x = 10; x < 30; x++) {
        child.setPixel(x, y, 255, 0, 0, 255);
      }
    }
    c.doc.layers.add(
      PaintLayer(id: 'clip', name: 'Clip', raster: child, clipped: true),
    );

    final out = c.composite();
    final far = out.idx(3, 3);
    expect((out.bytes[far + 3] - 128).abs(), lessThanOrEqualTo(2),
        reason: 'base must not be composited twice');
    final mid = out.idx(20, 20);
    expect(out.bytes[mid], greaterThan(150));
    expect((out.bytes[mid + 3] - 191).abs(), lessThanOrEqualTo(2));

    final picked = c.pickColorAt(const Offset(20.5, 20.5));
    expect(picked, isNotNull);
    final pa = picked!.toARGB32();
    expect((pa >> 24) & 255, closeTo(out.bytes[mid + 3], 2));
    expect((pa >> 16) & 255, closeTo(out.bytes[mid], 2));
    c.dispose();
  });

  test('filter on an empty layer is a no-op with feedback', () async {
    final c = makeEditor();
    final toasts = <String>[];
    c.onToast = toasts.add;
    await c.applyFilter('invert', {});
    expect(c.undo.canUndo, isFalse);
    expect(toasts, contains('Active layer is empty'));
    c.dispose();
  });

  test('a second filter call is ignored while one is running', () async {
    final c = makeEditor(w: 128, h: 128);
    final r = c.doc.activeLayer.raster;
    for (var y = 0; y < 128; y++) {
      for (var x = 0; x < 128; x++) {
        r.setPixel(x, y, (x * 2) % 256, (y * 2) % 256, 100, 255);
      }
    }
    final first = c.applyFilter('blur', {'radius': 8});
    final second = c.applyFilter('invert', {});
    await Future.wait([first, second]);
    expect(c.undo.undoCount, 1);
    c.dispose();
  });
}
