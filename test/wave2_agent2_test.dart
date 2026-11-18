import 'package:flutter_test/flutter_test.dart';
import 'package:pixstudio/core/raster.dart';
import 'package:pixstudio/engine/document.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('UndoStack used bytes and budget enforcement', () {
    test('usedBytes tracks both undo and redo entries', () {
      final doc = PaintDocument(
        width: 4,
        height: 4,
        frames: [
          Frame(layers: [
            PaintLayer(id: 'l1', name: 'L1', raster: Raster(4, 4)),
          ])
        ],
      );
      final stack = UndoStack(budgetBytes: 1000000);
      expect(stack.usedBytes, 0);

      // Entry of 64 bytes (4x4x4)
      final e1 = UndoStack.capture(doc, changedLayers: ['l1']);
      expect(e1.byteSize, 64);
      stack.push(e1);
      expect(stack.usedBytes, 64);
      expect(stack.undoCount, 1);
      expect(stack.redoCount, 0);

      // Draw and push e2
      doc.activeLayer.raster.setPixel(0, 0, 255, 0, 0, 255);
      final e2 = UndoStack.capture(doc, changedLayers: ['l1']);
      stack.push(e2);
      expect(stack.usedBytes, 128);
      expect(stack.undoCount, 2);

      // Undo e2: e2 removed from undo (-64), counterpart added to redo (+64)
      stack.undo(doc);
      expect(stack.undoCount, 1);
      expect(stack.redoCount, 1);
      expect(stack.usedBytes, 128);

      // Undo e1: e1 removed (-64), counterpart added to redo (+64)
      stack.undo(doc);
      expect(stack.undoCount, 0);
      expect(stack.redoCount, 2);
      expect(stack.usedBytes, 128);

      // Redo: counterpart removed from redo (-64), counterpart added to undo (+64)
      stack.redo(doc);
      expect(stack.undoCount, 1);
      expect(stack.redoCount, 1);
      expect(stack.usedBytes, 128);

      // Push new entry when redo is not empty: redo must be cleared and usedBytes reclaimed
      final e3 = UndoStack.capture(doc, changedLayers: ['l1']);
      stack.push(e3);
      expect(stack.redoCount, 0);
      // undo has e1 counterpart and e3 = 64 + 64 = 128 bytes
      expect(stack.usedBytes, 128);
      expect(stack.undoCount, 2);
    });

    test('redo budget cannot grow unbounded and enforces budgetBytes', () {
      final doc = PaintDocument(
        width: 4,
        height: 4,
        frames: [
          Frame(layers: [
            PaintLayer(id: 'l1', name: 'L1', raster: Raster(4, 4)),
          ])
        ],
      );
      // Budget fits 2 entries of 64 bytes = 128 bytes
      final stack = UndoStack(budgetBytes: 128);

      for (var i = 0; i < 4; i++) {
        doc.activeLayer.raster.setPixel(i, 0, i * 10, 0, 0, 255);
        stack.push(UndoStack.capture(doc, changedLayers: ['l1']));
      }
      expect(stack.undoCount, lessThanOrEqualTo(2));
      expect(stack.usedBytes, lessThanOrEqualTo(128));

      // Undo all available steps
      while (stack.canUndo) {
        stack.undo(doc);
      }
      // Redo stack must be bounded by budgetBytes
      expect(stack.usedBytes, lessThanOrEqualTo(128));
      expect(stack.redoCount, lessThanOrEqualTo(2));
    });

    test('enforces budget in redo()', () {
      final doc = PaintDocument(
        width: 4,
        height: 4,
        frames: [
          Frame(layers: [
            PaintLayer(id: 'l1', name: 'L1', raster: Raster(4, 4)),
          ])
        ],
      );
      // Budget of 128 bytes (2 entries)
      final stack = UndoStack(budgetBytes: 128);

      stack.push(UndoStack.capture(doc, changedLayers: ['l1']));
      doc.activeLayer.raster.setPixel(1, 1, 10, 20, 30, 255);
      stack.push(UndoStack.capture(doc, changedLayers: ['l1']));
      expect(stack.undoCount, 2);
      expect(stack.usedBytes, 128);

      // Undo one step
      stack.undo(doc);
      expect(stack.undoCount, 1);
      expect(stack.redoCount, 1);
      expect(stack.usedBytes, 128);

      // Dynamically drop budget to 64 bytes
      stack.budgetBytes = 64;
      // Budget enforcement on setter should keep at most 1 undo entry and 0 redo
      expect(stack.usedBytes, lessThanOrEqualTo(64));

      // Redo into a tight budget
      stack.redo(doc);
      expect(stack.usedBytes, lessThanOrEqualTo(64));
      expect(stack.undoCount, 1);
    });

    test('multiple items evicted during push() do not corrupt stack', () {
      final doc = PaintDocument(
        width: 4,
        height: 4,
        frames: [
          Frame(layers: [
            PaintLayer(id: 'l1', name: 'L1', raster: Raster(4, 4)),
          ])
        ],
      );
      // Budget fits 2 entries of 64 bytes = 128 bytes
      final stack = UndoStack(budgetBytes: 128);

      stack.push(UndoStack.capture(doc, changedLayers: ['l1'])); // 64 bytes
      stack.push(UndoStack.capture(doc, changedLayers: ['l1'])); // 128 bytes
      expect(stack.undoCount, 2);

      // Push 5 items in sequence; multiple items evicted over time
      for (var i = 0; i < 5; i++) {
        doc.activeLayer.raster.setPixel(i % 4, 1, i, i, i, 255);
        stack.push(UndoStack.capture(doc, changedLayers: ['l1']));
        expect(stack.undoCount, lessThanOrEqualTo(2));
        expect(stack.usedBytes, lessThanOrEqualTo(128));
      }

      // Can still undo successfully
      expect(stack.canUndo, isTrue);
      final restored = stack.undo(doc);
      expect(restored, isNotNull);
    });

    test('discardLast and clear reclaim usedBytes', () {
      final doc = PaintDocument(
        width: 4,
        height: 4,
        frames: [
          Frame(layers: [
            PaintLayer(id: 'l1', name: 'L1', raster: Raster(4, 4)),
          ])
        ],
      );
      final stack = UndoStack(budgetBytes: 1000);
      stack.push(UndoStack.capture(doc, changedLayers: ['l1']));
      expect(stack.usedBytes, 64);

      stack.discardLast();
      expect(stack.usedBytes, 0);
      expect(stack.undoCount, 0);

      stack.push(UndoStack.capture(doc, changedLayers: ['l1']));
      expect(stack.usedBytes, 64);
      stack.clear();
      expect(stack.usedBytes, 0);
      expect(stack.undoCount, 0);
      expect(stack.redoCount, 0);
    });
  });

  group('PaintDocument layer property changes and structure operations', () {
    test('renameLayer snapshots, restores, and re-restores properly', () {
      final doc = PaintDocument(
        width: 4,
        height: 4,
        frames: [
          Frame(layers: [
            PaintLayer(id: 'l1', name: 'Original', raster: Raster(4, 4)),
          ])
        ],
      );
      final stack = UndoStack();
      final initialRev = doc.activeLayer.version;

      doc.renameLayer('Renamed', undo: stack);
      expect(doc.activeLayer.name, 'Renamed');
      expect(doc.activeLayer.version, greaterThan(initialRev));
      expect(stack.canUndo, isTrue);

      // Undo
      stack.undo(doc);
      expect(doc.activeLayer.name, 'Original');

      // Redo
      stack.redo(doc);
      expect(doc.activeLayer.name, 'Renamed');
    });

    test('setLayerOpacity snapshots, restores, and re-restores properly', () {
      final doc = PaintDocument(
        width: 4,
        height: 4,
        frames: [
          Frame(layers: [
            PaintLayer(id: 'l1', name: 'L1', raster: Raster(4, 4), opacity: 1.0),
          ])
        ],
      );
      final stack = UndoStack();

      doc.setLayerOpacity(0.42, undo: stack);
      expect(doc.activeLayer.opacity, closeTo(0.42, 0.001));
      expect(stack.canUndo, isTrue);

      stack.undo(doc);
      expect(doc.activeLayer.opacity, closeTo(1.0, 0.001));

      stack.redo(doc);
      expect(doc.activeLayer.opacity, closeTo(0.42, 0.001));
    });

    test('grouped property edits do not orphan open property groups', () {
      final doc = PaintDocument(
        width: 4,
        height: 4,
        frames: [
          Frame(layers: [
            PaintLayer(id: 'l1', name: 'Original', raster: Raster(4, 4), opacity: 1.0),
          ])
        ],
      );
      final stack = UndoStack();

      // Begin group
      doc.beginPropertyGroup();
      expect(doc.openPropertyGroup, isNotNull);

      doc.setLayerOpacity(0.8, undo: stack);
      doc.setLayerOpacity(0.6, undo: stack);
      doc.renameLayer('Step 1', undo: stack);
      doc.setLayerOpacity(0.4, undo: stack);

      // Group should still be open and nothing pushed directly yet
      expect(stack.undoCount, 0);

      // End group and commit to stack
      final group = doc.endPropertyGroup();
      expect(group, isNotNull);
      expect(doc.openPropertyGroup, isNull);
      stack.push(group!);
      expect(stack.undoCount, 1);

      // Undoing reverts all edits within the group
      stack.undo(doc);
      expect(doc.activeLayer.opacity, closeTo(1.0, 0.001));
      expect(doc.activeLayer.name, 'Original');

      // Redoing restores final state of the group
      stack.redo(doc);
      expect(doc.activeLayer.opacity, closeTo(0.4, 0.001));
      expect(doc.activeLayer.name, 'Step 1');
    });

    test('open property group is safely cancelled on undo/redo/restore', () {
      final doc = PaintDocument(
        width: 4,
        height: 4,
        frames: [
          Frame(layers: [
            PaintLayer(id: 'l1', name: 'Original', raster: Raster(4, 4)),
          ])
        ],
      );
      final stack = UndoStack();
      doc.renameLayer('Committed', undo: stack);
      expect(stack.undoCount, 1);

      // Start an uncommitted property group
      doc.beginPropertyGroup();
      expect(doc.openPropertyGroup, isNotNull);

      // If user undos while group was open, group must NOT be orphaned
      stack.undo(doc);
      expect(doc.openPropertyGroup, isNull);
      expect(doc.activeLayer.name, 'Original');

      // Start another group
      doc.beginPropertyGroup();
      expect(doc.openPropertyGroup, isNotNull);

      // If user redoes while group was open, group must NOT be orphaned
      stack.redo(doc);
      expect(doc.openPropertyGroup, isNull);
      expect(doc.activeLayer.name, 'Committed');
    });
  });
}
