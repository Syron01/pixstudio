import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pixstudio/state/editor_controller.dart';
import 'package:pixstudio/ui/editor/canvas_view.dart';

import 'feature_support.dart';
import 'shot_util.dart';

void main() {
  setUpAll(loadFonts);

  Future<EditorController> pumpCanvas(WidgetTester tester) async {
    setSize(tester, const Size(800, 600));
    addTearDown(tester.view.reset);
    final c = makeEditor(w: 400, h: 400);
    await tester.pumpWidget(shotRoot(MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: SizedBox(
          width: 800,
          height: 600,
          child: CanvasView(c: c),
        ),
      ),
    )));
    c.fitView();
    await tester.pump();
    return c;
  }

  Offset screenOf(WidgetTester tester, EditorController c, Offset canvas) {
    final origin = tester.getTopLeft(find.byType(CanvasView));
    return origin + c.canvasToScreen(canvas);
  }

  testWidgets('ruler guides render for every kind', (tester) async {
    final c = await pumpCanvas(tester);
    final cases = <String, void Function()>{
      'symmetry': () {
        c.ruler = RulerKind.symmetry;
        c.symmetryAxes = 4;
      },
      'kaleidoscope': () {
        c.ruler = RulerKind.kaleidoscope;
        c.symmetryAxes = 6;
      },
      'mirror_both': () {
        c.ruler = RulerKind.mirror;
        c.rulerMirrorAxis = MirrorAxis.both;
      },
      'circle': () {
        c.ruler = RulerKind.circle;
        c.setRulerGeometry(radii: const Size(120, 120));
      },
      'ellipse': () {
        c.ruler = RulerKind.ellipse;
        c.setRulerGeometry(radii: const Size(160, 80));
      },
      'perspective': () {
        c.ruler = RulerKind.vanishing;
        c.setRulerGeometry(guides: 12);
      },
    };
    for (final e in cases.entries) {
      e.value();
      c.notify();
      await shot(tester, 'ruler_${e.key}');
    }
    c.ruler = RulerKind.none;
    c.notify();
  });

  testWidgets('dragging the ruler handle moves its centre', (tester) async {
    final c = await pumpCanvas(tester);
    c.ruler = RulerKind.circle;
    c.notify();
    await tester.pump();
    final before = c.rulerCenter;
    final start = screenOf(tester, c, before);
    final g = await tester.startGesture(start);
    await g.moveBy(const Offset(60, 30));
    await g.up();
    await tester.pump();
    final moved = c.rulerCenter - before;
    expect(moved.dx, closeTo(60 / c.zoom, 0.5));
    expect(moved.dy, closeTo(30 / c.zoom, 0.5));
  });

  testWidgets('long press samples a colour, moving resumes the stroke',
      (tester) async {
    final c = await pumpCanvas(tester);
    final layer = c.doc.activeLayer;
    for (var i = 0; i < layer.raster.bytes.length; i += 4) {
      layer.raster.bytes[i] = 230;
      layer.raster.bytes[i + 1] = 20;
      layer.raster.bytes[i + 2] = 20;
      layer.raster.bytes[i + 3] = 255;
    }
    layer.bump();
    c.tool = ToolType.brush;
    c.notify();
    await tester.pump();
    final originalColor = c.color;

    final at = screenOf(tester, c, const Offset(200, 200));
    final g = await tester.startGesture(at);
    await tester.pump(const Duration(milliseconds: 600));
    expect(c.tool, ToolType.brush);
    expect(c.quickPickColor, isNotNull);
    expect(c.quickPickColor!.r, greaterThan(0.8));

    await g.moveBy(const Offset(20, 0));
    await tester.pump();
    expect(c.quickPickColor, isNull);
    expect(c.color, originalColor);
    await g.up();
    await tester.pump();
    expect(c.tool, ToolType.brush);
    expect(c.undo.undoCount, 1);
    c.dispose();
  });

  testWidgets('long press then release picks the colour without a stroke',
      (tester) async {
    final c = await pumpCanvas(tester);
    final layer = c.doc.activeLayer;
    for (var i = 0; i < layer.raster.bytes.length; i += 4) {
      layer.raster.bytes[i] = 230;
      layer.raster.bytes[i + 1] = 20;
      layer.raster.bytes[i + 2] = 20;
      layer.raster.bytes[i + 3] = 255;
    }
    layer.bump();
    c.tool = ToolType.brush;
    c.notify();
    await tester.pump();

    final at = screenOf(tester, c, const Offset(200, 200));
    final g = await tester.startGesture(at);
    await tester.pump(const Duration(milliseconds: 600));
    await g.up();
    await tester.pump();
    expect(c.color.r, greaterThan(0.8));
    expect(c.liveDabs, isEmpty);
    expect(c.undo.undoCount, 0);
    c.dispose();
  });
}
