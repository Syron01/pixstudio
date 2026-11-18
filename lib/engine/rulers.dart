import 'dart:math' as math;
import 'dart:ui';

import 'dabs.dart';

/// Geometry helpers for the drawing rulers. Everything here is pure so it can
/// be unit tested without a controller or a canvas.

double _cleanTrig(double v) {
  if (v.abs() < 1e-12) return 0.0;
  if ((v.abs() - 1.0).abs() < 1e-12) return v > 0 ? 1.0 : -1.0;
  return v;
}

/// Projects [p] radially onto the ellipse centred at [c] with semi-axes
/// [rx] / [ry]. A circle is the case rx == ry.
Offset projectOntoEllipse(Offset p, Offset c, double rx, double ry) {
  if (rx <= 0 || ry <= 0) return c;
  final dx = p.dx - c.dx, dy = p.dy - c.dy;
  final s = math.sqrt((dx * dx) / (rx * rx) + (dy * dy) / (ry * ry));
  if (s < 1e-9) return Offset(c.dx + rx, c.dy);
  return Offset(c.dx + dx / s, c.dy + dy / s);
}

/// Snaps [p] onto the nearest of [guides] rays that leave [vp] at equal
/// angular steps. The distance from the vanishing point is preserved.
Offset snapToVanishingRay(Offset p, Offset vp, int guides) {
  final dx = p.dx - vp.dx, dy = p.dy - vp.dy;
  final r = math.sqrt(dx * dx + dy * dy);
  if (r < 1e-9) return vp;
  final n = math.max(1, guides);
  final step = 2 * math.pi / n;
  final a = (math.atan2(dy, dx) / step).round() * step;
  final ca = _cleanTrig(math.cos(a));
  final sa = _cleanTrig(math.sin(a));
  return Offset(vp.dx + r * ca, vp.dy + r * sa);
}

/// Projects [p] orthogonally onto the straight line passing through [origin]
/// at [angleRad] radians.
Offset snapToLine(Offset p, Offset origin, double angleRad) {
  final ux = math.cos(angleRad), uy = math.sin(angleRad);
  final t = (p.dx - origin.dx) * ux + (p.dy - origin.dy) * uy;
  return Offset(origin.dx + t * ux, origin.dy + t * uy);
}

/// Projects [p] onto a line parallel to [angleRad] radians anchored at the
/// stroke's [origin].
Offset snapToParallel(Offset p, Offset origin, double angleRad) =>
    snapToLine(p, origin, angleRad);

/// Projects [p] orthogonally onto the infinite line passing through [a] and [b].
/// If [a] and [b] are coincident, returns [a].
Offset snapToLineBetween(Offset p, Offset a, Offset b) {
  final dx = b.dx - a.dx, dy = b.dy - a.dy;
  final dSq = dx * dx + dy * dy;
  if (dSq < 1e-9) return a;
  final t = ((p.dx - a.dx) * dx + (p.dy - a.dy) * dy) / dSq;
  return Offset(a.dx + t * dx, a.dy + t * dy);
}

/// Projects [p] onto the line segment from [a] to [b], clamping to the segment.
Offset snapToSegment(Offset p, Offset a, Offset b) {
  final dx = b.dx - a.dx, dy = b.dy - a.dy;
  final dSq = dx * dx + dy * dy;
  if (dSq < 1e-9) return a;
  final t = (((p.dx - a.dx) * dx + (p.dy - a.dy) * dy) / dSq).clamp(0.0, 1.0);
  return Offset(a.dx + t * dx, a.dy + t * dy);
}

/// One element of a symmetry group: a rotation about the ruler centre, or a
/// reflection across a line through the centre at [angle] radians.
class SymOp {
  const SymOp.rotate(double radians)
      : reflect = false,
        angle = radians;
  const SymOp.reflect(double axisRadians)
      : reflect = true,
        angle = axisRadians;

  final bool reflect;
  final double angle;

  Offset apply(Offset p, Offset c) {
    final dx = p.dx - c.dx, dy = p.dy - c.dy;
    if (reflect) {
      final c2 = _cleanTrig(math.cos(2 * angle));
      final s2 = _cleanTrig(math.sin(2 * angle));
      return Offset(c.dx + c2 * dx + s2 * dy, c.dy + s2 * dx - c2 * dy);
    }
    final c1 = _cleanTrig(math.cos(angle));
    final s1 = _cleanTrig(math.sin(angle));
    return Offset(c.dx + c1 * dx - s1 * dy, c.dy + s1 * dx + c1 * dy);
  }

  /// Dab orientation is stored in degrees. A reflected stroke direction
  /// becomes 2*axis - direction; a rotated one shifts by the rotation.
  double applyAngleDeg(double deg) {
    final radToDeg = 180 / math.pi;
    return reflect ? 2 * angle * radToDeg - deg : deg + angle * radToDeg;
  }
}

/// N-fold rotational (radial) symmetry: N copies, the first is the identity.
List<SymOp> rotationalOps(int n) {
  final k = math.max(1, n);
  return [for (var i = 0; i < k; i++) SymOp.rotate(2 * math.pi * i / k)];
}

/// Kaleidoscope: the full dihedral group D_N. N rotations plus N reflections.
List<SymOp> kaleidoscopeOps(int n) {
  final k = math.max(1, n);
  return [
    for (var i = 0; i < k; i++) SymOp.rotate(2 * math.pi * i / k),
    for (var i = 0; i < k; i++) SymOp.reflect(math.pi * i / k),
  ];
}

/// Mirror ops for a vertical line, a horizontal line, or both through the
/// centre. Both lines also yield the 180 degree rotation they imply.
List<SymOp> reflectionOps({required bool vertical, required bool horizontal}) {
  final ops = <SymOp>[SymOp.rotate(0)];
  if (vertical) ops.add(SymOp.reflect(math.pi / 2));
  if (horizontal) ops.add(SymOp.reflect(0));
  if (vertical && horizontal) ops.add(SymOp.rotate(math.pi));
  return ops;
}

/// Expands [dabs] by every op in [ops]. The first op is expected to be the
/// identity so the original dabs come first.
List<Dab> applySymOps(List<Dab> dabs, Offset c, List<SymOp> ops) {
  if (ops.isEmpty) return <Dab>[];
  if (ops.length <= 1) {
    return [
      for (final d in dabs)
        Dab(d.x, d.y, d.size, d.angle, d.opacity, d.r, d.g, d.b, d.sprite)
    ];
  }
  final out = <Dab>[];
  for (final op in ops) {
    for (final d in dabs) {
      if (!op.reflect && op.angle == 0) {
        out.add(
            Dab(d.x, d.y, d.size, d.angle, d.opacity, d.r, d.g, d.b, d.sprite));
        continue;
      }
      final p = op.apply(Offset(d.x, d.y), c);
      out.add(Dab(p.dx, p.dy, d.size, op.applyAngleDeg(d.angle), d.opacity,
          d.r, d.g, d.b, d.sprite));
    }
  }
  return out;
}
