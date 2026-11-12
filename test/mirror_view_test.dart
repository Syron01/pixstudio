
import 'package:flutter_test/flutter_test.dart';
import 'package:pixstudio/core/raster.dart';
import 'package:pixstudio/engine/document.dart';
import 'package:pixstudio/state/editor_controller.dart';
import 'package:pixstudio/state/persistence.dart';

void main() {
  test('screen/canvas mapping round-trips with mirror + rotation', () {
    final doc = PaintDocument(width: 200, height: 100, name: 't', frames: [
      Frame(layers: [PaintLayer(id: 'a', name: 'a', raster: Raster(200, 100))]),
    ]);
    final c = EditorController(doc: doc, projectId: 'x', store: ProjectStore());
    c.zoom = 2;
    c.pan = const Offset(300, 200);
    c.rotation = 30;
    c.mirror = true;
    const p = Offset(40, 70);
    final back = c.screenToCanvas(c.canvasToScreen(p));
    expect((back - p).distance, lessThan(1e-6));
    // Mirrored: a canvas point left of centre appears right of pan (no rotation).
    c.rotation = 0;
    expect(c.canvasToScreen(const Offset(50, 50)).dx, greaterThan(300));
  });
}
