import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pixstudio/core/blend.dart';
import 'package:pixstudio/core/raster.dart';
import 'package:pixstudio/core/stroke.dart';
import 'package:pixstudio/engine/brush.dart';
import 'package:pixstudio/engine/dabs.dart';
import 'package:pixstudio/engine/document.dart';
import 'package:pixstudio/engine/rulers.dart';
import 'package:pixstudio/engine/transform.dart';
import 'package:pixstudio/state/editor_controller.dart';
import 'package:pixstudio/state/persistence.dart';

Directory _makeTempDir(String tag) {
  final dir = Directory.systemTemp.createTempSync('pix_overhaul_${tag}_');
  addTearDown(() {
    if (dir.existsSync()) {
      dir.deleteSync(recursive: true);
    }
  });
  return dir;
}

EditorController _makeController({
  int w = 128,
  int h = 128,
  String projectId = 'overhaul_test',
  ProjectStore? store,
}) {
  final effectiveStore = store ?? ProjectStore(root: _makeTempDir('ctrl'));
  final doc = PaintDocument(
    width: w,
    height: h,
    frames: [
      Frame(layers: [
        PaintLayer(id: 'base', name: 'Layer 1', raster: Raster(w, h)),
      ]),
    ],
  );
  final c = EditorController(doc: doc, projectId: projectId, store: effectiveStore);
  c.timelapseEnabled = false;
  c.pressureEnabled = false;
  addTearDown(() async {
    await c.saveNow();
    c.dispose();
  });
  return c;
}

Future<void> _paintLineStroke(
  EditorController c,
  Offset from,
  Offset to, {
  double pressure = 1.0,
  int steps = 4,
}) async {
  c.pointerDown(from, pressure);
  for (var i = 1; i <= steps; i++) {
    c.pointerMove(Offset.lerp(from, to, i / steps)!, pressure);
  }
  await c.pointerUp(to);
}

int _alphaSum(Raster r) {
  var s = 0;
  for (var i = 3; i < r.bytes.length; i += 4) {
    s += r.bytes[i];
  }
  return s;
}

(int, int, int, int) _rgbaAt(Raster r, int x, int y) {
  final i = r.idx(x, y);
  return (r.bytes[i], r.bytes[i + 1], r.bytes[i + 2], r.bytes[i + 3]);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('1. Region Undo/Redo & Monotonic Versions', () {
    test(
      '12 consecutive brush/eraser strokes strictly bump layer.version and round-trip 12 undos/redos',
      () async {
        final c = _makeController(w: 128, h: 128);
        final layer = c.doc.activeLayer;
        final blankBytes = Uint8List.fromList(layer.raster.bytes);
        expect(_alphaSum(layer.raster), 0);

        final snapshots = <Uint8List>[blankBytes];
        var lastVersion = layer.version;

        // 9 brush strokes at distinct grid coordinates + 3 eraser strokes
        // overlapping edges of the painted strokes.
        final brushCoords = <(Offset, Offset, Color)>[
          (const Offset(16, 16), const Offset(28, 16), const Color(0xFFE53935)),
          (const Offset(48, 16), const Offset(60, 16), const Color(0xFF1E88E5)),
          (const Offset(80, 16), const Offset(92, 16), const Color(0xFF43A047)),
          (const Offset(16, 48), const Offset(28, 48), const Color(0xFFFB8C00)),
          (const Offset(48, 48), const Offset(60, 48), const Color(0xFF8E24AA)),
          (const Offset(80, 48), const Offset(92, 48), const Color(0xFF00ACC1)),
          (const Offset(16, 80), const Offset(28, 80), const Color(0xFFFDD835)),
          (const Offset(48, 80), const Offset(60, 80), const Color(0xFFD81B60)),
          (const Offset(80, 80), const Offset(92, 80), const Color(0xFF3949AB)),
        ];

        c.setTool(ToolType.brush);
        c.brushSize = 12;
        c.brushOpacity = 1.0;

        for (final (from, to, color) in brushCoords) {
          c.setColor(color);
          await _paintLineStroke(c, from, to);
          expect(layer.version, greaterThan(lastVersion));
          lastVersion = layer.version;
          snapshots.add(Uint8List.fromList(layer.raster.bytes));
        }

        c.setTool(ToolType.eraser);
        c.brushSize = 8;
        final eraserCoords = <(Offset, Offset)>[
          (const Offset(22, 16), const Offset(22, 22)),
          (const Offset(54, 48), const Offset(54, 54)),
          (const Offset(86, 80), const Offset(86, 86)),
        ];
        for (final (from, to) in eraserCoords) {
          await _paintLineStroke(c, from, to);
          expect(layer.version, greaterThan(lastVersion));
          lastVersion = layer.version;
          snapshots.add(Uint8List.fromList(layer.raster.bytes));
        }

        expect(c.undo.undoCount, 12);
        final finalBytes = Uint8List.fromList(layer.raster.bytes);
        expect(finalBytes, isNot(equals(blankBytes)));

        // 12 undos -> verify strictly monotonic version & exact per-step restore.
        for (var i = 11; i >= 0; i--) {
          c.undoAction();
          final curLayer = c.doc.activeLayer;
          expect(curLayer.version, greaterThan(lastVersion));
          lastVersion = curLayer.version;
          expect(curLayer.raster.bytes, equals(snapshots[i]),
              reason: 'undo back to state $i');
        }
        expect(c.undo.canUndo, isFalse);
        expect(c.doc.activeLayer.raster.bytes, equals(blankBytes));
        expect(_alphaSum(c.doc.activeLayer.raster), 0);

        // 12 redos -> verify strictly monotonic version & exact final pixel state.
        for (var i = 1; i <= 12; i++) {
          c.redoAction();
          final curLayer = c.doc.activeLayer;
          expect(curLayer.version, greaterThan(lastVersion));
          lastVersion = curLayer.version;
          expect(curLayer.raster.bytes, equals(snapshots[i]),
              reason: 'redo forward to state $i');
        }
        expect(c.undo.canRedo, isFalse);
        expect(c.doc.activeLayer.raster.bytes, equals(finalBytes));
      },
    );

    test(
      'structural undo and redo strictly bump layer.version even without pixel writes',
      () async {
        final c = _makeController(w: 128, h: 128);
        c.setColor(const Color(0xFF00AAFF));
        c.setTool(ToolType.brush);
        c.brushSize = 10;
        await _paintLineStroke(c, const Offset(20, 20), const Offset(40, 20));

        var lastVersion = c.doc.activeLayer.version;
        c.updateLayerProps((l) => l.opacity = 0.5);
        c.updateLayerProps((l) => l.blend = PixBlend.multiply);
        c.updateLayerProps((l) => l.visible = false);

        // Structural undos restore a copied PaintLayer; verify doc.activeLayer.version
        // strictly increases on each undo.
        for (var i = 0; i < 3; i++) {
          c.undoAction();
          expect(c.doc.activeLayer.version, greaterThan(lastVersion));
          lastVersion = c.doc.activeLayer.version;
        }
        expect(c.doc.activeLayer.opacity, 1.0);
        expect(c.doc.activeLayer.blend, PixBlend.normal);
        expect(c.doc.activeLayer.visible, isTrue);

        for (var i = 0; i < 3; i++) {
          c.redoAction();
          expect(c.doc.activeLayer.version, greaterThan(lastVersion));
          lastVersion = c.doc.activeLayer.version;
        }
        expect(c.doc.activeLayer.opacity, 0.5);
        expect(c.doc.activeLayer.blend, PixBlend.multiply);
        expect(c.doc.activeLayer.visible, isFalse);
      },
    );
  });

  group('2. Duplicate-Frame Undo & Persistence Isolation', () {
    test(
      'duplicateFrame undo/redo on Frame 1 leaves Frame 0 pixels 100% intact',
      () async {
        final c = _makeController(w: 64, h: 64);
        c.setTool(ToolType.brush);
        c.brushSize = 8;
        c.setColor(const Color(0xFFFF0000));
        await _paintLineStroke(c, const Offset(10, 12), const Offset(26, 12));

        // Duplicate Frame 0 -> Frame 1 shares the same layer id.
        c.duplicateFrame();
        expect(c.doc.frames.length, 2);
        expect(c.doc.frameIndex, 1);
        expect(
          c.doc.frames[1].layers.first.id,
          equals(c.doc.frames[0].layers.first.id),
        );

        // Paint distinct pixels on Frame 0 so Frame 0 and Frame 1 diverge.
        c.gotoFrame(0);
        c.setColor(const Color(0xFF0000FF));
        await _paintLineStroke(c, const Offset(36, 44), const Offset(52, 44));
        final frame0Expected =
            Uint8List.fromList(c.doc.frames[0].layers.first.raster.bytes);

        // Switch to Frame 1 and paint distinct green pixels.
        c.gotoFrame(1);
        final frame1BeforeStroke =
            Uint8List.fromList(c.doc.frames[1].layers.first.raster.bytes);
        c.setColor(const Color(0xFF00CC44));
        await _paintLineStroke(c, const Offset(12, 48), const Offset(48, 48));
        final frame1AfterStroke =
            Uint8List.fromList(c.doc.frames[1].layers.first.raster.bytes);
        expect(frame1AfterStroke, isNot(equals(frame1BeforeStroke)));

        // Undo on Frame 1 -> Frame 1 reverts, Frame 0 stays 100% intact.
        c.undoAction();
        expect(
          c.doc.frames[1].layers.first.raster.bytes,
          equals(frame1BeforeStroke),
        );
        expect(
          c.doc.frames[0].layers.first.raster.bytes,
          equals(frame0Expected),
        );

        // Redo on Frame 1 -> Frame 1 re-applies, Frame 0 stays 100% intact.
        c.redoAction();
        expect(
          c.doc.frames[1].layers.first.raster.bytes,
          equals(frame1AfterStroke),
        );
        expect(
          c.doc.frames[0].layers.first.raster.bytes,
          equals(frame0Expected),
        );
      },
    );

    test(
      'ProjectStore.save and load isolate duplicate-ID frames with zero overwrite',
      () async {
        final store = ProjectStore(root: _makeTempDir('dup_persist'));
        final c = _makeController(
          w: 64,
          h: 64,
          projectId: 'dup_frames',
          store: store,
        );

        // Paint Frame 0.
        c.setTool(ToolType.brush);
        c.brushSize = 10;
        c.setColor(const Color(0xFFE53935));
        await _paintLineStroke(c, const Offset(12, 16), const Offset(28, 16));

        // Duplicate into Frame 1 (identical layer ID) and paint distinct artwork.
        c.duplicateFrame();
        expect(
          c.doc.frames[1].layers.first.id,
          equals(c.doc.frames[0].layers.first.id),
        );
        c.setColor(const Color(0xFF2E7D32));
        await _paintLineStroke(c, const Offset(20, 44), const Offset(50, 44));

        final f0Bytes =
            Uint8List.fromList(c.doc.frames[0].layers.first.raster.bytes);
        final f1Bytes =
            Uint8List.fromList(c.doc.frames[1].layers.first.raster.bytes);
        expect(f0Bytes, isNot(equals(f1Bytes)));

        await store.save(c.doc, 'dup_frames');
        final loaded = await store.load('dup_frames');
        expect(loaded, isNotNull);
        expect(loaded!.frames.length, 2);
        expect(
          loaded.frames[0].layers.first.id,
          equals(loaded.frames[1].layers.first.id),
        );
        expect(loaded.frames[0].layers.first.raster.bytes, equals(f0Bytes));
        expect(loaded.frames[1].layers.first.raster.bytes, equals(f1Bytes));
      },
    );
  });

  group('3. Lazy Rope & Post-Correction Stabilizer', () {
    test(
      'RopeStabilizer suppresses jitter, pulls anchor smoothly behind cursor, and finish() releases slack',
      () {
        final rope = RopeStabilizer(6);
        expect(rope.radiusPx, 3.0 + 6 * 4.5);

        final p0 = rope.feed(const StrokePoint(0, 0, 0.5));
        expect(p0.offset, Offset.zero);
        expect(rope.cursor?.offset, Offset.zero);
        expect(rope.anchor?.offset, Offset.zero);

        // Jitter inside slack circle should keep anchor stationary.
        for (final pt in const [
          StrokePoint(8, 10, 0.6),
          StrokePoint(-9, -7, 0.7),
          StrokePoint(12, -8, 0.4),
        ]) {
          rope.feed(pt);
          expect(rope.anchor?.offset, Offset.zero);
        }

        // Move rightward with alternating +-18px vertical jitter.
        final cursors = <StrokePoint>[];
        final anchors = <StrokePoint>[];
        for (var i = 1; i <= 12; i++) {
          final x = i * 20.0;
          final y = (i.isEven ? 18.0 : -18.0);
          final cPt = StrokePoint(x, y, 0.8);
          final aPt = rope.feed(cPt);
          cursors.add(cPt);
          anchors.add(aPt);
        }

        // Measure vertical oscillation (sum of |dy|) to verify smoothing.
        double totalAbsDy(List<StrokePoint> pts) {
          var s = 0.0;
          for (var i = 1; i < pts.length; i++) {
            s += (pts[i].y - pts[i - 1].y).abs();
          }
          return s;
        }

        expect(totalAbsDy(anchors), lessThan(totalAbsDy(cursors) * 0.5));
        expect(rope.anchor!.x, lessThan(rope.cursor!.x));
        final tetherLen = (rope.cursor!.offset - rope.anchor!.offset).distance;
        expect(tetherLen, closeTo(rope.radiusPx, 1e-6));

        final prevAnchor = rope.anchor!;
        final tail = rope.finish(rope.cursor!);
        expect(tail, isNotEmpty);
        for (var i = 0; i < tail.length; i++) {
          final distNow = (rope.cursor!.offset - tail[i].offset).distance;
          final distPrev = i == 0
              ? (rope.cursor!.offset - prevAnchor.offset).distance
              : (rope.cursor!.offset - tail[i - 1].offset).distance;
          expect(distNow, lessThan(distPrev));
        }
        expect(rope.anchor, equals(tail.last));
      },
    );

    test(
      'EditorController StabilizerMode.rope populates ropeCursor/ropeAnchor during stroke and clears on pointerUp and cancelStroke',
      () async {
        final c = _makeController(w: 128, h: 128);
        c.setTool(ToolType.brush);
        c.stabilizerMode = StabilizerMode.rope;
        c.stabilizer = 5;
        c.brushSize = 10;
        c.setColor(const Color(0xFF1565C0));

        // 1. Complete stroke via pointerUp.
        c.pointerDown(const Offset(16, 32), 1.0);
        expect(c.ropeCursor, const Offset(16, 32));
        expect(c.ropeAnchor, const Offset(16, 32));

        c.pointerMove(const Offset(80, 32), 1.0);
        expect(c.ropeCursor, const Offset(80, 32));
        expect(c.ropeAnchor, isNotNull);
        expect(c.ropeAnchor!.dx, greaterThan(16));
        expect(c.ropeAnchor!.dx, lessThan(80));

        await c.pointerUp(const Offset(80, 32));
        expect(c.ropeCursor, isNull);
        expect(c.ropeAnchor, isNull);
        expect(_alphaSum(c.doc.activeLayer.raster), greaterThan(0));
        expect(c.undo.undoCount, 1);

        final afterFirst =
            Uint8List.fromList(c.doc.activeLayer.raster.bytes);

        // 2. Cancelled stroke via cancelStroke.
        c.pointerDown(const Offset(16, 90), 1.0);
        c.pointerMove(const Offset(75, 90), 1.0);
        expect(c.ropeCursor, const Offset(75, 90));
        expect(c.ropeAnchor, isNotNull);

        c.cancelStroke();
        expect(c.ropeCursor, isNull);
        expect(c.ropeAnchor, isNull);
        expect(c.liveDabs, isEmpty);
        expect(c.undo.undoCount, 1);
        expect(c.doc.activeLayer.raster.bytes, equals(afterFirst));
      },
    );

    test(
      'smoothPathCentered at level 6 preserves endpoints and retains sharp V-bend corner',
      () {
        final pts = <StrokePoint>[
          const StrokePoint(0, 0, 0.2),
          const StrokePoint(10, 20, 0.4),
          const StrokePoint(20, 40, 0.6),
          const StrokePoint(30, 60, 0.8),
          const StrokePoint(40, 80, 0.9),
          const StrokePoint(50, 100, 1.0), // sharp V-bend apex
          const StrokePoint(60, 80, 0.9),
          const StrokePoint(70, 60, 0.8),
          const StrokePoint(80, 40, 0.6),
          const StrokePoint(90, 20, 0.4),
          const StrokePoint(100, 0, 0.2),
        ];

        final smoothed = smoothPathCentered(pts, 6);
        expect(smoothed.length, pts.length);
        expect(smoothed.first.offset, pts.first.offset);
        expect(smoothed.last.offset, pts.last.offset);

        // Apex at index 5 must remain close to (50, 100) rather than collapsing flat.
        const apexIdx = 5;
        final apexDist =
            (smoothed[apexIdx].offset - pts[apexIdx].offset).distance;
        expect(smoothed[apexIdx].y, greaterThan(85.0));
        expect(apexDist, lessThan(15.0));
      },
    );
  });

  group('4. rasterOpaqueBounds + Tight Transform + resetTransform', () {
    test(
      'rasterOpaqueBounds returns null on blank raster and tight rect on 20x20 square',
      () {
        final blank = Raster(256, 256);
        expect(rasterOpaqueBounds(blank), isNull);

        for (var y = 70; y < 90; y++) {
          for (var x = 60; x < 80; x++) {
            blank.setPixel(x, y, 220, 100, 50, 255);
          }
        }
        expect(
          rasterOpaqueBounds(blank),
          const Rect.fromLTWH(60, 70, 20, 20),
        );
      },
    );

    test(
      'beginTransform computes tight bounds, bumps transformRev, resetTransform resets, commitTransform & undo work cleanly',
      () {
        final c = _makeController(w: 256, h: 256);
        final layer = c.doc.activeLayer;
        for (var y = 70; y < 90; y++) {
          for (var x = 60; x < 80; x++) {
            layer.raster.setPixel(x, y, 200, 80, 40, 255);
          }
        }
        final preTransformBytes = Uint8List.fromList(layer.raster.bytes);
        expect(c.selection, isNull);
        final revBefore = c.transformRev;

        c.beginTransform();
        expect(c.transforming, isTrue);
        expect(c.transformRev, revBefore + 1);
        expect(c.transformBounds, const Rect.fromLTWH(60, 70, 20, 20));

        // Apply translate + non-uniform edge scale + rotate.
        c.setTransform(
          const Affine.identity()
              .translate(25, -15)
              .scale(1.8, 0.7, 70, 80)
              .rotate(35, 70, 80),
        );
        expect(c.transform.tx, isNot(0));
        expect(c.transform.a, isNot(1));

        // Reset back to exact identity.
        c.resetTransform();
        expect(c.transform.a, 1);
        expect(c.transform.b, 0);
        expect(c.transform.c, 0);
        expect(c.transform.d, 1);
        expect(c.transform.tx, 0);
        expect(c.transform.ty, 0);

        // Re-apply translate (15, -20) + uniform 1.5x scale around translated center (85, 60).
        c.setTransform(
          const Affine.identity().translate(15, -20).scale(1.5, 1.5, 85, 60),
        );
        c.commitTransform();
        expect(c.transforming, isFalse);

        final postBounds = rasterOpaqueBounds(layer.raster);
        expect(postBounds, isNotNull);
        expect(postBounds!.width, inInclusiveRange(29, 32));
        expect(postBounds.height, inInclusiveRange(29, 32));
        expect(postBounds.center.dx, closeTo(85, 1.5));
        expect(postBounds.center.dy, closeTo(60, 1.5));
        expect(_rgbaAt(layer.raster, 85, 60), (200, 80, 40, 255));
        // Region of old square outside new [70..100, 45..75] is cleared.
        expect(_rgbaAt(layer.raster, 62, 85).$4, 0);

        // Undo restores exact pre-transform pixels.
        c.undoAction();
        expect(layer.raster.bytes, equals(preTransformBytes));
        expect(
          rasterOpaqueBounds(layer.raster),
          const Rect.fromLTWH(60, 70, 20, 20),
        );
      },
    );
  });

  group('5. Canvas Crop & Resize (resizeCanvas) + Undo/Redo', () {
    test(
      'resizeCanvas crop (resample: false) keeps center marker, drops corner, and undo/redo restores 100%',
      () {
        final c = _makeController(w: 100, h: 80);
        final r = c.doc.activeLayer.raster;
        // Corner marker at (10, 10).
        r.setPixel(10, 10, 255, 0, 0, 255);
        // Center marker at (50, 40).
        r.setPixel(50, 40, 0, 255, 0, 255);
        final origBytes = Uint8List.fromList(r.bytes);

        c.resizeCanvas(60, 40, resample: false, align: Alignment.center);
        expect(c.doc.width, 60);
        expect(c.doc.height, 40);
        expect(c.doc.activeLayer.raster.width, 60);
        expect(c.doc.activeLayer.raster.height, 40);
        // With center alignment: dx = (60 - 100)/2 = -20, dy = (40 - 80)/2 = -20.
        expect(_rgbaAt(c.doc.activeLayer.raster, 30, 20), (0, 255, 0, 255));

        c.undoAction();
        expect(c.doc.width, 100);
        expect(c.doc.height, 80);
        expect(c.doc.activeLayer.raster.width, 100);
        expect(c.doc.activeLayer.raster.height, 80);
        expect(c.doc.activeLayer.raster.bytes, equals(origBytes));
        expect(_rgbaAt(c.doc.activeLayer.raster, 10, 10), (255, 0, 0, 255));
        expect(_rgbaAt(c.doc.activeLayer.raster, 50, 40), (0, 255, 0, 255));

        c.redoAction();
        expect(c.doc.width, 60);
        expect(c.doc.height, 40);
        expect(_rgbaAt(c.doc.activeLayer.raster, 30, 20), (0, 255, 0, 255));
      },
    );

    test(
      'resizeCanvas resample (resample: true) scales artwork and undo/redo restores 100%',
      () {
        final c = _makeController(w: 100, h: 80);
        final r = c.doc.activeLayer.raster;
        for (var y = 30; y < 50; y++) {
          for (var x = 40; x < 60; x++) {
            r.setPixel(x, y, 20, 90, 240, 255);
          }
        }
        final origBytes = Uint8List.fromList(r.bytes);

        c.resizeCanvas(160, 120, resample: true);
        expect(c.doc.width, 160);
        expect(c.doc.height, 120);
        expect(c.doc.activeLayer.raster.width, 160);
        expect(c.doc.activeLayer.raster.height, 120);

        final scaledBounds = rasterOpaqueBounds(c.doc.activeLayer.raster);
        expect(scaledBounds, isNotNull);
        expect(scaledBounds!.width, greaterThanOrEqualTo(30));
        expect(scaledBounds.height, greaterThanOrEqualTo(28));
        expect(_rgbaAt(c.doc.activeLayer.raster, 80, 60), (20, 90, 240, 255));

        c.undoAction();
        expect(c.doc.width, 100);
        expect(c.doc.height, 80);
        expect(c.doc.activeLayer.raster.bytes, equals(origBytes));

        c.redoAction();
        expect(c.doc.width, 160);
        expect(c.doc.height, 120);
        expect(_rgbaAt(c.doc.activeLayer.raster, 80, 60), (20, 90, 240, 255));
      },
    );
  });

  group('6. alphaLock & projectOntoEllipse edge guards', () {
    test(
      'alphaLock keeps 128-alpha strict while updating RGB on overlapping semi-transparent dabs and blocks eraser',
      () {
        final raster = Raster(32, 32);
        raster.setPixel(16, 16, 0, 0, 255, 128);

        final brush = brushById('dip_hard');
        final dabs = generateDabs(
          const [StrokePoint(14, 16, 1.0), StrokePoint(18, 16, 1.0)],
          brush,
          16,
          0.45,
          0xFFFF0000,
        );
        expect(dabs.length, greaterThan(1));

        stampDabs(raster, dabs, brush, alphaLock: true);
        final (r1, g1, b1, a1) = _rgbaAt(raster, 16, 16);
        expect(a1, 128);
        expect(r1, greaterThan(0));
        expect(b1, lessThan(255));
        expect(g1, 0);
        // Untouched transparent pixel must remain 0 alpha.
        expect(_rgbaAt(raster, 4, 4).$4, 0);

        // Eraser with alphaLock: true must leave alpha strictly 128.
        final eraser = brushById('eraser_hard');
        final eraseDabs = generateDabs(
          const [StrokePoint(14, 16, 1.0), StrokePoint(18, 16, 1.0)],
          eraser,
          16,
          1.0,
          0xFF000000,
        );
        stampDabs(raster, eraseDabs, eraser, alphaLock: true);
        expect(_rgbaAt(raster, 16, 16), (r1, g1, b1, 128));
      },
    );

    test(
      'projectOntoEllipse handles zero or degenerate semi-axes with finite Offset',
      () {
        final res = projectOntoEllipse(
          const Offset(5, 5),
          const Offset(50, 50),
          0,
          10,
        );
        expect(res.dx.isNaN, isFalse);
        expect(res.dy.isNaN, isFalse);
        expect(res.dx.isFinite, isTrue);
        expect(res.dy.isFinite, isTrue);
        expect(res, const Offset(50, 50));

        final resY0 = projectOntoEllipse(
          const Offset(5, 5),
          const Offset(50, 50),
          10,
          0,
        );
        expect(resY0.dx.isFinite && resY0.dy.isFinite, isTrue);
        expect(resY0, const Offset(50, 50));

        final resCenter = projectOntoEllipse(
          const Offset(50, 50),
          const Offset(50, 50),
          12,
          8,
        );
        expect(resCenter.dx.isFinite && resCenter.dy.isFinite, isTrue);
        expect(resCenter, const Offset(62, 50));
      },
    );
  });

  group('7. Rapid Raster.setPixel persistence invalidation', () {
    test(
      'ProjectStore.save detects direct Raster.setPixel mutation without layer.bump() and persists it',
      () async {
        final store = ProjectStore(root: _makeTempDir('rapid_setpixel'));
        final doc = PaintDocument(
          width: 32,
          height: 32,
          frames: [
            Frame(layers: [
              PaintLayer(id: 'base', name: 'Layer 1', raster: Raster(32, 32)),
            ]),
          ],
        );
        doc.activeLayer.raster.setPixel(2, 2, 255, 0, 0, 255);
        await store.save(doc, 'rapid_proj');

        final versionBefore = doc.activeLayer.version;
        // Mutate directly without calling layer.bump().
        doc.activeLayer.raster.setPixel(10, 10, 12, 234, 56, 255);
        expect(doc.activeLayer.version, versionBefore);

        await store.save(doc, 'rapid_proj');
        final loaded = await store.load('rapid_proj');
        expect(loaded, isNotNull);
        expect(_rgbaAt(loaded!.activeLayer.raster, 10, 10), (12, 234, 56, 255));
        expect(_rgbaAt(loaded.activeLayer.raster, 2, 2), (255, 0, 0, 255));
      },
    );
  });
}
