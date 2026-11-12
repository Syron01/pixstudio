import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pixstudio/core/raster.dart';
import 'package:pixstudio/engine/document.dart';
import 'package:pixstudio/state/editor_controller.dart';
import 'package:pixstudio/state/persistence.dart';

import 'feature_support.dart';

/// Counts autosave writes instead of touching disk.
class _CountingStore extends ProjectStore {
  int saves = 0;

  @override
  Future<void> save(PaintDocument doc, String id, {Raster? thumbnail}) async {
    saves++;
  }
}

EditorController _controllerWithStore(ProjectStore store) {
  final doc = PaintDocument(
    width: 32,
    height: 32,
    frames: [
      Frame(layers: [
        PaintLayer(id: 'base', name: 'Layer 1', raster: Raster(32, 32)),
      ]),
    ],
  );
  final c = EditorController(doc: doc, projectId: 'test', store: store);
  c.timelapseEnabled = false;
  return c;
}

void _paintSome(EditorController c) {
  final r = c.doc.activeLayer.raster;
  for (var x = 0; x < 10; x++) {
    r.setPixel(x, 5, 200, 100, 50, 255);
  }
}

void main() {
  group('clearLayer', () {
    test('makes the active layer transparent and is undoable', () {
      final c = makeEditor(w: 32, h: 32);
      _paintSome(c);
      final painted = opaqueCount(c.doc.activeLayer.raster);
      expect(painted, greaterThan(0));

      c.clearLayer();
      expect(opaqueCount(c.doc.activeLayer.raster), 0);
      expect(c.undo.canUndo, isTrue);

      c.undoAction();
      expect(opaqueCount(c.doc.activeLayer.raster), painted);

      c.redoAction();
      expect(opaqueCount(c.doc.activeLayer.raster), 0);
      c.dispose();
    });

    test('leaves a locked layer alone and pushes no undo entry', () {
      final c = makeEditor(w: 32, h: 32);
      _paintSome(c);
      final painted = opaqueCount(c.doc.activeLayer.raster);
      c.doc.activeLayer.locked = true;

      c.clearLayer();
      expect(opaqueCount(c.doc.activeLayer.raster), painted);
      expect(c.undo.undoCount, 0);
      c.dispose();
    });

    test('marks the project dirty so autosave writes it', () async {
      final store = _CountingStore();
      final c = _controllerWithStore(store);
      _paintSome(c);
      await c.saveNow();
      final before = store.saves;

      c.clearLayer();
      await c.saveNow();
      expect(store.saves, before + 1);
      c.dispose();
    });

    test('notifies listeners', () {
      final c = makeEditor(w: 32, h: 32);
      var notified = 0;
      c.addListener(() => notified++);
      c.clearLayer();
      expect(notified, greaterThan(0));
      c.dispose();
    });
  });

  group('layer property undo groups', () {
    test('a group of edits makes exactly one undo entry', () {
      final c = makeEditor(w: 32, h: 32);
      expect(c.undo.undoCount, 0);

      c.beginLayerPropsEdit();
      for (final v in [0.9, 0.7, 0.5]) {
        c.beginLayerPropsEdit(); // idempotent while open
        c.updateLayerProps((l) => l.opacity = v);
      }
      c.endLayerPropsEdit();

      expect(c.undo.undoCount, 1);
      expect(c.doc.activeLayer.opacity, 0.5);

      c.undoAction();
      expect(c.doc.activeLayer.opacity, 1.0);
      expect(c.undo.canUndo, isFalse);

      c.redoAction();
      expect(c.doc.activeLayer.opacity, 0.5);
      c.dispose();
    });

    test('undo returns to the value from before the group began', () {
      final c = makeEditor(w: 32, h: 32);
      c.updateLayerProps((l) => l.opacity = 0.4); // separate entry
      expect(c.undo.undoCount, 1);

      c.beginLayerPropsEdit();
      c.updateLayerProps((l) => l.opacity = 0.8);
      c.updateLayerProps((l) => l.opacity = 0.6);
      c.endLayerPropsEdit();
      expect(c.undo.undoCount, 2);

      c.undoAction();
      expect(c.doc.activeLayer.opacity, 0.4);
      c.dispose();
    });

    test('updates outside a group each get their own entry', () {
      final c = makeEditor(w: 32, h: 32);
      c.updateLayerProps((l) => l.opacity = 0.9);
      c.updateLayerProps((l) => l.opacity = 0.8);
      c.updateLayerProps((l) => l.opacity = 0.7);
      expect(c.undo.undoCount, 3);
      c.dispose();
    });

    test('ending a group with no change pushes nothing', () {
      final c = makeEditor(w: 32, h: 32);
      c.beginLayerPropsEdit();
      c.endLayerPropsEdit();
      expect(c.undo.undoCount, 0);
      c.dispose();
    });

    test('endLayerPropsEdit without a group is a no-op', () {
      final c = makeEditor(w: 32, h: 32);
      c.endLayerPropsEdit();
      expect(c.undo.undoCount, 0);
      c.dispose();
    });

    test('after the group ends, updates are no longer grouped', () {
      final c = makeEditor(w: 32, h: 32);
      c.beginLayerPropsEdit();
      c.updateLayerProps((l) => l.opacity = 0.5);
      c.endLayerPropsEdit();
      c.updateLayerProps((l) => l.opacity = 0.3);
      expect(c.undo.undoCount, 2);
      c.dispose();
    });
  });

  group('palette hook', () {
    test('setPalette stores the colours and calls onPaletteChanged', () {
      final c = makeEditor(w: 32, h: 32);
      List<Color>? reported;
      c.onPaletteChanged = (p) => reported = p;

      final colors = [const Color(0xFF112233), const Color(0xFFAABBCC)];
      c.setPalette(colors);

      expect(c.palette, colors);
      expect(reported, colors);
      c.dispose();
    });

    test('the palette is a copy, not the caller list', () {
      final c = makeEditor(w: 32, h: 32);
      final colors = <Color>[const Color(0xFF000000)];
      c.setPalette(colors);
      colors.add(const Color(0xFFFFFFFF));
      expect(c.palette, hasLength(1));
      c.dispose();
    });
  });
}
