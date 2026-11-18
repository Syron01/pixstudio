import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pixstudio/core/raster.dart';
import 'package:pixstudio/engine/dabs.dart';
import 'package:pixstudio/engine/fill.dart';
import 'package:pixstudio/engine/rulers.dart';
import 'package:pixstudio/engine/selection.dart';
import 'package:pixstudio/engine/transform.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('1. Affine.rotate Matrix & Pivot Bug Fix', () {
    test('rotate left-multiplies consistently after horizontal flip', () {
      // Flip horizontally around pivot (50, 50)
      final flipped = const Affine.identity().scale(-1, 1, 50, 50);

      // Rotate 90 degrees clockwise around (50, 50)
      final rot90 = flipped.rotate(90, 50, 50);

      // Test point P = (60, 70).
      // After flip around (50, 50): dx = +10 -> -10, dy = +20 -> +20. Flipped pos = (40, 70).
      // Rotating (40, 70) 90 deg CW around (50, 50):
      // rel = (-10, 20). 90 deg CW in screen coords: (x', y') = (-y, x) = (-20, -10).
      // Final pos = (50 - 20, 50 - 10) = (30, 40).
      final pt = rot90.applyPoint(60, 70);
      expect(pt.dx, closeTo(30.0, 1e-6));
      expect(pt.dy, closeTo(40.0, 1e-6));
    });

    test('rotate preserves world pivot position exactly', () {
      const pivot = Offset(120, 80);
      // Arbitrary complex initial transform (translation + non-uniform scale)
      final initial = const Affine.identity()
          .translate(25, -15)
          .scale(1.5, 0.8, 100, 100);

      // Find which source point maps to pivot
      final d0 = initial.det;
      final ia = initial.d / d0, ib = -initial.b / d0;
      final ic = -initial.c / d0, id = initial.a / d0;
      final srcX = ia * (pivot.dx - initial.tx) + ib * (pivot.dy - initial.ty);
      final srcY = ic * (pivot.dx - initial.tx) + id * (pivot.dy - initial.ty);

      final mappedBefore = initial.applyPoint(srcX, srcY);
      expect(mappedBefore.dx, closeTo(pivot.dx, 1e-6));
      expect(mappedBefore.dy, closeTo(pivot.dy, 1e-6));

      // Rotate by arbitrary angle around pivot
      final rotated = initial.rotate(47.5, pivot.dx, pivot.dy);
      final mappedAfter = rotated.applyPoint(srcX, srcY);
      expect(mappedAfter.dx, closeTo(pivot.dx, 1e-6));
      expect(mappedAfter.dy, closeTo(pivot.dy, 1e-6));
    });

    test('four 90-degree rotations return exactly to initial transform', () {
      final initial = const Affine.identity()
          .scale(-1.2, 0.7, 40, 60)
          .translate(10, 20);
      var current = initial;
      for (var i = 0; i < 4; i++) {
        current = current.rotate(90, 40, 60);
      }
      expect(current.a, closeTo(initial.a, 1e-6));
      expect(current.b, closeTo(initial.b, 1e-6));
      expect(current.c, closeTo(initial.c, 1e-6));
      expect(current.d, closeTo(initial.d, 1e-6));
      expect(current.tx, closeTo(initial.tx, 1e-6));
      expect(current.ty, closeTo(initial.ty, 1e-6));
    });
  });

  group('2. Affine.applyAt Bilinear Interpolation & Premultiplied Alpha', () {
    test('interpolating white against transparent produces pure white without dark fringe', () {
      // 4x4 raster with pure white (255, 255, 255, 255) in top-left 2x2, transparent everywhere else
      final src = Raster(4, 4);
      src.setPixel(0, 0, 255, 255, 255, 255);
      src.setPixel(1, 0, 255, 255, 255, 255);
      src.setPixel(0, 1, 255, 255, 255, 255);
      src.setPixel(1, 1, 255, 255, 255, 255);

      // Translate by +0.5, +0.5 with bilinear filtering
      final xform = const Affine.identity().translate(0.5, 0.5);
      final dst = xform.apply(src, bilinear: true);

      // Pixel (2, 2) is on the anti-aliased edge (quarter-covered by pixel (1, 1))
      final idx = dst.idx(2, 2);
      final a = dst.bytes[idx + 3];
      expect(a, greaterThan(0));
      expect(a, lessThan(255));

      // With premultiplied alpha interpolation, the unpremultiplied RGB MUST be pure white (255, 255, 255)!
      // Straight-alpha interpolation would have produced dark grey (e.g. 64 or 128).
      final r = dst.bytes[idx];
      final g = dst.bytes[idx + 1];
      final b = dst.bytes[idx + 2];
      expect(r, 255, reason: 'Red channel should remain pure white, got $r');
      expect(g, 255, reason: 'Green channel should remain pure white, got $g');
      expect(b, 255, reason: 'Blue channel should remain pure white, got $b');
    });

    test('out-of-bounds taps do not repeat edge pixels or expand shapes', () {
      // 8x8 raster with a 2x2 solid block at (0, 0) to (1, 1)
      final src = Raster(8, 8);
      src.setPixel(0, 0, 200, 100, 50, 255);
      src.setPixel(1, 0, 200, 100, 50, 255);
      src.setPixel(0, 1, 200, 100, 50, 255);
      src.setPixel(1, 1, 200, 100, 50, 255);

      // Translate by -0.4, -0.4 (moving partially off-canvas to the top-left)
      final xform = const Affine.identity().translate(-0.4, -0.4);
      final dst = xform.apply(src, bilinear: true);

      // Pixels that sampled outside the source (where fx < 0 or fy < 0)
      // must fade alpha naturally towards 0, not clamp and repeat full opacity!
      final i00 = dst.idx(0, 0);
      final a00 = dst.bytes[i00 + 3];
      // Since it shifted up-left, (0, 0) in destination corresponds to (0.4, 0.4) in source
      expect(a00, 255);

      // And far outside should be completely empty
      expect(dst.bytes[dst.idx(4, 4) + 3], 0);
    });
  });

  group('3. polygonMask Off-Canvas 1px Edge Artifact Fix', () {
    test('lasso polygon entirely off-canvas left does not select x=0', () {
      final mask = polygonMask(50, 50, const [
        Offset(-50, 10),
        Offset(-10, 10),
        Offset(-10, 40),
        Offset(-50, 40),
      ]);
      expect(maskIsEmpty(mask), isTrue);
      for (var y = 0; y < 50; y++) {
        expect(mask.bytes[mask.idx(0, y) + 3], 0,
            reason: 'Off-canvas lasso must not select x=0 at y=$y');
      }
    });

    test('lasso polygon entirely off-canvas right does not select x=w-1', () {
      final mask = polygonMask(50, 50, const [
        Offset(60, 10),
        Offset(100, 10),
        Offset(100, 40),
        Offset(60, 40),
      ]);
      expect(maskIsEmpty(mask), isTrue);
      for (var y = 0; y < 50; y++) {
        expect(mask.bytes[mask.idx(49, y) + 3], 0,
            reason: 'Off-canvas lasso must not select x=w-1 at y=$y');
      }
    });

    test('lasso crossing canvas edge clips cleanly without boundary lines', () {
      final mask = polygonMask(50, 50, const [
        Offset(-20, 10),
        Offset(20, 10),
        Offset(20, 40),
        Offset(-20, 40),
      ]);
      expect(maskIsEmpty(mask), isFalse);
      // In-canvas section from x=0 to x=20, y=10..40 should be selected
      expect(mask.bytes[mask.idx(10, 25) + 3], 255);
      expect(mask.bytes[mask.idx(0, 25) + 3], 255);
      // Beyond x=20 should not be selected
      expect(mask.bytes[mask.idx(25, 25) + 3], 0);
      // Above y=10 should not be selected
      expect(mask.bytes[mask.idx(10, 5) + 3], 0);
    });
  });

  group('4. wandMask Transparent Pixel Matching', () {
    test('wand floods across transparent pixels with different residual RGB', () {
      final r = Raster(10, 10);
      // Seed at (0, 0) is clean (0, 0, 0, 0)
      // Pixel at (1, 0) has residual red RGB from an erased stroke: (255, 0, 0, 0)
      r.setPixel(1, 0, 255, 0, 0, 0);
      // Pixel at (2, 0) has residual green RGB: (0, 255, 0, 0)
      r.setPixel(2, 0, 0, 255, 0, 0);
      // Pixel at (3, 0) is (0, 0, 0, 0)
      // Pixel at (4, 0) is an opaque wall
      r.setPixel(4, 0, 255, 255, 255, 255);

      final mask = wandMask(r, 0, 0, 0);
      // All transparent pixels should be selected, including residual RGB ones
      expect(mask.bytes[mask.idx(0, 0) + 3], 255);
      expect(mask.bytes[mask.idx(1, 0) + 3], 255,
          reason: 'Residual red with alpha=0 should match seed with alpha=0');
      expect(mask.bytes[mask.idx(2, 0) + 3], 255,
          reason: 'Residual green with alpha=0 should match seed with alpha=0');
      expect(mask.bytes[mask.idx(3, 0) + 3], 255);
      // Solid wall must block the flood
      expect(mask.bytes[mask.idx(4, 0) + 3], 0);
    });
  });

  group('5. fillMask Transparent Pixel Matching', () {
    test('fill floods across erased pixels with residual RGB without barrier effect', () {
      final px = Uint8List(10 * 10 * 4);
      // Put residual RGB at pixel (1, 0): (255, 128, 0, 0)
      final i1 = (0 * 10 + 1) * 4;
      px[i1] = 255;
      px[i1 + 1] = 128;
      px[i1 + 2] = 0;
      px[i1 + 3] = 0;

      // Opaque barrier at x = 5
      for (var y = 0; y < 10; y++) {
        final ib = (y * 10 + 5) * 4;
        px[ib] = 0;
        px[ib + 1] = 0;
        px[ib + 2] = 0;
        px[ib + 3] = 255;
      }

      final job = FillJob(
        px,
        10,
        10,
        0,
        0,
        0xFF0000FF, // blue fill
        0, // 0 tolerance
        true, // contiguous
      );

      final mask = fillMask(job);
      expect(mask.coverage[0 * 10 + 0], 255);
      expect(mask.coverage[0 * 10 + 1], 255,
          reason: 'Residual RGB in transparent pixel must not act as barrier');
      expect(mask.coverage[0 * 10 + 2], 255);
      // Barrier must stop the fill
      expect(mask.coverage[0 * 10 + 5], 0);
      expect(mask.coverage[0 * 10 + 6], 0);
    });
  });

  group('6. rulers.dart Snapping & Clean Independent Symmetry Coordinates', () {
    test('snapToLine orthogonally projects onto lines of any angle', () {
      const origin = Offset(20, 30);
      // Horizontal line: angle = 0
      final h = snapToLine(const Offset(45, 50), origin, 0);
      expect(h.dx, closeTo(45.0, 1e-9));
      expect(h.dy, closeTo(30.0, 1e-9));

      // Vertical line: angle = pi / 2
      final v = snapToLine(const Offset(45, 50), origin, math.pi / 2);
      expect(v.dx, closeTo(20.0, 1e-9));
      expect(v.dy, closeTo(50.0, 1e-9));

      // Diagonal line: angle = pi / 4
      final d = snapToLine(const Offset(30, 40), const Offset(0, 0), math.pi / 4);
      expect(d.dx, closeTo(35.0, 1e-9));
      expect(d.dy, closeTo(35.0, 1e-9));
    });

    test('snapToParallel matches snapToLine anchored at origin', () {
      const origin = Offset(10, 15);
      const angle = math.pi / 3;
      final p = const Offset(50, 80);
      expect(snapToParallel(p, origin, angle), snapToLine(p, origin, angle));
    });

    test('snapToSegment clamps to segment when requested', () {
      const a = Offset(0, 0), b = Offset(10, 0);
      // Point beyond b
      final beyond = snapToSegment(const Offset(15, 5), a, b);
      expect(beyond.dx, closeTo(10.0, 1e-9));
      expect(beyond.dy, closeTo(0.0, 1e-9));

      // Point before a
      final before = snapToSegment(const Offset(-5, 5), a, b);
      expect(before.dx, closeTo(0.0, 1e-9));
      expect(before.dy, closeTo(0.0, 1e-9));

      // Point inside
      final inside = snapToSegment(const Offset(4, 5), a, b);
      expect(inside.dx, closeTo(4.0, 1e-9));
      expect(inside.dy, closeTo(0.0, 1e-9));
    });

    test('symmetry operations maintain exact zero cross-axis leakage', () {
      const c = Offset(100, 100);
      const p = Offset(120, 150);

      // Vertical reflection across vertical line through c (axis angle = pi / 2)
      final vRef = SymOp.reflect(math.pi / 2).apply(p, c);
      expect(vRef.dx, 80.0, reason: 'x must reflect exactly to 100 - 20 = 80');
      expect(vRef.dy, 150.0, reason: 'y must be exactly unchanged');

      // Horizontal reflection across horizontal line through c (axis angle = 0)
      final hRef = SymOp.reflect(0).apply(p, c);
      expect(hRef.dx, 120.0, reason: 'x must be exactly unchanged');
      expect(hRef.dy, 50.0, reason: 'y must reflect exactly to 100 - 50 = 50');

      // 90-degree quarter turn CW around c
      final qTurn = SymOp.rotate(math.pi / 2).apply(p, c);
      // rel = (20, 50) -> CW in screen coords: (-50, 20) -> (50, 120)
      expect(qTurn.dx, 50.0);
      expect(qTurn.dy, 120.0);
    });

    test('applySymOps yields distinct Dab copies with independent coordinates', () {
      final sprite = DabSprite(4, Uint8List(16));
      final original = [Dab(10, 20, 5, 0, 1.0, 255, 0, 0, sprite)];
      const c = Offset(0, 0);

      // Identity operation
      final single = applySymOps(original, c, [const SymOp.rotate(0)]);
      expect(single.length, 1);
      expect(identical(single[0], original[0]), isFalse,
          reason: 'Dab must be an independent instance');
      expect(single[0].x, 10.0);
      expect(single[0].y, 20.0);

      // Multi-op symmetry
      final multi = applySymOps(original, c, rotationalOps(4));
      expect(multi.length, 4);
      expect(multi[0].x, 10.0);
      expect(multi[0].y, 20.0);
      expect(multi[1].x, -20.0);
      expect(multi[1].y, 10.0);
    });
  });
}
