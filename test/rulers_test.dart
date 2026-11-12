import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pixstudio/engine/dabs.dart';
import 'package:pixstudio/engine/rulers.dart';
import 'package:pixstudio/state/editor_controller.dart';

import 'feature_support.dart';

const _tol = 1e-6;

void _expectOffset(Offset actual, Offset expected, {double tol = _tol}) {
  expect(actual.dx, closeTo(expected.dx, tol), reason: 'dx of $actual');
  expect(actual.dy, closeTo(expected.dy, tol), reason: 'dy of $actual');
}

/// Rotate [p] about [c] by [quarters] * 90 degrees (+y is down, as on canvas).
Offset _quarterTurns(Offset p, Offset c, int quarters) {
  var rel = p - c;
  for (var i = 0; i < quarters; i++) {
    rel = Offset(-rel.dy, rel.dx);
  }
  return c + rel;
}

/// Live dabs produced by one brush stroke from [a] to [b], without committing.
List<Dab> _strokeDabs(EditorController c, Offset a, Offset b) {
  c.pointerDown(a, 1);
  c.pointerMove(b, 1);
  final dabs = List<Dab>.of(c.liveDabs);
  c.cancelStroke();
  return dabs;
}

void main() {
  group('pure ruler geometry', () {
    test('ellipse projection lands on the ellipse, keeping the direction', () {
      const c = Offset(50, 50);
      for (final p in [
        Offset(70, 52),
        Offset(10, 90),
        Offset(50, 0),
        Offset(51, 49),
        Offset(200, -30),
      ]) {
        final q = projectOntoEllipse(p, c, 30, 15);
        final n = math.pow((q.dx - 50) / 30, 2) + math.pow((q.dy - 50) / 15, 2);
        expect(n, closeTo(1, 1e-9));
        expect(math.atan2(q.dy - 50, q.dx - 50),
            closeTo(math.atan2(p.dy - 50, p.dx - 50), 1e-9));
      }
    });

    test('circle projection (rx == ry) gives exact radius', () {
      final q = projectOntoEllipse(const Offset(80, 50), const Offset(50, 50), 20, 20);
      _expectOffset(q, const Offset(70, 50));
    });

    test('point at the centre projects deterministically onto the rim', () {
      final q = projectOntoEllipse(const Offset(50, 50), const Offset(50, 50), 20, 10);
      expect((q - const Offset(50, 50)).distance, closeTo(20, 1e-9));
    });

    test('vanishing snap rounds the angle to the nearest guide, keeping radius', () {
      const vp = Offset(100, 100);
      // 20 degrees is nearer 15 than 30 with 24 guides (15 degree steps).
      final a = 20 * math.pi / 180;
      final p = vp + Offset(100 * math.cos(a), 100 * math.sin(a));
      final q = snapToVanishingRay(p, vp, 24);
      expect((q - vp).distance, closeTo(100, 1e-9));
      expect(math.atan2(q.dy - vp.dy, q.dx - vp.dx), closeTo(15 * math.pi / 180, 1e-9));
    });

    test('vanishing snap leaves the vanishing point itself alone', () {
      _expectOffset(snapToVanishingRay(const Offset(5, 5), const Offset(5, 5), 12),
          const Offset(5, 5));
    });

    test('rotational ops: N copies, first is identity, then quarter turns', () {
      final ops = rotationalOps(4);
      expect(ops.length, 4);
      const c = Offset(0, 0);
      _expectOffset(ops[0].apply(const Offset(10, 0), c), const Offset(10, 0));
      _expectOffset(ops[1].apply(const Offset(10, 0), c), const Offset(0, 10));
      _expectOffset(ops[2].apply(const Offset(10, 0), c), const Offset(-10, 0));
      _expectOffset(ops[3].apply(const Offset(10, 0), c), const Offset(0, -10));
    });

    test('kaleidoscope has 2N ops, all norm-preserving, reflections are involutions', () {
      final ops = kaleidoscopeOps(3);
      expect(ops.length, 6);
      const c = Offset(10, 10);
      const p = Offset(17, 4);
      for (final op in ops) {
        final q = op.apply(p, c);
        expect((q - c).distance, closeTo((p - c).distance, 1e-9));
        if (op.reflect) {
          _expectOffset(op.apply(q, c), p, tol: 1e-9);
        }
      }
      // Reflection across the line at 60 degrees maps angle 0 to 120.
      final r = SymOp.reflect(math.pi / 3).apply(const Offset(10, 0), const Offset(0, 0));
      _expectOffset(r, Offset(10 * math.cos(2 * math.pi / 3), 10 * math.sin(2 * math.pi / 3)));
    });

    test('mirror ops: vertical, horizontal, both', () {
      expect(reflectionOps(vertical: true, horizontal: false).length, 2);
      expect(reflectionOps(vertical: false, horizontal: true).length, 2);
      final both = reflectionOps(vertical: true, horizontal: true);
      expect(both.length, 4);
      const c = Offset(0, 0);
      const p = Offset(10, 5);
      _expectOffset(both[1].apply(p, c), const Offset(-10, 5));
      _expectOffset(both[2].apply(p, c), const Offset(10, -5));
      _expectOffset(both[3].apply(p, c), const Offset(-10, -5));
    });

    test('reflected dab orientation is 2*axis minus the stroke direction', () {
      final op = SymOp.reflect(math.pi / 2); // vertical mirror
      expect(op.applyAngleDeg(30), closeTo(150, 1e-9));
      final rot = SymOp.rotate(math.pi / 2);
      expect(rot.applyAngleDeg(30), closeTo(120, 1e-9));
    });
  });

  group('controller rulers', () {
    const a = Offset(20, 22), b = Offset(40, 26);

    test('all eight ruler kinds are selectable and the guide describes them', () {
      final c = makeEditor();
      expect(RulerKind.values.length, 8);
      for (final k in RulerKind.values) {
        c.ruler = k;
        expect(c.rulerKind, k);
        expect(c.rulerGuide.kind, k);
      }
      c.ruler = RulerKind.vanishing;
      c.vanishingGuides = 16;
      expect(c.rulerGuide.count, 16);
      c.ruler = RulerKind.symmetry;
      c.symmetryAxes = 6;
      expect(c.rulerGuide.count, 6);
    });

    test('radial symmetry gives N rotated copies of every dab', () {
      final c = makeEditor();
      c.brushSize = 10;
      c.ruler = RulerKind.none;
      final base = _strokeDabs(c, a, b);
      c.ruler = RulerKind.symmetry;
      c.symmetryAxes = 4;
      final sym = _strokeDabs(c, a, b);
      expect(base, isNotEmpty);
      expect(sym.length, 4 * base.length);
      final centre = c.rulerCenter;
      for (var k = 0; k < 4; k++) {
        for (var j = 0; j < base.length; j++) {
          final want = _quarterTurns(Offset(base[j].x, base[j].y), centre, k);
          final got = sym[k * base.length + j];
          _expectOffset(Offset(got.x, got.y), want, tol: 1e-6);
        }
      }
    });

    test('vertical mirror reflects dabs across the vertical centre line', () {
      final c = makeEditor();
      c.brushSize = 10;
      c.ruler = RulerKind.none;
      final base = _strokeDabs(c, a, b);
      c.ruler = RulerKind.mirror;
      c.setRulerGeometry(mirrorAxis: MirrorAxis.vertical);
      final mir = _strokeDabs(c, a, b);
      expect(mir.length, 2 * base.length);
      final centre = c.rulerCenter;
      for (var j = 0; j < base.length; j++) {
        final dx = base[j].x - centre.dx, dy = base[j].y - centre.dy;
        _expectOffset(Offset(mir[base.length + j].x, mir[base.length + j].y),
            Offset(centre.dx - dx, centre.dy + dy),
            tol: 1e-6);
      }
    });

    test('horizontal and both-axis mirror produce the right counts and mirrors', () {
      final c = makeEditor();
      c.brushSize = 10;
      c.ruler = RulerKind.none;
      final base = _strokeDabs(c, a, b);
      c.ruler = RulerKind.mirror;
      c.setRulerGeometry(mirrorAxis: MirrorAxis.horizontal);
      final h = _strokeDabs(c, a, b);
      expect(h.length, 2 * base.length);
      c.setRulerGeometry(mirrorAxis: MirrorAxis.both);
      final both = _strokeDabs(c, a, b);
      expect(both.length, 4 * base.length);
      final centre = c.rulerCenter;
      final j = 0;
      final dx = base[j].x - centre.dx, dy = base[j].y - centre.dy;
      _expectOffset(Offset(both[base.length * 2 + j].x, both[base.length * 2 + j].y),
          Offset(centre.dx + dx, centre.dy - dy),
          tol: 1e-6);
      _expectOffset(Offset(both[base.length * 3 + j].x, both[base.length * 3 + j].y),
          Offset(centre.dx - dx, centre.dy - dy),
          tol: 1e-6);
    });

    test('kaleidoscope: 2N copies, with rotational and mirror images', () {
      final c = makeEditor();
      c.brushSize = 10;
      c.ruler = RulerKind.none;
      final base = _strokeDabs(c, a, b);
      c.ruler = RulerKind.kaleidoscope;
      c.symmetryAxes = 3;
      final kal = _strokeDabs(c, a, b);
      expect(kal.length, 6 * base.length);
      // Second block is rotation by 120 degrees (the first rotation).
      final centre = c.rulerCenter;
      final rel = Offset(base[0].x, base[0].y) - centre;
      final rot = Offset(
        rel.dx * math.cos(2 * math.pi / 3) - rel.dy * math.sin(2 * math.pi / 3),
        rel.dx * math.sin(2 * math.pi / 3) + rel.dy * math.cos(2 * math.pi / 3),
      );
      _expectOffset(Offset(kal[base.length].x, kal[base.length].y), centre + rot,
          tol: 1e-6);
    });

    test('circle ruler: stroke ends land exactly on the circle', () {
      final c = makeEditor();
      c.brushSize = 10;
      c.ruler = RulerKind.circle;
      c.setRulerGeometry(center: const Offset(32, 32), radii: const Size(20, 20));
      final dabs = _strokeDabs(c, const Offset(62, 37), const Offset(29, 60));
      final centre = const Offset(32, 32);
      expect((Offset(dabs.first.x, dabs.first.y) - centre).distance, closeTo(20, 0.05));
      expect((Offset(dabs.last.x, dabs.last.y) - centre).distance, closeTo(20, 0.05));
    });

    test('ellipse ruler uses both radii', () {
      final c = makeEditor();
      c.brushSize = 10;
      c.ruler = RulerKind.ellipse;
      c.setRulerGeometry(center: const Offset(32, 32), radii: const Size(30, 10));
      final dabs = _strokeDabs(c, const Offset(60, 32), const Offset(32, 60));
      final last = Offset(dabs.last.x, dabs.last.y);
      final n = math.pow((last.dx - 32) / 30, 2) + math.pow((last.dy - 32) / 10, 2);
      expect(n, closeTo(1, 0.01));
    });

    test('perspective ruler snaps strokes onto guide rays from the vanishing point', () {
      final c = makeEditor();
      c.brushSize = 10;
      c.stabilizer = 0; // the stabilizer would average the end point first
      c.ruler = RulerKind.vanishing;
      c.vanishingGuides = 24;
      c.setRulerGeometry(center: const Offset(32, 32));
      final vp = const Offset(32, 32);
      final start = vp + Offset(60 * math.cos(20 * math.pi / 180),
          60 * math.sin(20 * math.pi / 180));
      final end = vp + Offset(50 * math.cos(100 * math.pi / 180),
          50 * math.sin(100 * math.pi / 180));
      final dabs = _strokeDabs(c, start, end);
      final firstAngle = math.atan2(dabs.first.y - vp.dy, dabs.first.x - vp.dx);
      expect(firstAngle, closeTo(15 * math.pi / 180, 1e-6));
      final lastAngle = math.atan2(dabs.last.y - vp.dy, dabs.last.x - vp.dx);
      expect(lastAngle, closeTo(105 * math.pi / 180, 1e-6));
    });

    test('setRulerGeometry resetCenter returns the centre to the canvas middle', () {
      final c = makeEditor(w: 100, h: 60);
      c.setRulerGeometry(center: const Offset(3, 4));
      expect(c.rulerCenter, const Offset(3, 4));
      c.setRulerGeometry(resetCenter: true);
      expect(c.rulerCenter, const Offset(50, 30));
    });

    test('committed mirror stroke paints on both sides of the axis', () async {
      final c = makeEditor();
      c.brushSize = 8;
      c.setColor(const Color(0xFFFF0000));
      c.ruler = RulerKind.mirror;
      c.setRulerGeometry(center: const Offset(32, 32), mirrorAxis: MirrorAxis.vertical);
      c.pointerDown(const Offset(20, 20), 1);
      c.pointerMove(const Offset(22, 20), 1);
      await c.pointerUp(const Offset(22, 20));
      final r = c.doc.activeLayer.raster;
      expect(r.bytes[r.idx(20, 20) + 3], greaterThan(0));
      expect(r.bytes[r.idx(44, 20) + 3], greaterThan(0));
    });
  });
}
