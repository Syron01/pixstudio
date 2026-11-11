import 'dart:math' as math;
import 'dart:ui';

class ColorX {
  static List<double> rgbToHsv(int r, int g, int b) {
    final rf = r / 255, gf = g / 255, bf = b / 255;
    final mx = math.max(rf, math.max(gf, bf));
    final mn = math.min(rf, math.min(gf, bf));
    final d = mx - mn;
    double h = 0;
    if (d > 0) {
      if (mx == rf) {
        h = ((gf - bf) / d) % 6;
      } else if (mx == gf) {
        h = (bf - rf) / d + 2;
      } else {
        h = (rf - gf) / d + 4;
      }
      h *= 60;
      if (h < 0) h += 360;
    }
    final s = mx == 0 ? 0.0 : d / mx;
    return [h, s, mx];
  }

  static List<int> hsvToRgb(double h, double s, double v) {
    final c = v * s;
    final hp = (h % 360) / 60;
    final x = c * (1 - ((hp % 2) - 1).abs());
    double r = 0, g = 0, b = 0;
    if (hp < 1) {
      r = c; g = x;
    } else if (hp < 2) {
      r = x; g = c;
    } else if (hp < 3) {
      g = c; b = x;
    } else if (hp < 4) {
      g = x; b = c;
    } else if (hp < 5) {
      r = x; b = c;
    } else {
      r = c; b = x;
    }
    final m = v - c;
    return [
      ((r + m) * 255).round(),
      ((g + m) * 255).round(),
      ((b + m) * 255).round(),
    ];
  }

  static Color fromHsv(double h, double s, double v, [double a = 1]) {
    final rgb = hsvToRgb(h, s, v);
    return Color.fromARGB((a * 255).round(), rgb[0], rgb[1], rgb[2]);
  }

  static String toHex(Color c) {
    final r = (c.r * 255).round().toRadixString(16).padLeft(2, '0');
    final g = (c.g * 255).round().toRadixString(16).padLeft(2, '0');
    final b = (c.b * 255).round().toRadixString(16).padLeft(2, '0');
    return '#$r$g$b'.toUpperCase();
  }

  static Color? fromHex(String hex) {
    var h = hex.replaceAll('#', '').trim();
    if (h.length == 3) {
      h = h.split('').map((c) => '$c$c').join();
    }
    if (h.length == 6) h = 'FF$h';
    if (h.length != 8) return null;
    final v = int.tryParse(h, radix: 16);
    if (v == null) return null;
    return Color(v);
  }

  static Color lerp(Color a, Color b, double t) => Color.lerp(a, b, t)!;
}