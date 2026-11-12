import 'package:flutter/material.dart';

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
  });

  final Color bg;
  final Color bgGlow;
  final Color panel;
  final Color panelBorder;
  final Color text;
  final Color muted;
  final Color accent;
  final Color glow;
  final Color pill;
  final Color pillText;
  final Color danger;
  final Color canvasBg;

  /// Text/icon color that reads well on top of [accent] (WCAG AA where the
  /// palette allows it). Used for selected-state fills.
  Color get onAccent => bestOn(accent);

  static const dark = PxTokens(
    bg: Color(0xFF161310),
    bgGlow: Color(0x33FF9EBB),
    panel: Color(0x14FFFFFF),
    panelBorder: Color(0x24FFFFFF),
    text: Color(0xFFF2EDE4),
    muted: Color(0xFFA79E93),
    accent: Color(0xFFF6C9D4),
    glow: Color(0xFFFF9EBB),
    pill: Color(0xFF26221E),
    pillText: Color(0xFFF2EDE4),
    danger: Color(0xFFE4573D),
    canvasBg: Color(0xFF201D1A),
  );

  static const light = PxTokens(
    bg: Color(0xFFF2EDE6),
    bgGlow: Color(0x40FF9EBB),
    panel: Color(0xB3FFFFFF),
    panelBorder: Color(0x1F000000),
    text: Color(0xFF201D1A),
    muted: Color(0xFF7C746A),
    accent: Color(0xFFD96C9F),
    glow: Color(0xFFFF9EBB),
    pill: Color(0xFF26221E),
    pillText: Color(0xFFF2EDE4),
    danger: Color(0xFFE4573D),
    canvasBg: Color(0xFFE7E0D6),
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
    this.themeId = 'dark',
    this.accent,
    this.cornerRadius = 22,
    this.glass = true,
    this.uiScale = 1.0,
    this.density = PxDensity.comfortable,
  });

  final String themeId;

  /// Null means "use the theme's own accent".
  final Color? accent;
  final double cornerRadius;
  final bool glass;
  final double uiScale;
  final PxDensity density;
}

/// A named palette. Everything else (panels, borders, pills, muted text)
/// is derived from these few colors so every theme stays coherent.
class PxThemeDef {
  const PxThemeDef({
    required this.id,
    required this.name,
    required this.isDark,
    required this.bg,
    required this.surface,
    required this.accent,
    required this.text,
  });

  final String id;
  final String name;
  final bool isDark;
  final Color bg;
  final Color surface;
  final Color accent;
  final Color text;

  PxTokens tokens({bool glass = true, Color? accent}) {
    // Surfaces are (nearly) opaque. There is no backdrop blur, so the canvas
    // never smears into the panels; "glass" only means a hint of see-through.
    final panelAlpha = glass ? (isDark ? 0.96 : 0.97) : 1.0;
    final panel = surface.withValues(alpha: panelAlpha);
    // Opaque composite of the panel over the page background. Contrast is
    // enforced against this, so translucency cannot break WCAG AA.
    final panelOpaque = Color.alphaBlend(panel, bg);
    final edge = isDark ? const Color(0xFFFFFFFF) : const Color(0xFF000000);
    // Accent must be at least 3:1 against panels (UI component contrast).
    final a = readableOn(accent ?? this.accent, [panelOpaque],
        towards: edge, min: 3.0);
    // Body text meets 4.5:1 on both the panel and the page background.
    final body = readableOn(text, [panelOpaque, bg], towards: edge);
    final muted = readableOn(
      Color.lerp(body, bg, 0.42)!,
      [panelOpaque, bg],
      towards: body,
    );
    final pill = isDark ? surface : body;
    final pillText = isDark ? body : bg;
    return PxTokens(
      bg: bg,
      bgGlow: a.withValues(alpha: isDark ? 0.20 : 0.25),
      panel: panel,
      panelBorder: body.withValues(alpha: isDark ? 0.14 : 0.13),
      text: body,
      muted: muted,
      accent: a,
      glow: a,
      pill: pill,
      pillText: readableOn(pillText, [pill]),
      danger: const Color(0xFFE4573D),
      canvasBg: Color.lerp(bg, text, isDark ? 0.06 : 0.07)!,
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

  static const List<PxThemeDef> all = [
    PxThemeDef(
      id: 'dark',
      name: 'Dark',
      isDark: true,
      bg: Color(0xFF161310),
      surface: Color(0xFF2A2521),
      accent: Color(0xFFF6C9D4),
      text: Color(0xFFF2EDE4),
    ),
    PxThemeDef(
      id: 'light',
      name: 'Light',
      isDark: false,
      bg: Color(0xFFF2EDE6),
      surface: Color(0xFFFFFFFF),
      accent: Color(0xFFD96C9F),
      text: Color(0xFF201D1A),
    ),
    PxThemeDef(
      id: 'snow',
      name: 'Snow',
      isDark: false,
      bg: Color(0xFFF7F9FC),
      surface: Color(0xFFFFFFFF),
      accent: Color(0xFF3B82C4),
      text: Color(0xFF1B2430),
    ),
    PxThemeDef(
      id: 'oled',
      name: 'OLED Black',
      isDark: true,
      bg: Color(0xFF000000),
      surface: Color(0xFF121212),
      accent: Color(0xFF00E5C3),
      text: Color(0xFFFFFFFF),
    ),
    PxThemeDef(
      id: 'night',
      name: 'Night',
      isDark: true,
      bg: Color(0xFF0E1320),
      surface: Color(0xFF1A2134),
      accent: Color(0xFF8AB4FF),
      text: Color(0xFFE6EAF5),
    ),
    PxThemeDef(
      id: 'cherry',
      name: 'Cherry',
      isDark: true,
      bg: Color(0xFF2A0A12),
      surface: Color(0xFF3D1420),
      accent: Color(0xFFFF4D6D),
      text: Color(0xFFFFE8EC),
    ),
    PxThemeDef(
      id: 'gray',
      name: 'Gray',
      isDark: true,
      bg: Color(0xFF2B2D31),
      surface: Color(0xFF3A3D43),
      accent: Color(0xFFA7B1C2),
      text: Color(0xFFE4E6EB),
    ),
    PxThemeDef(
      id: 'dark_blue',
      name: 'Dark Blue',
      isDark: true,
      bg: Color(0xFF0B1A33),
      surface: Color(0xFF14284B),
      accent: Color(0xFF4DA3FF),
      text: Color(0xFFDDEBFF),
    ),
    PxThemeDef(
      id: 'sakura',
      name: 'Sakura',
      isDark: false,
      bg: Color(0xFFFDF1F5),
      surface: Color(0xFFFFFFFF),
      accent: Color(0xFFE77FA4),
      text: Color(0xFF4A2B37),
    ),
    PxThemeDef(
      id: 'forest',
      name: 'Forest',
      isDark: true,
      bg: Color(0xFF13221A),
      surface: Color(0xFF1D3327),
      accent: Color(0xFF7BD389),
      text: Color(0xFFE3F1E6),
    ),
    PxThemeDef(
      id: 'ocean',
      name: 'Ocean',
      isDark: true,
      bg: Color(0xFF0F2B3D),
      surface: Color(0xFF164156),
      accent: Color(0xFF38C2D6),
      text: Color(0xFFE2F6FA),
    ),
    PxThemeDef(
      id: 'sunset',
      name: 'Sunset',
      isDark: true,
      bg: Color(0xFF2D1B1E),
      surface: Color(0xFF3F262A),
      accent: Color(0xFFFF8A4C),
      text: Color(0xFFFFEFE6),
    ),
    PxThemeDef(
      id: 'lavender',
      name: 'Lavender',
      isDark: false,
      bg: Color(0xFFF3EFFA),
      surface: Color(0xFFFFFFFF),
      accent: Color(0xFF8E6CD8),
      text: Color(0xFF2D2344),
    ),
    PxThemeDef(
      id: 'mint',
      name: 'Mint',
      isDark: false,
      bg: Color(0xFFEEF8F3),
      surface: Color(0xFFFFFFFF),
      accent: Color(0xFF2FA887),
      text: Color(0xFF17332A),
    ),
    PxThemeDef(
      id: 'coffee',
      name: 'Coffee',
      isDark: true,
      bg: Color(0xFF2A1F18),
      surface: Color(0xFF3B2D23),
      accent: Color(0xFFD9A066),
      text: Color(0xFFF3E6D8),
    ),
    PxThemeDef(
      id: 'nord',
      name: 'Nord',
      isDark: true,
      bg: Color(0xFF2E3440),
      surface: Color(0xFF3B4252),
      accent: Color(0xFF88C0D0),
      text: Color(0xFFECEFF4),
    ),
    PxThemeDef(
      id: 'solarized_light',
      name: 'Solarized Light',
      isDark: false,
      bg: Color(0xFFFDF6E3),
      surface: Color(0xFFEEE8D5),
      accent: Color(0xFF268BD2),
      text: Color(0xFF586E75),
    ),
    PxThemeDef(
      id: 'solarized_dark',
      name: 'Solarized Dark',
      isDark: true,
      bg: Color(0xFF002B36),
      surface: Color(0xFF073642),
      accent: Color(0xFF2AA198),
      text: Color(0xFF93A1A1),
    ),
    PxThemeDef(
      id: 'dracula',
      name: 'Dracula',
      isDark: true,
      bg: Color(0xFF282A36),
      surface: Color(0xFF343746),
      accent: Color(0xFFBD93F9),
      text: Color(0xFFF8F8F2),
    ),
    PxThemeDef(
      id: 'monokai',
      name: 'Monokai',
      isDark: true,
      bg: Color(0xFF272822),
      surface: Color(0xFF3E3D32),
      accent: Color(0xFFA6E22E),
      text: Color(0xFFF8F8F2),
    ),
    PxThemeDef(
      id: 'high_contrast',
      name: 'High Contrast',
      isDark: true,
      bg: Color(0xFF000000),
      surface: Color(0xFF1A1A1A),
      accent: Color(0xFFFFFF00),
      text: Color(0xFFFFFFFF),
    ),
    PxThemeDef(
      id: 'paper',
      name: 'Paper',
      isDark: false,
      bg: Color(0xFFF4ECD8),
      surface: Color(0xFFFBF7EC),
      accent: Color(0xFF9C6B30),
      text: Color(0xFF3B2F20),
    ),
  ];

  static PxThemeDef byId(String id) =>
      all.firstWhere((t) => t.id == id, orElse: () => all.first);
}

/// Accent colors offered in settings. The "theme default" option is null.
const List<Color> pxAccentPresets = [
  Color(0xFFF6C9D4),
  Color(0xFFFF4D6D),
  Color(0xFFFF8A4C),
  Color(0xFFFFD166),
  Color(0xFF6BCB77),
  Color(0xFF2AA198),
  Color(0xFF4DA3FF),
  Color(0xFF8E6CD8),
];

class Px {
  Px._();

  static PxTokens _tokens = PxTokens.dark;
  static double _cardRadius = 22;
  static bool _glass = true;
  static double _uiScale = 1.0;

  static PxTokens of(BuildContext context) => _tokens;

  /// Corner radius for cards, set from the user's appearance settings.
  static double get radiusCard => _cardRadius;

  /// Panel radius. Kept const because GlassPanel uses it as a const default.
  static const double radiusPanel = 28;

  /// Backdrop blur sigma. Zero when glass blur is turned off.
  static double get blur => _glass ? 24 : 0;

  /// Extra text/UI scale chosen by the user (1.0 = normal).
  static double get uiScale => _uiScale;

  static ThemeData theme(PxAppearance a) {
    final def = PxThemes.byId(a.themeId);
    final dark = def.isDark;
    final t = def.tokens(glass: a.glass, accent: a.accent);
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
      tooltipTheme: TooltipThemeData(
        textStyle: TextStyle(color: t.pillText, fontSize: 12),
        decoration: BoxDecoration(
          color: t.pill,
          borderRadius: BorderRadius.circular(10),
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
    fontFamily: 'Space Grotesk',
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
