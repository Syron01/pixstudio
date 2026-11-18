import 'package:flutter/material.dart';

import 'theme.dart';

/// Flat tonal surface: a solid (or barely translucent) fill that separates
/// from the page by tone plus one soft shadow. No outline border and no
/// backdrop blur, so the canvas behind a panel never bleeds into it.
class GlassPanel extends StatelessWidget {
  const GlassPanel({
    super.key,
    required this.child,
    this.radius = Px.radiusPanel,
    this.padding = const EdgeInsets.all(16),
    this.tint,
    this.border = true,
  });

  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;
  final Color? tint;
  final bool border;

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: tint ?? t.panel,
        borderRadius: BorderRadius.circular(radius),
        border: border ? Border.all(color: t.panelBorder, width: 0.5) : null,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: t.panel.computeLuminance() > 0.5 ? 0.08 : 0.30),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: child,
    );
  }
}

class GlassCircle extends StatelessWidget {
  const GlassCircle({
    super.key,
    required this.icon,
    this.onTap,
    this.selected = false,
    this.size = 46,
    this.tooltip,
    this.iconSize = 20,
    this.color,
  });

  final IconData icon;
  final VoidCallback? onTap;
  final bool selected;
  final double size;
  final String? tooltip;
  final double iconSize;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    final button = AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      curve: Curves.easeOut,
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: selected ? t.accent : t.well,
        border: Border.all(
          color: selected ? t.accent : t.panelBorder,
          width: 0.5,
        ),
      ),
      child: Icon(
        icon,
        size: iconSize,
        color: color ?? (selected ? t.onAccent : t.text),
      ),
    );
    final wrapped = tooltip != null
        ? Tooltip(message: tooltip!, child: button)
        : button;
    return Material(
      color: Colors.transparent,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: wrapped,
      ),
    );
  }
}

class PxPill extends StatelessWidget {
  const PxPill({
    super.key,
    required this.label,
    this.onTap,
    this.icon,
    this.filled = true,
    this.small = false,
    this.selected = false,
  });

  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool filled;
  final bool small;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    final Color fill = selected
        ? t.accent
        : filled
            ? t.pill
            : t.well;
    final Color fg = selected
        ? t.onAccent
        : filled
            ? t.pillText
            : t.text;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          boxShadow: (filled || selected)
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(
                        alpha: t.panel.computeLuminance() > 0.5 ? 0.05 : 0.18),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ]
              : null,
        ),
        child: Material(
          color: fill,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(999),
            side: BorderSide(
              color: selected
                  ? t.accent
                  : (filled ? t.panelBorder : t.panelBorder.withValues(alpha: 0.5)),
              width: 0.5,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: small ? 40 : 44),
              child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: small ? 14 : 20,
                    vertical: small ? 8 : 10,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (icon != null) ...[
                        Icon(icon, size: small ? 14 : 16, color: fg),
                        const SizedBox(width: 8),
                      ],
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Px.body(context, small ? 12 : 14,
                            weight: FontWeight.w600, color: fg),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// ibis-style slider: label on the left, value on the right, then a row of
/// black round minus button, track (blue fill, white knob) and plus button.
class PxSlider extends StatelessWidget {
  const PxSlider({
    super.key,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.label,
    this.format,
    this.step,
    this.checker = false,
    this.buttons = true,
  });

  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;
  final String? label;
  final String Function(double)? format;

  /// Amount the -/+ buttons move the value. Defaults to 1% of the range,
  /// or 1 for integer-like ranges.
  final double? step;

  /// Draws a transparency checkerboard track (opacity sliders).
  final bool checker;

  /// Show the round -/+ buttons.
  final bool buttons;

  double get _step {
    if (step != null) return step!;
    final r = max - min;
    return r >= 20 ? 1 : r / 100;
  }

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    final f = max == min ? 0.0 : ((value - min) / (max - min)).clamp(0.0, 1.0);
    void nudge(double d) => onChanged((value + d).clamp(min, max).toDouble());
    final track = SizedBox(
      height: 36,
      child: LayoutBuilder(
        builder: (context, c) {
          final w = c.maxWidth;
          void set(Offset local) {
            final usable = w - 28;
            if (usable <= 0) return;
            final v = ((local.dx - 14) / usable).clamp(0.0, 1.0);
            onChanged(min + v * (max - min));
          }

          return MouseRegion(
            cursor: SystemMouseCursors.grab,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanDown: (d) => set(d.localPosition),
              onPanUpdate: (d) => set(d.localPosition),
              child: CustomPaint(
                size: Size(w, 36),
                painter: PxTrackPainter(f, t, checker: checker),
              ),
            ),
          );
        },
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (label != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(label!,
                      overflow: TextOverflow.ellipsis,
                      style: Px.body(context, 15, color: t.text)),
                ),
                const SizedBox(width: 8),
                Text(
                  format != null ? format!(value) : value.round().toString(),
                  style: Px.body(context, 14, color: t.text),
                ),
              ],
            ),
          ),
        Row(
          children: [
            if (buttons)
              PxRoundButton(icon: Icons.remove, onTap: () => nudge(-_step)),
            Expanded(child: track),
            if (buttons)
              PxRoundButton(icon: Icons.add, onTap: () => nudge(_step)),
          ],
        ),
      ],
    );
  }
}

/// Solid tonal circle with a contrasting glyph, the ibis -/+ button.
class PxRoundButton extends StatelessWidget {
  const PxRoundButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.size = 30,
    this.tooltip,
  });

  final IconData icon;
  final VoidCallback onTap;
  final double size;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    final hit = size > 44 ? size : 44.0;
    Widget button = MouseRegion(
      cursor: SystemMouseCursors.click,
      child: Semantics(
        button: true,
        label: tooltip,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: hit, minHeight: hit),
              child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: Container(
                  width: size,
                  height: size,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: t.pill,
                    border: Border.all(color: t.panelBorder, width: 0.5),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(
                            alpha: t.panel.computeLuminance() > 0.5 ? 0.05 : 0.18),
                        blurRadius: 3,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  ),
                  child: Icon(icon, size: size * 0.62, color: t.pillText),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (tooltip != null) {
      button = Tooltip(message: tooltip!, child: button);
    }
    return button;
  }
}

class PxTrackPainter extends CustomPainter {
  PxTrackPainter(this.f, this.t, {this.checker = false});
  final double f;
  final PxTokens t;
  final bool checker;

  @override
  void paint(Canvas canvas, Size size) {
    const knobR = 13.0;
    final cy = size.height / 2;
    final x0 = knobR;
    final x1 = size.width - knobR;
    final r = RRect.fromLTRBR(x0, cy - 5, x1, cy + 5, const Radius.circular(5));
    if (checker) {
      canvas.save();
      canvas.clipRRect(r);
      final light = Paint()..color = const Color(0xFFFFFFFF);
      final dark = Paint()..color = const Color(0xFFBDBDBD);
      canvas.drawRect(r.outerRect, light);
      const cell = 5.0;
      for (var x = x0; x < x1; x += cell) {
        for (var y = cy - 5; y < cy + 5; y += cell) {
          final ix = ((x - x0) / cell).round();
          final iy = ((y - cy + 5) / cell).round();
          if ((ix + iy).isOdd) canvas.drawRect(Rect.fromLTWH(x, y, cell, cell), dark);
        }
      }
      canvas.drawRect(
        r.outerRect,
        Paint()
          ..shader = const LinearGradient(
            colors: [Color(0x00000000), Color(0xFF000000)],
          ).createShader(r.outerRect),
      );
      canvas.restore();
    } else {
      canvas.drawRRect(r, Paint()..color = t.muted.withValues(alpha: 0.30));
      final fill = RRect.fromLTRBR(
          x0, cy - 5, x0 + (x1 - x0) * f, cy + 5, const Radius.circular(5));
      canvas.drawRRect(fill, Paint()..color = t.accent);
    }
    final knob = Offset(x0 + (x1 - x0) * f, cy);
    canvas.drawCircle(
        knob.translate(0, 1),
        knobR,
        Paint()
          ..color = const Color(0x55000000)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2));
    canvas.drawCircle(knob, knobR, Paint()..color = t.pillText);
  }

  @override
  bool shouldRepaint(PxTrackPainter old) =>
      old.f != f || old.t != t || old.checker != checker;
}

/// Tonal segmented control: an inset well holds the segments; the selected
/// one lifts to the panel tone. No outline and no divider lines.
class PxSegmented extends StatelessWidget {
  const PxSegmented({
    super.key,
    required this.labels,
    required this.index,
    required this.onChanged,
    this.icons,
    this.expand = false,
  });

  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;
  final List<IconData>? icons;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    Widget seg(int i) {
      final sel = i == index;
      return MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onChanged(i),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: sel ? t.panel : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
                border: sel ? Border.all(color: t.panelBorder, width: 0.5) : null,
                boxShadow: sel
                    ? [
                        BoxShadow(
                          color: Colors.black.withValues(
                              alpha: t.panel.computeLuminance() > 0.5 ? 0.06 : 0.20),
                          blurRadius: 4,
                          offset: const Offset(0, 1),
                        ),
                      ]
                    : null,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icons != null && i < icons!.length) ...[
                    Icon(icons![i], size: 15, color: sel ? t.text : t.muted),
                    const SizedBox(width: 6),
                  ],
                  Flexible(
                    child: Text(
                      labels[i],
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Px.body(context, 14,
                          weight: sel ? FontWeight.w600 : FontWeight.w400,
                          color: sel ? t.text : t.muted),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: t.well,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: t.panelBorder, width: 0.5),
      ),
      child: IntrinsicHeight(
        child: Row(
          mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < labels.length; i++)
              expand ? Expanded(child: seg(i)) : seg(i),
          ],
        ),
      ),
    );
  }
}

/// Solid tonal pill button with contrasting text.
class PxBlackButton extends StatelessWidget {
  const PxBlackButton({super.key, required this.label, required this.onTap});
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(
                alpha: t.panel.computeLuminance() > 0.5 ? 0.05 : 0.18),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Material(
        color: t.pill,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(999),
          side: BorderSide(color: t.panelBorder, width: 0.5),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            child: Center(
              widthFactor: 1,
              child: Text(label,
                  style: Px.body(context, 15,
                      color: onTap == null
                          ? t.pillText.withValues(alpha: 0.5)
                          : t.pillText)),
            ),
          ),
        ),
      ),
    );
  }
}

Future<T?> showPxSheet<T>(BuildContext context, Widget child,
    {double maxWidth = 420}) {
  return showModalBottomSheet<T>(
    context: context,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.4),
    isScrollControlled: true,
    constraints: BoxConstraints(maxWidth: maxWidth),
    builder: (context) => Padding(
      padding: EdgeInsets.only(
        left: 12,
        right: 12,
        bottom: MediaQuery.of(context).viewInsets.bottom + 12,
      ),
      child: GlassPanel(child: child),
    ),
  );
}

Future<T?> showPxDialog<T>(BuildContext context, Widget child,
    {double maxWidth = 460}) {
  return showDialog<T>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.45),
    builder: (context) => Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Material(
            type: MaterialType.transparency,
            child: GlassPanel(child: child),
          ),
        ),
      ),
    ),
  );
}

class PxField extends StatelessWidget {
  const PxField({
    super.key,
    required this.controller,
    this.hint,
    this.keyboardType,
    this.onSubmitted,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final String? hint;
  final TextInputType? keyboardType;
  final ValueChanged<String>? onSubmitted;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    return TextField(
      controller: controller,
      autofocus: autofocus,
      keyboardType: keyboardType,
      onSubmitted: onSubmitted,
      style: Px.body(context, 14),
      cursorColor: t.accent,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: Px.body(context, 14, color: t.muted),
        filled: true,
        fillColor: t.well,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(999),
          borderSide: BorderSide(color: t.panelBorder, width: 0.5),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(999),
          borderSide: BorderSide(color: t.panelBorder, width: 0.5),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(999),
          borderSide: BorderSide(color: t.accent, width: 1.0),
        ),
      ),
    );
  }
}
