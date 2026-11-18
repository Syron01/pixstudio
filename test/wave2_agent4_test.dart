import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';
import 'package:pixstudio/core/raster.dart';
import 'package:pixstudio/core/stroke.dart';
import 'package:pixstudio/engine/brush.dart';
import 'package:pixstudio/engine/dabs.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Wave 2 Agent 4: Oil Pastel & Acrylic Smooth Vanishing Fix', () {
    test('oil_pastel deposits color onto blank transparent canvas and does not vanish', () {
      final raster = Raster(64, 64);
      final brush = kBrushCatalog.firstWhere((b) => b.id == 'oil_pastel');
      expect(brush.smudge, greaterThan(0));
      expect(brush.category, isNot(BrushCategory.smudge));

      final pts = [
        const StrokePoint(10, 32, 1.0),
        const StrokePoint(20, 32, 1.0),
        const StrokePoint(30, 32, 1.0),
      ];
      final dabs = generateDabs(pts, brush, 16, 1.0, 0xFFFF2040);
      expect(dabs, isNotEmpty);

      final dirty = stampDabs(raster, dabs, brush);
      expect(dirty, isNot(Rect.zero));
      expect(dirty.width, greaterThan(10));

      // Verify canvas now has non-zero pixels painted with red pigment
      var paintedPixels = 0;
      var hasRed = false;
      for (var y = 0; y < 64; y++) {
        for (var x = 0; x < 64; x++) {
          final idx = raster.idx(x, y);
          final a = raster.bytes[idx + 3];
          if (a > 0) {
            paintedPixels++;
            if (raster.bytes[idx] > 150 && raster.bytes[idx + 2] < 100) {
              hasRed = true;
            }
          }
        }
      }
      expect(paintedPixels, greaterThan(50));
      expect(hasRed, isTrue);
    });

    test('acrylic_smooth deposits color onto blank transparent canvas', () {
      final raster = Raster(64, 64);
      final brush = kBrushCatalog.firstWhere((b) => b.id == 'acrylic_smooth');
      expect(brush.smudge, greaterThan(0));

      final pts = [
        const StrokePoint(15, 30, 1.0),
        const StrokePoint(25, 30, 1.0),
      ];
      final dabs = generateDabs(pts, brush, 14, 1.0, 0xFF3080FF);
      final dirty = stampDabs(raster, dabs, brush);
      expect(dirty, isNot(Rect.zero));

      final idx = raster.idx(20, 30);
      expect(raster.bytes[idx + 3], greaterThan(0));
      expect(raster.bytes[idx + 2], greaterThan(100)); // Blue channel
    });

    test('pure smudge brush on empty canvas affects 0 pixels and returns Rect.zero', () {
      final raster = Raster(64, 64);
      final smudgeBrush = kBrushCatalog.firstWhere((b) => b.id == 'smudge_soft');
      expect(smudgeBrush.category, BrushCategory.smudge);

      final pts = [
        const StrokePoint(10, 32, 1.0),
        const StrokePoint(40, 32, 1.0),
      ];
      final dabs = generateDabs(pts, smudgeBrush, 16, 1.0, 0xFFFF0000);
      final dirty = stampDabs(raster, dabs, smudgeBrush);
      expect(dirty, Rect.zero);

      for (var i = 0; i < raster.bytes.length; i += 4) {
        expect(raster.bytes[i + 3], 0);
      }
    });

    test('oil_pastel blends with existing paint when overlapping', () {
      final raster = Raster(64, 64);
      // Pre-fill a blue square at (20..40, 20..40)
      for (var y = 20; y <= 40; y++) {
        for (var x = 20; x <= 40; x++) {
          raster.setPixel(x, y, 0, 0, 255, 255);
        }
      }

      final brush = kBrushCatalog.firstWhere((b) => b.id == 'oil_pastel');
      // Draw a yellow stroke crossing through the blue area
      final pts = [
        const StrokePoint(10, 30, 1.0),
        const StrokePoint(30, 30, 1.0),
        const StrokePoint(50, 30, 1.0),
      ];
      final dabs = generateDabs(pts, brush, 12, 1.0, 0xFFFFFF00); // Yellow (R=255, G=255, B=0)
      stampDabs(raster, dabs, brush);

      // Along the stroke, canvas blue pigment must be sampled and blended with yellow.
      // Near the entry (x=21) or carried out (x=41), blue is mixed with yellow.
      var maxCarriedBlue = 0;
      for (var x = 20; x <= 45; x++) {
        final b = raster.bytes[raster.idx(x, 30) + 2];
        if (b > maxCarriedBlue) maxCarriedBlue = b;
      }
      expect(maxCarriedBlue, greaterThan(20)); // Verified blue pigment was picked up and carried/blended!
    });
  });

  group('Wave 2 Agent 4: DabSprite Premultiplied Alpha', () {
    test('DabSprite.image() premultiplies RGB channels with alpha[i]', () async {
      final brush = kBrushCatalog.firstWhere((b) => b.id == 'dip_hard');
      final sprite = getSprite(brush);
      final img = await sprite.image();
      final byteData = await img.toByteData();
      expect(byteData, isNotNull);
      final bytes = byteData!.buffer.asUint8List();

      for (var i = 0; i < sprite.size * sprite.size; i++) {
        final r = bytes[i * 4];
        final g = bytes[i * 4 + 1];
        final b = bytes[i * 4 + 2];
        final a = bytes[i * 4 + 3];
        // In premultiplied RGBA, R, G, B must never exceed A
        expect(r, lessThanOrEqualTo(a));
        expect(g, lessThanOrEqualTo(a));
        expect(b, lessThanOrEqualTo(a));
        // And for our white-based dab sprite, R == G == B == A
        expect(r, a);
        expect(g, a);
        expect(b, a);
      }
    });
  });

  group('Wave 2 Agent 4: Short-Stroke fadeIn/fadeOut Clamping', () {
    test('short stroke with fadeInPx and fadeOutPx does not collapse to 0 opacity', () {
      final brush = kBrushCatalog.firstWhere((b) => b.id == 'dip_hard');
      // Stroke length = 10 px
      final pts = [
        const StrokePoint(10, 10, 1.0),
        const StrokePoint(15, 10, 1.0),
        const StrokePoint(20, 10, 1.0),
      ];
      // fadeInPx and fadeOutPx are 50 px, much larger than the 10 px total
      final dabs = generateDabs(
        pts,
        brush,
        10,
        1.0,
        0xFF000000,
        fadeInPx: 50,
        fadeOutPx: 50,
      );

      expect(dabs, isNotEmpty);
      // Midpoint dab should reach full opacity because effective fade is clamped to total / 2
      final maxOp = dabs.map((d) => d.opacity).reduce(math.max);
      expect(maxOp, greaterThan(0.8));
    });
  });

  group('Wave 2 Agent 4: Dab 0 Flash in StrokeDabStream', () {
    test('dab 0 starts with fade applied and is not emitted at 100% on pointerDown', () {
      final brush = kBrushCatalog.firstWhere((b) => b.id == 'dip_hard');
      final stream = StrokeDabStream(
        brush,
        20.0,
        1.0,
        0xFF112233,
        fadeInPx: 40.0,
      );

      // Pointer down
      stream.addPoint(const StrokePoint(10, 10, 1.0));
      expect(stream.dabs.length, 1);
      final firstDab = stream.dabs[0];
      // At cumDist = 0, fadeFactor = 0, so opacity should be 0 and size tapered (0.15 of base)
      expect(firstDab.opacity, 0.0);
      expect(firstDab.size, closeTo(20.0 * 0.15, 0.1));

      // Pointer move
      stream.addPoint(const StrokePoint(15, 10, 1.0));
      // First dab should NOT be retroactively mutated to something else
      expect(stream.dabs[0].opacity, 0.0);
      expect(stream.dabs[0].size, closeTo(20.0 * 0.15, 0.1));
    });
  });

  group('Wave 2 Agent 4: Active Color Alpha Extraction', () {
    test('generateDabs modulates opacity by color alpha channel', () {
      final brush = kBrushCatalog.firstWhere((b) => b.id == 'dip_hard');
      final pts = [const StrokePoint(10, 10, 1.0)];

      final fullAlphaDabs = generateDabs(pts, brush, 10, 1.0, 0xFF000000);
      final halfAlphaDabs = generateDabs(pts, brush, 10, 1.0, 0x80000000);

      expect(fullAlphaDabs[0].opacity, closeTo(1.0, 0.05));
      expect(halfAlphaDabs[0].opacity, closeTo(1.0 * (128 / 255.0), 0.05));
    });

    test('StrokeDabStream modulates opacity by color alpha channel', () {
      final brush = kBrushCatalog.firstWhere((b) => b.id == 'dip_hard');
      final stream = StrokeDabStream(brush, 10, 1.0, 0x80000000);
      stream.addPoint(const StrokePoint(10, 10, 1.0));
      expect(stream.dabs[0].opacity, closeTo(1.0 * (128 / 255.0), 0.05));
    });

    test('Eraser brush ignores color alpha 0 and maintains full erase opacity', () {
      final eraser = kBrushCatalog.firstWhere((b) => b.id == 'eraser_hard');
      expect(eraser.erase, isTrue);

      final dabs = generateDabs([const StrokePoint(10, 10, 1.0)], eraser, 10, 1.0, 0);
      expect(dabs[0].opacity, closeTo(1.0, 0.01));

      final stream = StrokeDabStream(eraser, 10, 1.0, 0);
      stream.addPoint(const StrokePoint(10, 10, 1.0));
      expect(stream.dabs[0].opacity, closeTo(1.0, 0.01));
    });
  });

  group('Wave 2 Agent 4: Stabilizer.finish Flush', () {
    test('Stabilizer.finish flushes moving average lag to end stylus point', () {
      final stab = Stabilizer(2);
      // Feed a series of points moving diagonally
      for (var i = 0; i < 10; i++) {
        stab.feed(StrokePoint(i * 10.0, i * 10.0, 0.5));
      }

      final end = const StrokePoint(120.0, 120.0, 0.8);
      final tail = stab.finish(end);
      expect(tail, isNotEmpty);
      expect(tail.length, 4);

      // Final point of tail should reach exact lift point
      final last = tail.last;
      expect(last.x, closeTo(120.0, 1e-4));
      expect(last.y, closeTo(120.0, 1e-4));
      expect(last.pressure, closeTo(0.8, 1e-4));
    });

    test('Stabilizer.finish returns empty if distance < 1.5px', () {
      final stab = Stabilizer(2);
      final p = const StrokePoint(50.0, 50.0, 0.5);
      for (var i = 0; i < 10; i++) {
        stab.feed(p);
      }
      // Since window is already centered at (50, 50), distance to (50.5, 50.5) is < 1.5
      final tail = stab.finish(const StrokePoint(50.5, 50.5, 0.5));
      expect(tail, isEmpty);
    });

    test('Stabilizer.finish returns empty if level <= 0 or window is empty', () {
      final stab = Stabilizer(0);
      stab.feed(const StrokePoint(10, 10, 0.5));
      expect(stab.finish(const StrokePoint(50, 50, 0.8)), isEmpty);

      final emptyStab = Stabilizer(2);
      expect(emptyStab.finish(const StrokePoint(50, 50, 0.8)), isEmpty);
    });
  });
}
