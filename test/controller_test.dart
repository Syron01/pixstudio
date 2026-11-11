import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pixstudio/core/raster.dart';
import 'package:pixstudio/engine/document.dart';
import 'package:pixstudio/engine/transform.dart';
import 'package:pixstudio/state/editor_controller.dart';
import 'package:pixstudio/state/persistence.dart';

EditorController makeController({int w = 64, int h = 64}) {
  final doc = PaintDocument(
    width: w,
    height: h,
    frames: [
      Frame(layers: [
        PaintLayer(id: 'base', name: 'Layer 1', raster: Raster(w, h)),
      ]),
    ],
  );
  final c = EditorController(doc: doc, projectId: 'test', store: ProjectStore());
  c.timelapseEnabled = false;
  c.pressureEnabled = false;
  return c;
}

int alphaSum(Raster r) {
  var s = 0;
  for (var i = 3; i < r.bytes.length; i += 4) {
    s += r.bytes[i];
  }
  return s;
}

void main() {
  test('brush stroke commits then undo/redo restores pixels', () async {
    final c = makeController();
    c.setColor(const Color(0xFFFF0000));
    c.setTool(ToolType.brush);
    c.pointerDown(const Offset(20, 32), 1);
    c.pointerMove(const Offset(44, 32), 1);
    await c.pointerUp(const Offset(44, 32));
    final painted = alphaSum(c.doc.activeLayer.raster);
    expect(painted, greaterThan(0));
    c.undoAction();
    expect(alphaSum(c.doc.activeLayer.raster), 0);
    c.redoAction();
    expect(alphaSum(c.doc.activeLayer.raster), painted);
    c.dispose();
  });

  test('eraser reduces alpha', () async {
    final c = makeController();
    final r = c.doc.activeLayer.raster;
    for (var y = 0; y < 64; y++) {
      for (var x = 0; x < 64; x++) {
        r.setPixel(x, y, 200, 100, 50, 255);
      }
    }
    final before = alphaSum(r);
    c.setTool(ToolType.eraser);
    c.brushSize = 40;
    c.pointerDown(const Offset(32, 32), 1);
    await c.pointerUp(const Offset(32, 32));
    expect(alphaSum(r), lessThan(before));
    c.dispose();
  });

  test('duplicateLayer gets a fresh id and independent pixels', () {
    final c = makeController();
    c.doc.activeLayer.raster.setPixel(5, 5, 10, 20, 30, 255);
    final originalId = c.doc.activeLayer.id;
    c.duplicateLayer();
    expect(c.doc.layers.length, 2);
    final dup = c.doc.activeLayer;
    expect(dup.id, isNot(originalId));
    dup.raster.setPixel(6, 6, 1, 2, 3, 255);
    final below = c.doc.layers.first;
    expect(below.raster.bytes[below.raster.idx(6, 6) + 3], 0);
    c.dispose();
  });

  test('deleteLayer keeps at least one layer', () {
    final c = makeController();
    c.deleteLayer();
    expect(c.doc.layers.length, 1);
    c.addLayer();
    expect(c.doc.layers.length, 2);
    c.deleteLayer();
    expect(c.doc.layers.length, 1);
    c.dispose();
  });

  test('mergeDown composites into the layer below', () {
    final c = makeController();
    c.addLayer();
    c.doc.activeLayer.raster.setPixel(8, 8, 255, 0, 0, 255);
    c.mergeDown();
    expect(c.doc.layers.length, 1);
    final r = c.doc.activeLayer.raster;
    expect(r.bytes[r.idx(8, 8) + 3], 255);
    expect(r.bytes[r.idx(8, 8)], 255);
    c.dispose();
  });

  test('fill floods contiguous region and undo clears it', () async {
    final c = makeController();
    c.setColor(const Color(0xFF0000FF));
    c.setTool(ToolType.fill);
    await c.pointerUp(const Offset(10, 10));
    final r = c.doc.activeLayer.raster;
    expect(r.bytes[r.idx(10, 10) + 3], 255);
    expect(r.bytes[r.idx(10, 10) + 2], 255);
    c.undoAction();
    expect(alphaSum(r), 0);
    c.dispose();
  });

  test('applyFilter grayscale removes color saturation', () async {
    final c = makeController();
    final r = c.doc.activeLayer.raster;
    r.setPixel(4, 4, 255, 0, 0, 255);
    await c.applyFilter('grayscale', {});
    final i = r.idx(4, 4);
    expect(r.bytes[i], r.bytes[i + 1]);
    expect(r.bytes[i + 1], r.bytes[i + 2]);
    expect(r.bytes[i + 3], 255);
    c.dispose();
  });

  test('transform translate moves pixels on commit', () {
    final c = makeController();
    c.doc.activeLayer.raster.setPixel(10, 10, 0, 255, 0, 255);
    c.beginTransform();
    c.setTransform(const Affine.identity().translate(5, 0));
    c.commitTransform();
    final r = c.doc.activeLayer.raster;
    expect(r.bytes[r.idx(15, 10) + 3], 255);
    expect(r.bytes[r.idx(10, 10) + 3], 0);
    c.dispose();
  });

  test('selectAll then deleteSelected clears the layer', () {
    final c = makeController();
    final r = c.doc.activeLayer.raster;
    r.setPixel(3, 3, 9, 9, 9, 255);
    c.selectAll();
    c.deleteSelected();
    expect(alphaSum(r), 0);
    c.dispose();
  });

  test('frames add and delete keep at least one', () {
    final c = makeController();
    c.addFrame();
    expect(c.doc.frames.length, 2);
    c.deleteFrame();
    expect(c.doc.frames.length, 1);
    c.deleteFrame();
    expect(c.doc.frames.length, 1);
    c.dispose();
  });

  test('fps setter clamps to a sane range', () {
    final c = makeController();
    c.fps = 0;
    expect(c.fps, 1);
    c.fps = 999;
    expect(c.fps, 60);
    c.dispose();
  });
}