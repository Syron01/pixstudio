import 'package:flutter/material.dart';

/// Tonal design tokens. Surfaces separate by tone (background → panel → well
/// → pill), never by outline borders. The accent is a neutral ink/paper tone,
/// so selected states read as a step in tone rather than a splash of hue.
class PxTokens {
  const PxTokens({
    required this.bg,
    required this.bgGlow,
    required this.panel,
    required this.panelBorder,
    required this.text,
    required this.muted,
    required this.accent,
    required this.glow,
    required this.pill,
    required this.pillText,
    required this.danger,
    required this.canvasBg,
    this.paper = const Color(0xFFFFFFF0),
    this.onPaper = const Color(0xFF1C1B18),
    this.bar = const Color(0xFFF1F0EE),
    this.onBar = const Color(0xFF1C1B18),
    this.link = const Color(0xFF1C1B18),
    this.well = const Color(0xFFF5F5F5),
    this.chip = const Color(0xDBFAFAFA),
  });

  /// Gallery page background and its text.
  final Color paper;
  final Color onPaper;

  /// Solid top/bottom chrome bars and their icons.
  final Color bar;
  final Color onBar;

  /// Action text color ("Select", "Edit", "Back").
  final Color link;

  /// Inset tonal surface inside panels (fields, tracks, category rails).
  final Color well;

  /// Round translucent chips floating over the canvas.
  final Color chip;

  final Color bg;
  final Color bgGlow;
  final Color panel;

  /// Subtle border for panels and soft-UI depth.
  final Color panelBorder;
  final Color text;
  final Color muted;
  final Color accent;
  final Color glow;
  final Color pill;
  final Color pillText;
  final Color danger;
  final Color canvasBg;

  /// Text/icon color that reads well on top of [accent].
  Color get onAccent => readableOn(bestOn(accent), [accent], min: 4.5);

  static const dark = PxTokens(
    bg: Color(0xFF000000),
    bgGlow: Color(0x00000000),
    panel: Color(0xF5101010),
    panelBorder: Color(0x18FFFFFF),
    text: Color(0xFFF5F5F5),
    muted: Color(0xFF9A9A9A),
    accent: Color(0xFFF5F5F5),
    glow: Color(0xFFF5F5F5),
    pill: Color(0xFF141210),
    pillText: Color(0xFFF5F5F5),
    danger: Color(0xFFFF6B6B),
    canvasBg: Color(0xFF0A0A0A),
  );

  static const light = PxTokens(
    bg: Color(0xFFFFFFF0),
    bgGlow: Color(0x00000000),
    panel: Color(0xF7FAFAFA),
    panelBorder: Color(0x12000000),
    text: Color(0xFF1C1B18),
    muted: Color(0xFF6E6C66),
    accent: Color(0xFF1C1B18),
    glow: Color(0xFF1C1B18),
    pill: Color(0xFFFFFFFF),
    pillText: Color(0xFF1C1B18),
    danger: Color(0xFFC8442E),
    canvasBg: Color(0xFFEAE8E1),
  );
}

/// Spacing density for Material controls.
enum PxDensity {
  compact,
  comfortable,
  spacious;

  VisualDensity get visualDensity => switch (this) {
    PxDensity.compact => VisualDensity.compact,
    PxDensity.comfortable => VisualDensity.standard,
    PxDensity.spacious => const VisualDensity(horizontal: 1, vertical: 1),
  };
}

/// Plain data describing the user's appearance choices.
class PxAppearance {
  const PxAppearance({
    this.themeId = 'ivory',
    this.cornerRadius = 22,
    this.glass = true,
    this.uiScale = 1.0,
    this.density = PxDensity.comfortable,
  });

  final String themeId;
  final double cornerRadius;
  final bool glass;
  final double uiScale;
  final PxDensity density;
}

/// A named palette. Everything else (panels, wells, pills, muted text) is
/// derived from these few colors so every theme stays coherent and tonal.
class PxThemeDef {
  const PxThemeDef({
    required this.id,
    required this.name,
    required this.isDark,
    required this.bg,
    required this.surface,
    required this.text,
    this.paper,
    this.canvas,
  });

  final String id;
  final String name;
  final bool isDark;
  final Color bg;
  final Color surface;
  final Color text;

  /// Optional gallery page color; defaults to [bg].
  final Color? paper;

  /// Optional editor workspace color around the canvas.
  final Color? canvas;

  PxTokens tokens({bool glass = true}) {
    final panelAlpha = glass ? (isDark ? 0.96 : 0.97) : 1.0;
    final panel = surface.withValues(alpha: panelAlpha);
    final panelOpaque = Color.alphaBlend(panel, bg);
    final edge = isDark ? const Color(0xFFFFFFFF) : const Color(0xFF000000);
    // Monochrome accent: the text ink (light) or paper (dark), nudged only if
    // it would fail UI-component contrast. Selected = a tone, not a hue.
    final a = readableOn(text, [panelOpaque, bg], towards: edge, min: 3.0);
    final body = readableOn(text, [panelOpaque, bg], towards: edge);
    final muted = readableOn(
      Color.lerp(body, bg, 0.45)!,
      [panelOpaque, bg],
      towards: body,
    );
    final pill = bestOn(a);
    final pillText = readableOn(bestOn(pill), [pill], min: 4.5);
    final borderC = isDark
        ? const Color(0x18FFFFFF)
        : const Color(0x12000000);
    final dangerRaw = isDark ? const Color(0xFFFF6B6B) : const Color(0xFFC8442E);
    final danger = readableOn(dangerRaw, [panelOpaque, bg], towards: edge, min: 4.5);
    final barC = isDark
        ? Color.lerp(bg, const Color(0xFFFFFFFF), 0.07)!
        : Color.lerp(surface, text, 0.05)!;
    final link = readableOn(a, [barC, panelOpaque, bg], towards: edge, min: 4.5);
    final paperC = paper ?? bg;
    final onPaperC = bestOn(paperC) == const Color(0xFFFFFFFF)
        ? const Color(0xFFF5F5F5)
        : const Color(0xFF1C1B18);
    final wellC = isDark
        ? Color.lerp(surface, const Color(0xFF000000), 0.45)!
        : Color.lerp(surface, text, 0.06)!;
    final work = canvas ?? Color.lerp(bg, text, isDark ? 0.05 : 0.06)!;
    return PxTokens(
      paper: paperC,
      onPaper: onPaperC,
      bar: barC,
      onBar: bestOn(barC),
      link: link,
      well: wellC,
      chip: surface.withValues(alpha: isDark ? 0.82 : 0.86),
      bg: bg,
      bgGlow: const Color(0x00000000),
      panel: panel,
      panelBorder: borderC,
      text: body,
      muted: muted,
      accent: a,
      glow: a,
      pill: pill,
      pillText: pillText,
      danger: danger,
      canvasBg: work,
    );
  }
}

/// WCAG 2.x contrast ratio between two opaque colors (1.0 to 21.0).
double contrastRatio(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

/// Picks whichever of a few high-contrast candidates reads best on [bg].
Color bestOn(Color bg) {
  const candidates = [Color(0xFFFFFFFF), Color(0xFF141210)];
  var best = candidates.first;
  var bestRatio = 0.0;
  for (final c in candidates) {
    final r = contrastRatio(c, bg);
    if (r > bestRatio) {
      bestRatio = r;
      best = c;
    }
  }
  return best;
}

/// Nudges [fg] toward [towards] until it reaches [min] contrast against every
/// color in [over]. Returns [fg] unchanged if it already passes.
Color readableOn(
  Color fg,
  List<Color> over, {
  Color? towards,
  double min = 4.5,
}) {
  final target = towards ?? bestOn(over.first);
  bool ok(Color c) => over.every((b) => contrastRatio(c, b) >= min);
  // Walk from fg toward the target and keep the first color that passes, so
  // the result stays as close to fg as possible.
  for (var k = 0.0; k <= 1.0001; k += 0.01) {
    final c = Color.lerp(fg, target, k.clamp(0.0, 1.0))!;
    if (ok(c)) return c;
  }
  return target;
}

class PxThemes {
  PxThemes._();

  /// Exactly four themes: two light (Ivory is the default, built from the
  /// Silk Ivory / Cloud Mist / Moonstone / Muted Sage palette) and two dark
  /// (pure OLED black and warm Charcoal).
  static const List<PxThemeDef> all = [
    PxThemeDef(
      id: 'ivory',
      name: 'Ivory',
      isDark: false,
      bg: Color(0xFFFFFFF0), // Silk Ivory
      surface: Color(0xFFFAFAFA), // Cloud Mist
      text: Color(0xFF1C1B18),
      paper: Color(0xFFFFFFF0),
      canvas: Color(0xFFEAE8E1), // Muted Sage
    ),
    PxThemeDef(
      id: 'cloud',
      name: 'Cloud',
      isDark: false,
      bg: Color(0xFFF5F5F5), // Moonstone Gray
      surface: Color(0xFFFAFAFA),
      text: Color(0xFF1B1D20),
      paper: Color(0xFFF5F5F5),
      canvas: Color(0xFFE4E6E9),
    ),
    PxThemeDef(
      id: 'oled',
      name: 'OLED',
      isDark: true,
      bg: Color(0xFF000000),
      surface: Color(0xFF101010),
      text: Color(0xFFF5F5F5),
      paper: Color(0xFF000000),
      canvas: Color(0xFF0A0A0A),
    ),
    PxThemeDef(
      id: 'charcoal',
      name: 'Charcoal',
      isDark: true,
      bg: Color(0xFF161616),
      surface: Color(0xFF202020),
      text: Color(0xFFEAE8E1),
      paper: Color(0xFF161616),
      canvas: Color(0xFF1C1C1C),
    ),
  ];

  static PxThemeDef byId(String id) =>
      all.firstWhere((t) => t.id == id, orElse: () => all.first);
}

class Px {
  Px._();

  static PxTokens _tokens = PxTokens.light;
  static double _cardRadius = 22;
  static bool _glass = true;
  static double _uiScale = 1.0;

  static PxTokens of(BuildContext context) => _tokens;

  /// Corner radius for cards, set from the user's appearance settings.
  static double get radiusCard => _cardRadius;

  /// Panel radius. Kept const because GlassPanel uses it as a const default.
  static const double radiusPanel = 22;

  /// Backdrop blur sigma. Zero when glass blur is turned off.
  static double get blur => _glass ? 24 : 0;

  /// Extra text/UI scale chosen by the user (1.0 = normal).
  static double get uiScale => _uiScale;

  static ThemeData theme(PxAppearance a) {
    final def = PxThemes.byId(a.themeId);
    final dark = def.isDark;
    final t = def.tokens(glass: a.glass);
    _tokens = t;
    _cardRadius = a.cornerRadius;
    _glass = a.glass;
    _uiScale = a.uiScale;

    final base = ThemeData(
      brightness: dark ? Brightness.dark : Brightness.light,
      scaffoldBackgroundColor: t.bg,
      colorScheme: ColorScheme.fromSeed(
        seedColor: t.accent,
        brightness: dark ? Brightness.dark : Brightness.light,
      ).copyWith(surface: t.bg, primary: t.accent, onSurface: t.text),
      fontFamily: 'Manrope',
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
      visualDensity: a.density.visualDensity,
    );
    return base.copyWith(
      textTheme: base.textTheme.apply(
        bodyColor: t.text,
        displayColor: t.text,
        fontFamily: 'Manrope',
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.selected) ? t.pill : t.muted),
        trackColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.selected) ? t.accent : t.well),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      tooltipTheme: TooltipThemeData(
        textStyle: TextStyle(color: t.pillText, fontSize: 12),
        decoration: BoxDecoration(
          color: t.pill,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: t.panelBorder, width: 0.5),
        ),
      ),
    );
  }

  static TextStyle display(
    BuildContext context,
    double size, {
    FontWeight weight = FontWeight.w300,
    Color? color,
  }) => TextStyle(
    fontFamily: 'Manrope',
    fontSize: size,
    fontWeight: weight,
    color: color ?? of(context).text,
    letterSpacing: -0.5,
    height: 1.1,
  );

  static TextStyle body(
    BuildContext context,
    double size, {
    FontWeight weight = FontWeight.w400,
    Color? color,
  }) => TextStyle(
    fontFamily: 'Manrope',
    fontSize: size,
    fontWeight: weight,
    color: color ?? of(context).text,
  );
}
