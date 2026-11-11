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

class Px {
  static PxTokens of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? PxTokens.dark
          : PxTokens.light;

  static const double radiusPanel = 28;
  static const double radiusCard = 22;
  static const double blur = 24;

  static ThemeData theme(bool dark) {
    final t = dark ? PxTokens.dark : PxTokens.light;
    final base = ThemeData(
      brightness: dark ? Brightness.dark : Brightness.light,
      scaffoldBackgroundColor: t.bg,
      colorScheme: ColorScheme.fromSeed(
        seedColor: t.glow,
        brightness: dark ? Brightness.dark : Brightness.light,
      ).copyWith(surface: t.bg, primary: t.accent),
      fontFamily: 'Manrope',
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
    );
    return base.copyWith(
      textTheme: base.textTheme.apply(
        bodyColor: t.text,
        displayColor: t.text,
        fontFamily: 'Manrope',
      ),
      tooltipTheme: TooltipThemeData(
        textStyle: TextStyle(color: t.text, fontSize: 12),
        decoration: BoxDecoration(
          color: t.pill,
          borderRadius: BorderRadius.circular(10),
        ),
      ),
    );
  }

  static TextStyle display(BuildContext context, double size,
          {FontWeight weight = FontWeight.w300, Color? color}) =>
      TextStyle(
        fontFamily: 'Space Grotesk',
        fontSize: size,
        fontWeight: weight,
        color: color ?? of(context).text,
        letterSpacing: -0.5,
        height: 1.1,
      );

  static TextStyle body(BuildContext context, double size,
          {FontWeight weight = FontWeight.w400, Color? color}) =>
      TextStyle(
        fontFamily: 'Manrope',
        fontSize: size,
        fontWeight: weight,
        color: color ?? of(context).text,
      );
}