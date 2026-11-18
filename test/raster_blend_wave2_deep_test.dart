import 'dart:ui' as ui;
import 'package:flutter_test/flutter_test.dart';
import 'package:pixstudio/core/blend.dart';
import 'package:pixstudio/core/raster.dart';
import 'package:pixstudio/engine/document.dart';

class _CustomLayerWithIntBlend {
  _CustomLayerWithIntBlend({
    required this.raster,
    required this.opacity,
    required this.blend,
    required this.visible,
    required this.clipped,
  });

  final Raster? raster;
  final double opacity;
  final int blend; // int enum index
  final bool visible;
  final bool clipped;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PixBlend.behind mapping', () {
    test('behind maps to ui.BlendMode.dstOver', () {
      expect(pixBlendToUi[PixBlend.behind], ui.BlendMode.dstOver);
    });

    test('all 28 blend modes have valid UI mappings', () {
      expect(pixBlendToUi.length, 28);
      for (final mode in PixBlend.values) {
        expect(pixBlendToUi.containsKey(mode), isTrue,
            reason: 'Missing mapping for $mode');
        expect(pixBlendToUi[mode], isNotNull);
      }
    });
  });

  group('Raster rev incrementation', () {
    test('initial rev is 0', () {
      final r = Raster(10, 10);
      expect(r.rev, 0);
    });

    test('touch increments rev', () {
      final r = Raster(10, 10);
      r.touch();
      expect(r.rev, 1);
      r.touch();
      expect(r.rev, 2);
    });

    test('clear increments rev', () {
      final r = Raster(10, 10);
      r.clear();
      expect(r.rev, 1);
    });

    test('setPixel increments rev only on valid bounds', () {
      final r = Raster(10, 10);
      r.setPixel(-1, 0, 255, 0, 0, 255);
      expect(r.rev, 0);
      r.setPixel(10, 10, 255, 0, 0, 255);
      expect(r.rev, 0);
      r.setPixel(5, 5, 255, 0, 0, 255);
      expect(r.rev, 1);
    });

    test('blendPixel increments rev only when in bounds and a > 0', () {
      final r = Raster(10, 10);
      r.blendPixel(5, 5, 255, 0, 0, 0); // alpha 0
      expect(r.rev, 0);
      r.blendPixel(-1, 5, 255, 0, 0, 255); // out of bounds
      expect(r.rev, 0);
      r.blendPixel(5, 5, 255, 0, 0, 255);
      expect(r.rev, 1);
    });

    test('blendPixelMode increments rev only when in bounds and a > 0', () {
      final r = Raster(10, 10);
      r.blendPixelMode(5, 5, 255, 0, 0, 0, PixBlend.multiply);
      expect(r.rev, 0);
      r.blendPixelMode(15, 5, 255, 0, 0, 255, PixBlend.multiply);
      expect(r.rev, 0);
      r.blendPixelMode(5, 5, 255, 0, 0, 255, PixBlend.multiply);
      expect(r.rev, 1);
    });

    test('flip increments rev only if horizontal or vertical is true', () {
      final r = Raster(10, 10);
      r.flip(); // both false
      expect(r.rev, 0);
      r.flip(horizontal: true);
      expect(r.rev, 1);
      r.flip(vertical: true);
      expect(r.rev, 2);
    });

    test('composite increments rev on overlap', () {
      final dst = Raster(10, 10);
      final src = Raster(5, 5);
      // No overlap
      dst.composite(src, dx: 20, dy: 20);
      expect(dst.rev, 0);
      // Zero opacity
      dst.composite(src, opacity: 0);
      expect(dst.rev, 0);
      // Valid overlap
      dst.composite(src, dx: 0, dy: 0);
      expect(dst.rev, 1);
    });
  });

  group('Raster.resized - Bilinear resizing premultiplied alpha & halos', () {
    test('pure white against transparent black produces no dark halos', () {
      // 2x2 raster: top-left pixel is pure white (255, 255, 255, 255).
      // Other 3 pixels are transparent black (0, 0, 0, 0).
      final r = Raster(2, 2);
      r.setPixel(0, 0, 255, 255, 255, 255);

      final up = r.resized(4, 4);

      // In straight-alpha interpolation, mixing (255, 255, 255, 255) with
      // (0, 0, 0, 0) produced gray RGB (e.g. 128, 128, 128).
      // In premultiplied interpolation, RGB should remain pure white (255, 255, 255)
      // for any pixel with non-zero alpha!
      for (var y = 0; y < 4; y++) {
        for (var x = 0; x < 4; x++) {
          final i = up.idx(x, y);
          final a = up.bytes[i + 3];
          if (a > 0) {
            expect(up.bytes[i], 255,
                reason: 'R channel at ($x, $y) must be 255, got ${up.bytes[i]}');
            expect(up.bytes[i + 1], 255,
                reason: 'G channel at ($x, $y) must be 255, got ${up.bytes[i + 1]}');
            expect(up.bytes[i + 2], 255,
                reason: 'B channel at ($x, $y) must be 255, got ${up.bytes[i + 2]}');
          }
        }
      }
    });

    test('out-of-bounds taps fade to 0 alpha without repeating borders', () {
      // 1x1 fully opaque red raster
      final r = Raster(1, 1);
      r.setPixel(0, 0, 255, 0, 0, 255);

      final up = r.resized(4, 4);

      // The corners should have partial alpha due to out-of-bounds taps
      // being transparent black rather than clamped border pixel.
      final c00 = up.bytes[up.idx(0, 0) + 3];
      expect(c00, lessThan(255));
      expect(c00, greaterThan(0));

      // RGB of the non-zero alpha corner should still be pure red (255, 0, 0)
      expect(up.bytes[up.idx(0, 0)], 255);
      expect(up.bytes[up.idx(0, 0) + 1], 0);
      expect(up.bytes[up.idx(0, 0) + 2], 0);
    });

    test('identical dimensions returns clone', () {
      final r = Raster(8, 8);
      r.setPixel(3, 3, 100, 150, 200, 250);
      final r2 = r.resized(8, 8);
      expect(r2.width, 8);
      expect(r2.height, 8);
      expect(r2.bytes, equals(r.bytes));
      expect(identical(r2, r), isFalse);
    });

    test('zero or negative dimensions returns empty Raster(0, 0)', () {
      final r = Raster(8, 8);
      final z1 = r.resized(0, 8);
      expect(z1.width, 0);
      expect(z1.height, 0);
      final z2 = r.resized(8, -4);
      expect(z2.width, 0);
      expect(z2.height, 0);
    });

    test('resizing 0x0 raster returns 0-filled destination', () {
      final z = Raster(0, 0);
      final out = z.resized(5, 5);
      expect(out.width, 5);
      expect(out.height, 5);
      expect(out.bytes.every((b) => b == 0), isTrue);
    });
  });

  group('Unified clipping compositor', () {
    test('does not double-composite base layer', () {
      // Base layer: semi-transparent red (255, 0, 0, 100)
      final base = Raster(2, 2);
      base.bytes.fillRange(0, base.bytes.length, 0);
      for (var i = 0; i < 4; i++) {
        base.bytes[i * 4] = 255;
        base.bytes[i * 4 + 3] = 100;
      }

      // Clipped layer: green with 0 opacity (so it contributes nothing)
      final clipped = Raster(2, 2);
      for (var i = 0; i < 4; i++) {
        clipped.bytes[i * 4 + 1] = 255;
        clipped.bytes[i * 4 + 3] = 255;
      }

      final layers = [
        (raster: base, opacity: 1.0, blend: PixBlend.normal, visible: true, clipped: false),
        (raster: clipped, opacity: 0.0, blend: PixBlend.normal, visible: true, clipped: true),
      ];

      final out = compositeLayers(layers, width: 2, height: 2);

      // If double composited, alpha would be 100 + 100*(255-100)/255 = 160.
      // With single compositing, alpha MUST remain exactly 100!
      expect(out.bytes[3], 100);
      expect(out.bytes[0], 255);
      expect(out.bytes[1], 0);
    });

    test('skips entire clipping run when base is not visible', () {
      final base = Raster(2, 2);
      for (var i = 0; i < 4; i++) {
        base.bytes[i * 4] = 255;
        base.bytes[i * 4 + 3] = 255;
      }

      final clipped = Raster(2, 2);
      for (var i = 0; i < 4; i++) {
        clipped.bytes[i * 4 + 1] = 255;
        clipped.bytes[i * 4 + 3] = 255;
      }

      final layers = [
        (raster: base, opacity: 1.0, blend: PixBlend.normal, visible: false, clipped: false),
        (raster: clipped, opacity: 1.0, blend: PixBlend.normal, visible: true, clipped: true),
      ];

      final out = compositeLayers(layers, width: 2, height: 2);

      // Neither base nor clipped layer should be composited.
      for (var p = 0; p < out.bytes.length; p++) {
        expect(out.bytes[p], 0, reason: 'Pixel byte at $p should be 0');
      }
    });

    test('chained clipping masks A <- B <- C composite in correct order', () {
      final base = Raster(1, 1);
      base.setPixel(0, 0, 255, 0, 0, 255); // Red

      final clip1 = Raster(1, 1);
      clip1.setPixel(0, 0, 0, 255, 0, 255); // Green

      final clip2 = Raster(1, 1);
      clip2.setPixel(0, 0, 0, 0, 255, 255); // Blue

      final layers = [
        (raster: base, opacity: 1.0, blend: PixBlend.normal, visible: true, clipped: false),
        (raster: clip1, opacity: 1.0, blend: PixBlend.normal, visible: true, clipped: true),
        (raster: clip2, opacity: 1.0, blend: PixBlend.normal, visible: true, clipped: true),
      ];

      final out = compositeLayers(layers, width: 1, height: 1);

      // clip2 is on top of clip1 on top of base -> final pixel is Blue
      expect(out.bytes[0], 0);
      expect(out.bytes[1], 0);
      expect(out.bytes[2], 255);
      expect(out.bytes[3], 255);
    });

    test('dstIn masks clipped pixels outside base layer alpha', () {
      // 2x1 raster: left is opaque red, right is transparent
      final base = Raster(2, 1);
      base.setPixel(0, 0, 255, 0, 0, 255);
      base.setPixel(1, 0, 0, 0, 0, 0);

      // Clipped layer: both pixels are opaque green
      final clipped = Raster(2, 1);
      clipped.setPixel(0, 0, 0, 255, 0, 255);
      clipped.setPixel(1, 0, 0, 255, 0, 255);

      final layers = [
        (raster: base, opacity: 1.0, blend: PixBlend.normal, visible: true, clipped: false),
        (raster: clipped, opacity: 1.0, blend: PixBlend.normal, visible: true, clipped: true),
      ];

      final out = compositeLayers(layers, width: 2, height: 1);

      // Left pixel: clipped green is shown
      expect(out.bytes[0], 0);
      expect(out.bytes[1], 255);
      expect(out.bytes[2], 0);
      expect(out.bytes[3], 255);

      // Right pixel: base was alpha 0, so clipped green is masked out (alpha 0)
      expect(out.bytes[7], 0);
    });

    test('handles multiple independent clipping runs correctly', () {
      // Run 1: Base1 (Red), Clip1 (Green)
      final r1 = Raster(1, 1)..setPixel(0, 0, 255, 0, 0, 255);
      final r2 = Raster(1, 1)..setPixel(0, 0, 0, 255, 0, 255);
      // Run 2: Base2 (Blue), Clip2 (Yellow: 255, 255, 0)
      final r3 = Raster(1, 1)..setPixel(0, 0, 0, 0, 255, 255);
      final r4 = Raster(1, 1)..setPixel(0, 0, 255, 255, 0, 255);

      final layers = [
        (raster: r1, opacity: 1.0, blend: PixBlend.normal, visible: true, clipped: false),
        (raster: r2, opacity: 1.0, blend: PixBlend.normal, visible: true, clipped: true),
        (raster: r3, opacity: 1.0, blend: PixBlend.normal, visible: true, clipped: false),
        (raster: r4, opacity: 1.0, blend: PixBlend.normal, visible: true, clipped: true),
      ];

      final out = compositeLayers(layers, width: 1, height: 1);
      // Second run paints over first run; r4 is on top of r3
      expect(out.bytes[0], 255);
      expect(out.bytes[1], 255);
      expect(out.bytes[2], 0);
      expect(out.bytes[3], 255);
    });

    test('orphan clipped layer at index 0 treated as base', () {
      final r = Raster(1, 1)..setPixel(0, 0, 200, 100, 50, 255);
      final layers = [
        (raster: r, opacity: 1.0, blend: PixBlend.normal, visible: true, clipped: true),
      ];
      final out = compositeLayers(layers, width: 1, height: 1);
      expect(out.bytes[0], 200);
      expect(out.bytes[1], 100);
      expect(out.bytes[2], 50);
      expect(out.bytes[3], 255);
    });

    test('handles PaintLayer objects seamlessly', () {
      final r1 = Raster(2, 2)..setPixel(0, 0, 100, 0, 0, 255);
      final r2 = Raster(2, 2)..setPixel(0, 0, 0, 100, 0, 255);

      final l1 = PaintLayer(id: '1', name: 'L1', raster: r1);
      final l2 = PaintLayer(id: '2', name: 'L2', raster: r2, clipped: true);

      final out = compositeLayers([l1, l2]);
      expect(out.width, 2);
      expect(out.height, 2);
      expect(out.bytes[0], 0);
      expect(out.bytes[1], 100);
      expect(out.bytes[3], 255);
    });

    test('handles Map layer objects seamlessly', () {
      final r1 = Raster(2, 2)..setPixel(0, 0, 255, 0, 0, 255);
      final r2 = Raster(2, 2)..setPixel(0, 0, 0, 255, 0, 255);

      final layers = [
        {'raster': r1, 'opacity': 1.0, 'blend': PixBlend.normal, 'visible': true, 'clipped': false},
        {'raster': r2, 'opacity': 1.0, 'blend': PixBlend.normal, 'visible': true, 'clipped': true},
      ];

      final out = compositeLayers(layers);
      expect(out.bytes[1], 255);
    });

    test('handles custom layer objects with int blend index', () {
      final r1 = Raster(1, 1)..setPixel(0, 0, 100, 100, 100, 255);
      final r2 = Raster(1, 1)..setPixel(0, 0, 50, 50, 50, 255);

      final l1 = _CustomLayerWithIntBlend(
        raster: r1,
        opacity: 1.0,
        blend: PixBlend.normal.index,
        visible: true,
        clipped: false,
      );
      final l2 = _CustomLayerWithIntBlend(
        raster: r2,
        opacity: 1.0,
        blend: PixBlend.multiply.index,
        visible: true,
        clipped: true,
      );

      final out = compositeLayers([l1, l2]);
      // Multiply: (100 * 50) / 255 ~ 19.6 -> 20
      expect(out.bytes[0], closeTo(20, 1));
      expect(out.bytes[3], 255);
    });

    test('preserves explicit width or height when other dimension is missing', () {
      final out1 = compositeLayers([], width: 25);
      expect(out1.width, 25);
      expect(out1.height, 1);

      final out2 = compositeLayers([], height: 40);
      expect(out2.width, 1);
      expect(out2.height, 40);

      final r = Raster(10, 15);
      final out3 = compositeLayers([r], width: 30);
      expect(out3.width, 30);
      expect(out3.height, 15);
    });

    test('supports custom extraction callbacks', () {
      final data = [
        {'myR': Raster(2, 2)..setPixel(0, 0, 123, 0, 0, 255), 'myV': true},
      ];
      final out = compositeLayers(
        data,
        getRaster: (l) => l['myR'] as Raster?,
        isVisible: (l) => (l['myV'] as bool?) ?? true,
      );
      expect(out.bytes[0], 123);
    });

    test('white background option fills canvas with white', () {
      final out = compositeLayers([], width: 2, height: 2, white: true);
      for (var i = 0; i < out.bytes.length; i++) {
        expect(out.bytes[i], 255);
      }
    });

    test('compositeScaled downsamples correctly using unified clipping logic', () {
      final base = Raster(10, 10);
      base.setPixel(0, 0, 255, 0, 0, 255);

      final clipped = Raster(10, 10);
      clipped.setPixel(0, 0, 0, 255, 0, 255);

      final layers = [
        (raster: base, opacity: 1.0, mode: PixBlend.normal, visible: true, clipped: false),
        (raster: clipped, opacity: 1.0, mode: PixBlend.normal, visible: true, clipped: true),
      ];

      final out = compositeScaled(layers, 5, 5);
      expect(out.width, 5);
      expect(out.height, 5);
    });
  });
}
