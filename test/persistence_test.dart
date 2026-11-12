import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pixstudio/core/blend.dart';
import 'package:pixstudio/core/raster.dart';
import 'package:pixstudio/engine/document.dart';
import 'package:pixstudio/state/editor_controller.dart';
import 'package:pixstudio/state/persistence.dart';

import 'feature_support.dart';

/// Two frames, three layers with different blend modes and flags. Pixels get
/// a mix of opaque, semi-transparent and empty values so the PNG round trip is
/// checked on every kind of pixel.
PaintDocument _richDoc() {
  Raster paintedRaster(int seed) {
    final r = Raster(32, 24);
    for (var y = 0; y < 24; y++) {
      for (var x = 0; x < 32; x++) {
        if ((x + y + seed) % 3 == 0) continue; // fully transparent
        final i = r.idx(x, y);
        r.bytes[i] = (x * 7 + seed) & 255;
        r.bytes[i + 1] = (y * 11 + seed) & 255;
        r.bytes[i + 2] = (x * y + seed) & 255;
        r.bytes[i + 3] = ((x * 13 + y * 5) % 256);
      }
    }
    return r;
  }

  return PaintDocument(
    width: 32,
    height: 24,
    name: 'Round trip',
    frameIndex: 1,
    frames: [
      Frame(activeIndex: 2, layers: [
        PaintLayer(
          id: 'a1',
          name: 'Base',
          raster: paintedRaster(1),
          opacity: 0.5,
        ),
        PaintLayer(
          id: 'a2',
          name: 'Multiply',
          raster: paintedRaster(2),
          opacity: 0.75,
          blend: PixBlend.multiply,
          visible: false,
          locked: true,
          alphaLock: true,
          clipped: true,
        ),
        PaintLayer(
          id: 'a3',
          name: 'Screen',
          raster: paintedRaster(3),
          blend: PixBlend.screen,
        ),
      ]),
      Frame(layers: [
        PaintLayer(
          id: 'b1',
          name: 'Frame two',
          raster: paintedRaster(4),
          blend: PixBlend.overlay,
          opacity: 0.2,
        ),
      ]),
    ],
  );
}

void _expectSameDocument(PaintDocument got, PaintDocument want) {
  expect(got.name, want.name);
  expect(got.width, want.width);
  expect(got.height, want.height);
  expect(got.frameIndex, want.frameIndex);
  expect(got.frames.length, want.frames.length);
  for (var f = 0; f < want.frames.length; f++) {
    final gf = got.frames[f], wf = want.frames[f];
    expect(gf.activeIndex, wf.activeIndex, reason: 'frame $f active');
    expect(gf.layers.length, wf.layers.length, reason: 'frame $f layers');
    for (var l = 0; l < wf.layers.length; l++) {
      final gl = gf.layers[l], wl = wf.layers[l];
      final where = 'frame $f layer $l (${wl.name})';
      expect(gl.id, wl.id, reason: where);
      expect(gl.name, wl.name, reason: where);
      expect(gl.opacity, closeTo(wl.opacity, 1e-9), reason: where);
      expect(gl.blend, wl.blend, reason: where);
      expect(gl.visible, wl.visible, reason: where);
      expect(gl.locked, wl.locked, reason: where);
      expect(gl.alphaLock, wl.alphaLock, reason: where);
      expect(gl.clipped, wl.clipped, reason: where);
      expect(gl.raster.width, wl.raster.width, reason: where);
      expect(gl.raster.height, wl.raster.height, reason: where);
      expect(gl.raster.bytes, wl.raster.bytes, reason: '$where pixels');
    }
  }
}

Future<void> _waitForFile(File f) async {
  for (var i = 0; i < 200 && !await f.exists(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

void main() {
  group('save / load round trip', () {
    test('blend modes, layer flags, opacity, frames and pixels survive', () async {
      final root = tempRoot('roundtrip');
      final store = ProjectStore(root: root);
      final doc = _richDoc();
      await store.save(doc, 'p1');
      final loaded = await store.load('p1');
      expect(loaded, isNotNull);
      _expectSameDocument(loaded!, doc);
    });

    test('meta.json lists the project and no temp files are left behind', () async {
      final root = tempRoot('meta');
      final store = ProjectStore(root: root);
      await store.save(_richDoc(), 'p2');
      final list = await store.list();
      expect(list.single.id, 'p2');
      expect(list.single.frameCount, 2);
      final dir = Directory('${root.path}/p2');
      final names = dir.listSync().map((e) => e.uri.pathSegments.last).toSet();
      expect(names.any((n) => n.endsWith('.tmp')), isFalse);
      expect(names, containsAll(['project.pix', 'meta.json']));
    });

    test('load falls back to a leftover temp file after a crash mid-save', () async {
      final root = tempRoot('crash');
      final store = ProjectStore(root: root);
      final doc = _richDoc();
      await store.save(doc, 'p3');
      final dir = Directory('${root.path}/p3');
      File('${dir.path}/project.pix').renameSync('${dir.path}/project.pix.tmp');
      final loaded = await store.load('p3');
      expect(loaded, isNotNull);
      _expectSameDocument(loaded!, doc);
    });

    test('saving twice overwrites cleanly', () async {
      final root = tempRoot('twice');
      final store = ProjectStore(root: root);
      final doc = _richDoc();
      await store.save(doc, 'p4');
      doc.layers.first.raster.setPixel(0, 0, 1, 2, 3, 255);
      await store.save(doc, 'p4');
      final loaded = await store.load('p4');
      _expectSameDocument(loaded!, doc);
    });
  });

  group('controller autosave', () {
    test('saveNow persists strokes, and layer props edited through the controller', () async {
      final root = tempRoot('ctrl');
      final c = makeEditor(root: root);
      c.setColor(const Color(0xFF00AA44));
      c.setTool(ToolType.brush);
      c.pointerDown(const Offset(10, 10), 1);
      c.pointerMove(const Offset(40, 12), 1);
      await c.pointerUp(const Offset(40, 12));
      c.updateLayerProps((l) {
        l.blend = PixBlend.screen;
        l.opacity = 0.4;
        l.alphaLock = true;
      });
      await c.saveNow();
      final loaded = await ProjectStore(root: root).load('test');
      expect(loaded, isNotNull);
      _expectSameDocument(loaded!, c.doc);
      expect(loaded.activeLayer.blend, PixBlend.screen);
      c.dispose();
    });

    test('renaming a layer marks the project dirty and is saved', () async {
      final root = tempRoot('rename');
      final c = makeEditor(root: root);
      await c.saveNow(); // nothing dirty yet: no file written
      expect(File('${root.path}/test/project.pix').existsSync(), isFalse);
      c.renameLayer('Renamed');
      await c.saveNow();
      final loaded = await ProjectStore(root: root).load('test');
      expect(loaded!.activeLayer.name, 'Renamed');
      c.dispose();
    });

    test('undo and redo schedule a save of the reverted state', () async {
      final root = tempRoot('undo');
      final c = makeEditor(root: root);
      c.doc.activeLayer.raster.setPixel(4, 4, 255, 0, 0, 255);
      c.undo.push(UndoStack.capture(c.doc, changedLayers: [c.doc.activeLayer.id]));
      c.doc.activeLayer.raster.setPixel(5, 5, 0, 255, 0, 255);
      await c.saveNow();
      c.undoAction();
      await c.saveNow();
      final loaded = await ProjectStore(root: root).load('test');
      final r = loaded!.activeLayer.raster;
      expect(r.bytes[r.idx(5, 5) + 3], 0, reason: 'undo was persisted');
      expect(r.bytes[r.idx(4, 4) + 3], 255);
      c.dispose();
    });

    test('concurrent saveNow calls all complete and the latest state wins', () async {
      final root = tempRoot('concurrent');
      final c = makeEditor(root: root);
      c.doc.activeLayer.raster.setPixel(1, 1, 9, 9, 9, 255);
      c.updateLayerProps((_) {});
      final first = c.saveNow();
      c.doc.activeLayer.raster.setPixel(2, 2, 8, 8, 8, 255);
      c.updateLayerProps((_) {});
      final second = c.saveNow();
      c.doc.activeLayer.raster.setPixel(3, 3, 7, 7, 7, 255);
      c.updateLayerProps((_) {});
      await Future.wait([first, second, c.saveNow()]);
      final loaded = await ProjectStore(root: root).load('test');
      final r = loaded!.activeLayer.raster;
      expect(r.bytes[r.idx(3, 3) + 3], 255, reason: 'last edit made it to disk');
      expect(r.bytes[r.idx(1, 1) + 3], 255);
      c.dispose();
    });

    test('a failed save never throws and keeps the changes pending', () async {
      final root = tempRoot('fail');
      // A file where the project folder should go makes the save fail.
      final blocker = File('${root.path}/test');
      blocker.writeAsStringSync('not a directory');
      final c = makeEditor(root: root);
      c.doc.activeLayer.raster.setPixel(6, 6, 12, 34, 56, 255);
      c.updateLayerProps((_) {});
      await c.saveNow(); // must not throw
      expect(blocker.existsSync(), isTrue);

      blocker.deleteSync();
      await c.saveNow(); // retry succeeds because the change was kept
      final loaded = await ProjectStore(root: root).load('test');
      expect(loaded, isNotNull);
      final r = loaded!.activeLayer.raster;
      expect(r.bytes[r.idx(6, 6) + 3], 255);
      c.dispose();
    });

    test('dispose flushes unsaved work instead of dropping it', () async {
      final root = tempRoot('dispose');
      final c = makeEditor(root: root);
      c.doc.activeLayer.raster.setPixel(7, 7, 21, 22, 23, 255);
      c.renameLayer('Flushed');
      c.dispose(); // the 2 second debounce has not fired yet
      await _waitForFile(File('${root.path}/test/project.pix'));
      final loaded = await ProjectStore(root: root).load('test');
      expect(loaded, isNotNull);
      expect(loaded!.activeLayer.name, 'Flushed');
    });
  });
}
