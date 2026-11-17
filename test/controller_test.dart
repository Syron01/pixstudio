import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pixstudio/core/raster.dart';
import 'package:pixstudio/core/stroke.dart';
import 'package:pixstudio/engine/brush.dart';
import 'package:pixstudio/engine/dabs.dart';
import 'package:pixstudio/engine/document.dart';
import 'package:pixstudio/engine/fill.dart';
import 'package:pixstudio/engine/selection.dart';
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

  test('transform with selection moves beyond selection bounds without clipping', () {
    final c = makeController();
    final r = c.doc.activeLayer.raster;
    r.setPixel(12, 12, 255, 0, 0, 255);
    r.setPixel(2, 2, 0, 0, 255, 255); // outside selection
    c.selection = rectMask(64, 64, const Rect.fromLTWH(10, 10, 8, 8));
    c.beginTransform();
    c.setTransform(const Affine.identity().translate(20, 0));
    c.commitTransform();
    expect(r.bytes[r.idx(32, 12) + 3], 255); // moved outside 10..18
    expect(r.bytes[r.idx(12, 12) + 3], 0); // original cleared
    expect(r.bytes[r.idx(2, 2) + 3], 255); // unselected untouched
    c.dispose();
  });

  test('StrokeDabStream matches generateDabs across multi-point pressure strokes', () {
    const jitterBrush = BrushDef(
      id: 'parity_test',
      name: 'Parity Test',
      category: BrushCategory.pen,
      spacing: 0.15,
      hardness: 0.75,
      opacity: 0.85,
      sizeJitter: 0.2,
      opacityJitter: 0.15,
      angleJitter: 18,
      scatter: 0.25,
      followDirection: true,
      pressureSize: true,
      pressureOpacity: true,
      minSizeRatio: 0.3,
      colorJitter: 0.12,
    );
    final pts = <StrokePoint>[
      const StrokePoint(10, 12, 0.25),
      const StrokePoint(18, 16, 0.55),
      const StrokePoint(31, 22, 0.90),
      const StrokePoint(45, 19, 0.45),
      const StrokePoint(62, 34, 0.80),
      const StrokePoint(78, 42, 0.30),
    ];

    for (final brush in [kBrushCatalog.first, jitterBrush]) {
      for (final fadeIn in [0.0, 18.0]) {
        const baseSize = 20.0;
        const opacityMul = 0.8;
        const color = 0xFFE4573D;
        const seed = 42;
        const gamma = 1.2;

        final batch = generateDabs(
          pts,
          brush,
          baseSize,
          opacityMul,
          color,
          seed: seed,
          pressureGamma: gamma,
          fadeInPx: fadeIn,
          fadeOutPx: 0,
        );
        final stream = StrokeDabStream(
          brush,
          baseSize,
          opacityMul,
          color,
          seed: seed,
          pressureGamma: gamma,
          fadeInPx: fadeIn,
        );
        for (final p in pts) {
          stream.addPoint(p);
        }

        // StrokeDabStream emits dabs incrementally per spacing step; generateDabs
        // calls resample(), which may append pts.last if a partial trailing step > 0.01 remains.
        expect(stream.dabs.length, anyOf(batch.length, batch.length - 1),
            reason: 'unexpected dab count delta for ${brush.id} fadeIn=$fadeIn');
        for (var i = 0; i < stream.dabs.length; i++) {
          final a = stream.dabs[i];
          final b = batch[i];
          expect(a.x, closeTo(b.x, 1e-9));
          expect(a.y, closeTo(b.y, 1e-9));
          expect(a.size, closeTo(b.size, 1e-9));
          expect(a.angle, closeTo(b.angle, 1e-9));
          expect(a.opacity, closeTo(b.opacity, 1e-9));
          expect(a.r, b.r);
          expect(a.g, b.g);
          expect(a.b, b.b);
        }

        // Resetting and re-streaming yields identical dabs.
        stream.reset();
        for (final p in pts) {
          stream.addPoint(p);
        }
        expect(stream.dabs.length, anyOf(batch.length, batch.length - 1));
      }
    }

    // Spacing-aligned multi-point pressure stroke achieves exact 1:1 dab count parity.
    const alignedBrush = BrushDef(
      id: 'aligned_test',
      name: 'Aligned Test',
      category: BrushCategory.pen,
      spacing: 0.25, // 20 * 0.25 = 5.0 px spacing
      pressureSize: true,
      pressureOpacity: true,
    );
    const alignedPts = [
      StrokePoint(10, 10, 0.2),
      StrokePoint(25, 10, 0.7),
      StrokePoint(25, 35, 0.9),
      StrokePoint(40, 35, 0.4),
    ];
    final alignedBatch = generateDabs(alignedPts, alignedBrush, 20, 1.0, 0xFF123456);
    final alignedStream = StrokeDabStream(alignedBrush, 20, 1.0, 0xFF123456);
    for (final p in alignedPts) {
      alignedStream.addPoint(p);
    }
    expect(alignedStream.dabs.length, alignedBatch.length);
    for (var i = 0; i < alignedBatch.length; i++) {
      expect(alignedStream.dabs[i].x, closeTo(alignedBatch[i].x, 1e-9));
      expect(alignedStream.dabs[i].y, closeTo(alignedBatch[i].y, 1e-9));
      expect(alignedStream.dabs[i].size, closeTo(alignedBatch[i].size, 1e-9));
      expect(alignedStream.dabs[i].opacity, closeTo(alignedBatch[i].opacity, 1e-9));
    }
  });

  test('fillExpansion dilates (2) and erodes (-2) coverage bounds cleanly', () async {
    Raster buildBoxLayer() {
      final r = Raster(64, 64);
      // 2px closed wall around [18..45]x[18..45], leaving a 28x28 empty interior.
      for (var y = 16; y <= 47; y++) {
        for (var x = 16; x <= 47; x++) {
          final isWall = x < 18 || x > 45 || y < 18 || y > 45;
          if (isWall) r.setPixel(x, y, 0, 0, 0, 255);
        }
      }
      return r;
    }

    // Pure mask bounds check for 0, +2, -2.
    final base = buildBoxLayer();
    FillMask runMask(int expansion) => fillMask(FillJob(
          base.bytes,
          64,
          64,
          32,
          32,
          0xFF00AAFF,
          0,
          true,
          antialias: false,
          expansion: expansion,
        ));

    final m0 = runMask(0);
    final mPos = runMask(2);
    final mNeg = runMask(-2);
    expect(m0.rect, const Rect.fromLTRB(18, 18, 46, 46));
    expect(mPos.rect, const Rect.fromLTRB(16, 16, 48, 48));
    expect(mNeg.rect, const Rect.fromLTRB(20, 20, 44, 44));

    // Controller fillAt integration for fillExpansion = 2 and -2.
    final cPos = makeController();
    cPos.doc.activeLayer.raster.bytes.setAll(0, buildBoxLayer().bytes);
    cPos.setColor(const Color(0xFF00AAFF));
    cPos.fillTolerance = 0;
    cPos.fillAntialias = false;
    cPos.fillExpansion = 2;
    await cPos.fillAt(const Offset(32, 32));
    final rPos = cPos.doc.activeLayer.raster;
    // Dilated fill overwrites the 2px wall up to (16, 16) and (47, 47).
    expect(rPos.bytes[rPos.idx(16, 16)], 0);
    expect(rPos.bytes[rPos.idx(16, 16) + 1], 0xAA);
    expect(rPos.bytes[rPos.idx(16, 16) + 2], 0xFF);
    expect(rPos.bytes[rPos.idx(15, 15) + 3], 0);
    cPos.dispose();

    final cNeg = makeController();
    cNeg.doc.activeLayer.raster.bytes.setAll(0, buildBoxLayer().bytes);
    cNeg.setColor(const Color(0xFF00AAFF));
    cNeg.fillTolerance = 0;
    cNeg.fillAntialias = false;
    cNeg.fillExpansion = -2;
    await cNeg.fillAt(const Offset(32, 32));
    final rNeg = cNeg.doc.activeLayer.raster;
    // Eroded fill leaves 2px gap inside [18..19] and fills from (20, 20) inward.
    expect(rNeg.bytes[rNeg.idx(18, 18) + 3], 0);
    expect(rNeg.bytes[rNeg.idx(19, 19) + 3], 0);
    expect(rNeg.bytes[rNeg.idx(20, 20) + 3], 255);
    expect(rNeg.bytes[rNeg.idx(20, 20) + 2], 0xFF);
    expect(rNeg.bytes[rNeg.idx(43, 43) + 3], 255);
    expect(rNeg.bytes[rNeg.idx(44, 44) + 3], 0);
    cNeg.dispose();
  });

  test('selection copy, cut, paste, and duplicate preserve RGBA onto Pasted layers', () {
    final c = makeController();
    final base = c.doc.activeLayer.raster;
    base.setPixel(12, 14, 210, 90, 40, 255);
    base.setPixel(15, 16, 30, 180, 220, 200);
    base.setPixel(4, 4, 10, 20, 30, 255); // outside selection

    c.selection = rectMask(64, 64, const Rect.fromLTWH(10, 10, 12, 12));
    expect(c.hasClipboard, isFalse);
    expect(c.copySelection(), isTrue);
    expect(c.hasClipboard, isTrue);

    expect(c.cutSelection(), isTrue);
    // Selected pixels cleared on source layer; outside pixel untouched.
    expect(base.bytes[base.idx(12, 14) + 3], 0);
    expect(base.bytes[base.idx(15, 16) + 3], 0);
    expect(base.bytes[base.idx(4, 4) + 3], 255);

    expect(c.pasteClipboard(), isTrue);
    expect(c.doc.layers.length, 2);
    expect(c.doc.activeLayer.name, 'Pasted');
    final pasted = c.doc.activeLayer.raster;
    expect(pasted.bytes[pasted.idx(12, 14)], 210);
    expect(pasted.bytes[pasted.idx(12, 14) + 1], 90);
    expect(pasted.bytes[pasted.idx(12, 14) + 2], 40);
    expect(pasted.bytes[pasted.idx(12, 14) + 3], 255);
    expect(pasted.bytes[pasted.idx(15, 16)], 30);
    expect(pasted.bytes[pasted.idx(15, 16) + 1], 180);
    expect(pasted.bytes[pasted.idx(15, 16) + 2], 220);
    expect(pasted.bytes[pasted.idx(15, 16) + 3], 200);
    expect(pasted.bytes[pasted.idx(4, 4) + 3], 0);

    expect(c.duplicateSelection(enterTransform: true), isTrue);
    expect(c.doc.layers.length, 3);
    expect(c.doc.activeLayer.name, 'Pasted');
    expect(c.transforming, isTrue);
    c.commitTransform();
    expect(c.transforming, isFalse);
    final dup = c.doc.activeLayer.raster;
    expect(dup.bytes[dup.idx(12, 14)], 210);
    expect(dup.bytes[dup.idx(12, 14) + 1], 90);
    expect(dup.bytes[dup.idx(12, 14) + 2], 40);
    expect(dup.bytes[dup.idx(12, 14) + 3], 255);
    c.dispose();
  });

  test('transform magnetic snap guides and quick ops (nudge, flip, rotate, center, fit)', () {
    final c = makeController(w: 64, h: 64);
    final r = c.doc.activeLayer.raster;
    // Asymmetric 8x8 block inside [8..16)x[8..16) whose center is (12, 12).
    for (var y = 8; y < 16; y++) {
      for (var x = 8; x < 16; x++) {
        r.setPixel(x, y, x < 12 ? 255 : 0, y < 12 ? 255 : 0, 128, 255);
      }
    }
    c.selection = rectMask(64, 64, const Rect.fromLTWH(8, 8, 8, 8));
    c.snapEnabled = true;

    c.beginTransform();
    expect(c.transforming, isTrue);
    expect(c.transformBounds, const Rect.fromLTWH(8, 8, 8, 8));

    c.transformNudge(10, 0);
    expect(c.transform.tx, closeTo(10, 1e-6));
    expect(c.snapGuideX, isFalse);
    expect(c.snapGuideY, isFalse);

    // Center of [8..16) is (12, 12); canvas center is (32, 32).
    // Translating by (19, 21) puts center at (31, 33), within snap threshold -> snaps to (32, 32).
    c.setTransformWithSnap(const Affine.identity().translate(19, 21));
    expect(c.snapGuideX, isTrue);
    expect(c.snapGuideY, isTrue);
    expect(c.transform.tx, closeTo(20, 1e-6));
    expect(c.transform.ty, closeTo(20, 1e-6));

    // Quick ops operate around current transformed center without throwing.
    c.transformFlipH();
    c.transformFlipV();
    c.transformRotate90();
    c.transformNudge(3, -4);
    expect(c.snapGuideX, isFalse);
    expect(c.snapGuideY, isFalse);

    c.transformCenter();
    expect(c.snapGuideX, isTrue);
    expect(c.snapGuideY, isTrue);

    c.transformFitToCanvas();
    expect(c.snapGuideX, isTrue);
    expect(c.snapGuideY, isTrue);
    // 8x8 fitted to 64x64 scales by 8x.
    expect(c.transform.a.abs(), closeTo(8.0, 1e-5));

    c.commitTransform();
    expect(c.transforming, isFalse);
    expect(c.snapGuideX, isFalse);
    expect(c.snapGuideY, isFalse);
    expect(alphaSum(r), greaterThan(0));
    // Verify pixels now span toward the edges of the 64x64 canvas.
    expect(r.bytes[r.idx(4, 4) + 3], 255);
    expect(r.bytes[r.idx(59, 59) + 3], 255);
    c.dispose();
  });

  test('QuickShape snaps straightish stroke to Line and stamps clean pixels', () async {
    final c = makeController(w: 128, h: 128);
    c.quickShapeEnabled = true;
    c.snapEnabled = true;
    c.stabilizer = 0;
    c.brushSize = 6;
    c.setColor(const Color(0xFF1E40AF));
    c.setTool(ToolType.brush);

    c.pointerDown(const Offset(16, 40), 1);
    c.pointerMove(const Offset(36, 41), 1);
    c.pointerMove(const Offset(56, 39.5), 1);
    c.pointerMove(const Offset(76, 40.5), 1);
    c.pointerMove(const Offset(96, 40), 1);

    final snapped = c.trySnapQuickShape();
    expect(snapped, isTrue);
    expect(c.quickShapeSnapped, isTrue);
    expect(c.quickShapeLabel, 'Line');
    expect(c.liveDabs, isNotEmpty);

    await c.pointerUp(const Offset(96, 40));
    expect(c.quickShapeSnapped, isFalse);
    expect(c.quickShapeLabel, isNull);
    final r = c.doc.activeLayer.raster;
    expect(alphaSum(r), greaterThan(0));
    // Clean snapped horizontal line at y = 40 passes through midpoints.
    expect(r.bytes[r.idx(56, 40) + 3], greaterThan(0));
    expect(r.bytes[r.idx(56, 40) + 2], 0xAF);
    c.dispose();
  });

  test('paper templates, text italic commit, and layer flip work and undo cleanly', () async {
    final c = makeController(w: 128, h: 64);

    // GoodNotes paper templates & warm tint.
    c.setPaperTemplate(PaperTemplate.cornell, warmTint: true);
    expect(c.paperTemplate, PaperTemplate.cornell);
    expect(c.paperWarmTint, isTrue);
    for (final tmpl in PaperTemplate.values) {
      c.setPaperTemplate(tmpl);
      expect(c.paperTemplate, tmpl);
    }

    // Text commit with italic & bold renders pixels onto layer and is undoable.
    c.setColor(const Color(0xFF111111));
    await c.commitText(
      'Note',
      24,
      'Manrope',
      const Offset(8, 8),
      bold: true,
      italic: true,
    );
    expect(alphaSum(c.doc.activeLayer.raster), greaterThan(0));
    c.undoAction();
    expect(alphaSum(c.doc.activeLayer.raster), 0);

    // Layer horizontal & vertical flip.
    final r = c.doc.activeLayer.raster;
    r.setPixel(5, 10, 12, 34, 56, 255);
    c.flipLayer(horizontal: true);
    expect(r.bytes[r.idx(122, 10) + 3], 255);
    expect(r.bytes[r.idx(122, 10)], 12);
    expect(r.bytes[r.idx(5, 10) + 3], 0);

    c.flipLayer(horizontal: false);
    expect(r.bytes[r.idx(122, 53) + 3], 255);
    expect(r.bytes[r.idx(122, 10) + 3], 0);

    c.undoAction();
    expect(r.bytes[r.idx(122, 10) + 3], 255);
    c.dispose();
  });
}