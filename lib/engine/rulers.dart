import 'dart:math' as math;
import 'dart:ui';

import 'dabs.dart';

/// Geometry helpers for the drawing rulers. Everything here is pure so it can
/// be unit tested without a controller or a canvas.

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
  return Offset(vp.dx + r * math.cos(a), vp.dy + r * math.sin(a));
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
      final c2 = math.cos(2 * angle), s2 = math.sin(2 * angle);
      return Offset(c.dx + c2 * dx + s2 * dy, c.dy + s2 * dx - c2 * dy);
    }
    final c1 = math.cos(angle), s1 = math.sin(angle);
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
  if (ops.length <= 1) return dabs;
  final out = <Dab>[];
  for (final op in ops) {
    for (final d in dabs) {
      if (!op.reflect && op.angle == 0) {
        out.add(d);
        continue;
      }
      final p = op.apply(Offset(d.x, d.y), c);
      out.add(Dab(p.dx, p.dy, d.size, op.applyAngleDeg(d.angle), d.opacity,
          d.r, d.g, d.b, d.sprite));
    }
  }
  return out;
}
