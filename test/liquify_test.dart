import 'package:flutter_test/flutter_test.dart';
import 'package:pixstudio/core/raster.dart';
import 'package:pixstudio/engine/liquify.dart';
import 'package:pixstudio/state/editor_controller.dart';

import 'feature_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  void paintBand(Raster r) {
    for (var y = 0; y < r.height; y++) {
      for (var x = 28; x < 36; x++) {
        r.setPixel(x, y, 255, 0, 0, 255);
      }
    }
  }

  test('push liquify moves pixels inside the radius only', () {
    final r = Raster(64, 64);
    paintBand(r);
    applyLiquifyDab(
      r,
      center: const Offset(32, 32),
      delta: const Offset(10, 0),
      radius: 16,
      strength: 1,
      mode: LiquifyMode.push,
    );
    var maxPaintedX = -1;
    for (var x = 0; x < 64; x++) {
      if (r.bytes[r.idx(x, 32) + 3] > 0) maxPaintedX = x;
    }
    expect(maxPaintedX, greaterThan(36),
        reason: 'band should be pushed to the right near the centre');
    expect(r.bytes[r.idx(30, 55) + 3], 255,
        reason: 'outside the radius must stay untouched');
    expect(r.bytes[r.idx(5, 5) + 3], 0);
  });

  test('liquify stroke commits and undo restores the exact pixels', () async {
    final c = makeEditor();
    final r = c.doc.activeLayer.raster;
    paintBand(r);
    final before = List<int>.of(r.bytes);
    c.setTool(ToolType.liquify);
    c.brushSize = 32;
    c.liquifyStrength = 1;
    c.pointerDown(const Offset(32, 32), 1);
    c.pointerMove(const Offset(46, 32), 1);
    await c.pointerUp(const Offset(46, 32));
    var changed = false;
    for (var i = 0; i < r.bytes.length; i++) {
      if (r.bytes[i] != before[i]) {
        changed = true;
        break;
      }
    }
    expect(changed, isTrue, reason: 'the warp must modify pixels');
    c.undoAction();
    expect(r.bytes, before);
    c.dispose();
  });

  test('cancelling a liquify stroke restores the layer', () async {
    final c = makeEditor();
    final r = c.doc.activeLayer.raster;
    paintBand(r);
    final before = List<int>.of(r.bytes);
    c.setTool(ToolType.liquify);
    c.brushSize = 32;
    c.pointerDown(const Offset(32, 32), 1);
    c.pointerMove(const Offset(46, 32), 1);
    c.cancelStroke();
    expect(r.bytes, before);
    expect(c.undo.canUndo, isFalse);
    c.dispose();
  });

  test('add layer from canvas copies the composite into a new layer', () {
    final c = makeEditor();
    c.doc.activeLayer.raster.setPixel(10, 10, 12, 200, 90, 255);
    c.addLayerFromCanvas();
    expect(c.doc.layers.length, 2);
    final top = c.doc.activeLayer.raster;
    expect(top.bytes[top.idx(10, 10) + 3], 255);
    expect(top.bytes[top.idx(10, 10) + 1], 200);
    c.undoAction();
    expect(c.doc.layers.length, 1);
    c.dispose();
  });
}
