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

  void reset() => _window.clear();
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

/// Post-correction: centred triangular smoothing over the whole path.
/// Unlike [Stabilizer] it looks ahead as well as behind, so it adds no lag.
/// The first and last points are kept exactly so the stroke still starts and
/// ends where the pen did.
List<StrokePoint> smoothPathCentered(List<StrokePoint> pts, int level) {
  if (level <= 0 || pts.length < 3) return List.of(pts);
  final n = pts.length;
  final r = level;
  final out = <StrokePoint>[];
  for (var i = 0; i < n; i++) {
    var wx = 0.0, wy = 0.0, wp = 0.0, ws = 0.0;
    for (var k = -r; k <= r; k++) {
      final j = (i + k).clamp(0, n - 1);
      final w = (r + 1 - k.abs()).toDouble();
      wx += pts[j].x * w;
      wy += pts[j].y * w;
      wp += pts[j].pressure * w;
      ws += w;
    }
    out.add(StrokePoint(wx / ws, wy / ws, wp / ws));
  }
  out[0] = pts.first;
  out[n - 1] = pts.last;
  return out;
}
