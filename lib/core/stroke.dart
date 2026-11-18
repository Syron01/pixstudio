import 'dart:math' as math;
import 'dart:ui';

class StrokePoint {
  const StrokePoint(this.x, this.y, [this.pressure = 0.5]);
  final double x;
  final double y;
  final double pressure;

  Offset get offset => Offset(x, y);
}

/// Weighted moving-average stabilizer (ibis-style 0..10).
class Stabilizer {
  Stabilizer(this.level);
  final int level;
  final List<StrokePoint> _window = [];

  StrokePoint feed(StrokePoint p) {
    if (level <= 0) return p;
    _window.add(p);
    final maxLen = level * 3 + 1;
    if (_window.length > maxLen) _window.removeAt(0);
    var wx = 0.0, wy = 0.0, wp = 0.0, ws = 0.0;
    for (var i = 0; i < _window.length; i++) {
      final w = (i + 1) * (i + 1);
      wx += _window[i].x * w;
      wy += _window[i].y * w;
      wp += _window[i].pressure * w;
      ws += w.toDouble();
    }
    return StrokePoint(wx / ws, wy / ws, wp / ws);
  }

  /// Flushes the remaining moving-average lag at stroke end so real-time smoothed
  /// strokes reach the stylus lift point and don't stop visibly short of pen release.
  List<StrokePoint> finish(StrokePoint end) {
    if (level <= 0 || _window.isEmpty) return const [];
    var wx = 0.0, wy = 0.0, wp = 0.0, ws = 0.0;
    for (var i = 0; i < _window.length; i++) {
      final w = (i + 1) * (i + 1);
      wx += _window[i].x * w;
      wy += _window[i].y * w;
      wp += _window[i].pressure * w;
      ws += w.toDouble();
    }
    final curX = wx / ws;
    final curY = wy / ws;
    final curP = wp / ws;
    final dx = end.x - curX;
    final dy = end.y - curY;
    final dist = math.sqrt(dx * dx + dy * dy);
    if (dist < 1.5) return const [];
    const steps = 4;
    final out = <StrokePoint>[];
    for (var i = 1; i <= steps; i++) {
      final t = i / steps;
      out.add(StrokePoint(
        curX + dx * t,
        curY + dy * t,
        curP + (end.pressure - curP) * t,
      ));
    }
    _window.clear();
    _window.add(out.last);
    return out;
  }

  void reset() => _window.clear();
}

/// Pulled-string "Lazy Rope" stabilizer (Procreate StreamLine / Lazy Nezumi feel).
/// The brush cursor lags behind the pointer on a virtual taut string of length
/// [radiusPx]; movement inside the slack circle suppresses micro-jitter while
/// movement beyond pulls the brush smoothly toward the perimeter.
class RopeStabilizer {
  RopeStabilizer(this.level);
  final int level;
  StrokePoint? _anchor;
  StrokePoint? _cursor;

  double get radiusPx => level <= 0 ? 0.0 : (3.0 + level * 4.5);

  /// Current raw pointer tip (start of the taut tether).
  StrokePoint? get cursor => _cursor;

  /// Current stabilized brush position (end of the taut tether).
  StrokePoint? get anchor => _anchor;

  StrokePoint feed(StrokePoint p) {
    _cursor = p;
    if (level <= 0) {
      _anchor = p;
      return p;
    }
    final a = _anchor;
    if (a == null) {
      _anchor = p;
      return p;
    }
    final dx = p.x - a.x;
    final dy = p.y - a.y;
    final dist = math.sqrt(dx * dx + dy * dy);
    final r = radiusPx;
    if (dist <= r || dist < 1e-6) {
      // Smoothly blend pressure even while string is slack.
      final next = StrokePoint(a.x, a.y, a.pressure + (p.pressure - a.pressure) * 0.35);
      _anchor = next;
      return next;
    }
    final pull = (dist - r) / dist;
    final next = StrokePoint(
      a.x + dx * pull,
      a.y + dy * pull,
      a.pressure + (p.pressure - a.pressure) * 0.55,
    );
    _anchor = next;
    return next;
  }

  /// Releases the remaining taut slack cleanly at stroke end so the line finishes
  /// smoothly toward the pen lift point without snapping jarringly.
  List<StrokePoint> finish(StrokePoint end) {
    final a = _anchor;
    if (level <= 0 || a == null) return const [];
    final dx = end.x - a.x;
    final dy = end.y - a.y;
    final dist = math.sqrt(dx * dx + dy * dy);
    if (dist < 1.5) return const [];
    const steps = 4;
    final out = <StrokePoint>[];
    for (var i = 1; i <= steps; i++) {
      final t = i / steps;
      out.add(StrokePoint(
        a.x + dx * t * 0.85,
        a.y + dy * t * 0.85,
        a.pressure + (end.pressure - a.pressure) * t,
      ));
    }
    _anchor = out.last;
    return out;
  }

  void reset() {
    _anchor = null;
    _cursor = null;
  }
}

/// Resample a polyline so dabs land every [spacing] pixels, interpolating
/// pressure. Returns points including the first.
List<StrokePoint> resample(List<StrokePoint> pts, double spacing) {
  if (pts.isEmpty || spacing <= 0.5) return pts;
  final out = <StrokePoint>[pts.first];
  var prev = pts.first;
  var acc = 0.0;
  for (var i = 1; i < pts.length; i++) {
    var a = prev;
    final b = pts[i];
    var seg = math.sqrt((b.x - a.x) * (b.x - a.x) + (b.y - a.y) * (b.y - a.y));
    while (acc + seg >= spacing && seg > 0) {
      final t = (spacing - acc) / seg;
      final p = StrokePoint(
        a.x + (b.x - a.x) * t,
        a.y + (b.y - a.y) * t,
        a.pressure + (b.pressure - a.pressure) * t,
      );
      out.add(p);
      a = p;
      seg = math.sqrt((b.x - a.x) * (b.x - a.x) + (b.y - a.y) * (b.y - a.y));
      acc = 0;
    }
    acc += seg;
    prev = b;
  }
  final last = pts.last;
  if ((out.last.x - last.x).abs() + (out.last.y - last.y).abs() > 0.01) {
    out.add(last);
  }
  return out;
}

double pressureCurve(double p, double gamma) {
  final c = p.clamp(0.0, 1.0);
  return math.pow(c, gamma).toDouble();
}

/// Post-correction: centred multi-pass triangular smoothing over the whole path.
/// Unlike [Stabilizer] it looks ahead as well as behind, so it adds no lag.
/// Higher levels run multiple tighter passes to suppress jitter without
/// collapsing arches, while strongly preserving sharp corners (< 65 deg turn)
/// and keeping endpoints and clamped pressures `0.0..1.0` intact.
List<StrokePoint> smoothPathCentered(List<StrokePoint> pts, int level) {
  if (level <= 0 || pts.length < 3) return List.of(pts);
  final n = pts.length;
  final passes = level <= 2 ? 1 : math.min(4, (level / 2).ceil());
  final r = level <= 2 ? level : math.min(4, math.max(2, (level / passes).ceil()));
  // Keep cumulative corner retention consistent across multi-pass runs.
  final cornerKeep = 1.0 - 0.20 / passes;

  final first = pts.first.pressure >= 0.0 && pts.first.pressure <= 1.0
      ? pts.first
      : StrokePoint(
          pts.first.x,
          pts.first.y,
          pts.first.pressure.clamp(0.0, 1.0).toDouble(),
        );
  final last = pts.last.pressure >= 0.0 && pts.last.pressure <= 1.0
      ? pts.last
      : StrokePoint(
          pts.last.x,
          pts.last.y,
          pts.last.pressure.clamp(0.0, 1.0).toDouble(),
        );

  var cur = List<StrokePoint>.of(pts);
  cur[0] = first;
  cur[n - 1] = last;

  for (var pass = 0; pass < passes; pass++) {
    final next = List<StrokePoint>.filled(n, first);
    next[0] = first;
    next[n - 1] = last;
    for (var i = 1; i < n - 1; i++) {
      var wx = 0.0, wy = 0.0, wp = 0.0, ws = 0.0;
      for (var k = -r; k <= r; k++) {
        final j = (i + k).clamp(0, n - 1);
        final w = (r + 1 - k.abs()).toDouble();
        wx += cur[j].x * w;
        wy += cur[j].y * w;
        wp += cur[j].pressure * w;
        ws += w;
      }
      var nx = wx / ws;
      var ny = wy / ws;
      final np = (wp / ws).clamp(0.0, 1.0).toDouble();

      final ax = cur[i].x - cur[i - 1].x;
      final ay = cur[i].y - cur[i - 1].y;
      final bx = cur[i + 1].x - cur[i].x;
      final by = cur[i + 1].y - cur[i].y;
      final lenA = math.sqrt(ax * ax + ay * ay);
      final lenB = math.sqrt(bx * bx + by * by);
      if (lenA > 1e-6 && lenB > 1e-6) {
        final dot = (ax * bx + ay * by) / (lenA * lenB);
        if (dot < 0.42) {
          nx = cur[i].x * cornerKeep + nx * (1.0 - cornerKeep);
          ny = cur[i].y * cornerKeep + ny * (1.0 - cornerKeep);
        }
      }
      next[i] = StrokePoint(nx, ny, np);
    }
    cur = next;
  }
  return cur;
}
