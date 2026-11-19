import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pixstudio/core/raster.dart';
import 'package:pixstudio/engine/document.dart';
import 'package:pixstudio/state/editor_controller.dart';
import 'package:pixstudio/state/persistence.dart';

class _FakeStore extends ProjectStore {
  _FakeStore(this.dir) : super(root: dir);
  final Directory dir;
  int saves = 0;
  bool fail = false;

  @override
  Future<void> save(PaintDocument doc, String id, {Raster? thumbnail}) async {
    saves++;
    if (fail) throw StateError('disk full');
  }

  @override
  Future<Uint8List?> packageBytes(String id) async => Uint8List(0);
}

PaintDocument _doc() => PaintDocument(
      width: 32,
      height: 32,
      frames: [
        Frame(
          layers: [
            PaintLayer(id: 'base', name: 'Layer 1', raster: Raster(32, 32)),
          ],
        ),
      ],
    );

void main() {
  testWidgets('autosave fires after the 8 s max wait while edits continue',
      (tester) async {
    final dir = Directory.systemTemp.createTempSync('pix_autosave');
    final store = _FakeStore(dir);
    final c = EditorController(
      doc: _doc(),
      projectId: 'p',
      store: store,
      undoBudgetMB: 16,
    );
    c.timelapseEnabled = false;

    c.addLayer();
    await tester.pump(const Duration(seconds: 1));
    c.addLayer();
    await tester.pump(const Duration(seconds: 1));
    c.addLayer();
    await tester.pump(const Duration(seconds: 7));

    expect(store.saves, greaterThan(0));
    c.dispose();
    dir.deleteSync(recursive: true);
  });

  testWidgets('a failed save stays dirty and recovers on the next attempt',
      (tester) async {
    final dir = Directory.systemTemp.createTempSync('pix_autosave_fail');
    final store = _FakeStore(dir);
    final c = EditorController(
      doc: _doc(),
      projectId: 'p',
      store: store,
      undoBudgetMB: 16,
    );
    c.timelapseEnabled = false;

    store.fail = true;
    c.addLayer();
    await tester.pump(const Duration(seconds: 2));
    expect(store.saves, 1);
    expect(c.hasUnsavedChanges, isTrue);

    store.fail = false;
    await c.saveNow();
    await tester.pump();
    expect(c.hasUnsavedChanges, isFalse);

    c.dispose();
    dir.deleteSync(recursive: true);
  });

  test('undo only bumps layers whose pixels actually changed', () {
    final doc = PaintDocument(
      width: 32,
      height: 32,
      frames: [
        Frame(
          layers: [
            PaintLayer(id: 'a', name: 'A', raster: Raster(32, 32)),
            PaintLayer(id: 'b', name: 'B', raster: Raster(32, 32)),
          ],
        ),
      ],
    );
    final undo = UndoStack(budgetBytes: 64 * 1024 * 1024);
    final layerA = doc.frames[0].layers[0];
    final layerB = doc.frames[0].layers[1];
    undo.push(UndoStack.captureRegion(doc, 'a', 0, 0, 4, 4));
    layerA.raster.bytes[0] = 255;
    layerA.raster.bytes[3] = 255;
    layerA.bump();
    final versionA = layerA.version;
    final versionB = layerB.version;

    undo.undo(doc);

    final restoredA = doc.frames[0].layers.firstWhere((l) => l.id == 'a');
    final restoredB = doc.frames[0].layers.firstWhere((l) => l.id == 'b');
    expect(restoredA.version, isNot(versionA));
    expect(restoredB.version, versionB);
    expect(restoredA.raster.bytes[0], 0);
  });
}
