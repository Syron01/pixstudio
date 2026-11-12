import 'dart:ui';

import 'package:flutter/material.dart';

import 'theme.dart';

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
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: Px.blur, sigmaY: Px.blur),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: tint ?? t.panel,
            borderRadius: BorderRadius.circular(radius),
            border: border
                ? Border.all(color: t.panelBorder, width: 1)
                : null,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.25),
                blurRadius: 32,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: child,
        ),
      ),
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
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: selected ? t.accent : t.panel,
        border: Border.all(
          color: selected ? Colors.transparent : t.panelBorder,
        ),
        boxShadow: selected
            ? [
                BoxShadow(
                  color: t.glow.withValues(alpha: 0.45),
                  blurRadius: 18,
                ),
              ]
            : null,
      ),
      child: Icon(
        icon,
        size: iconSize,
        color: color ?? (selected ? t.pill : t.text),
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
    return Material(
      color: selected
          ? t.accent
          : filled
              ? t.pill
              : t.panel,
      borderRadius: BorderRadius.circular(999),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: small ? 14 : 20,
            vertical: small ? 8 : 12,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: filled ? null : Border.all(color: t.panelBorder),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon,
                    size: small ? 14 : 16,
                    color: selected ? t.pill : t.pillText),
                const SizedBox(width: 8),
              ],
              Text(
                label,
                style: Px.body(context, small ? 12 : 14,
                    weight: FontWeight.w600,
                    color: selected ? t.pill : t.pillText),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class PxSlider extends StatelessWidget {
  const PxSlider({
    super.key,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.label,
    this.format,
  });

  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;
  final String? label;
  final String Function(double)? format;

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    final f = (value - min) / (max - min);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (label != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(label!,
                    style: Px.body(context, 11, color: t.muted)),
                Text(
                  format != null ? format!(value) : value.round().toString(),
                  style: Px.body(context, 11,
                      weight: FontWeight.w600, color: t.text),
                ),
              ],
            ),
          ),
        SizedBox(
          height: 28,
          child: LayoutBuilder(
            builder: (context, c) {
              final w = c.maxWidth;
              void set(Offset local) {
                final v = (local.dx / w).clamp(0.0, 1.0);
                onChanged(min + v * (max - min));
              }

              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onPanDown: (d) => set(d.localPosition),
                onPanUpdate: (d) => set(d.localPosition),
                child: CustomPaint(
                  size: Size(w, 28),
                  painter: _SliderPainter(f, t),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _SliderPainter extends CustomPainter {
  _SliderPainter(this.f, this.t);
  final double f;
  final PxTokens t;

  @override
  void paint(Canvas canvas, Size size) {
    final cy = size.height / 2;
    final track = Paint()
      ..color = t.panelBorder
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(0, cy), Offset(size.width, cy), track);
    final active = Paint()
      ..color = t.accent
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(0, cy), Offset(size.width * f, cy), active);
    final knob = Offset(size.width * f, cy);
    canvas.drawCircle(
        knob,
        10,
        Paint()
          ..color = t.glow.withValues(alpha: 0.35)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8));
    canvas.drawCircle(knob, 7, Paint()..color = t.text);
    canvas.drawCircle(knob, 7,
        Paint()..color = t.accent..style = PaintingStyle.stroke..strokeWidth = 2);
  }

  @override
  bool shouldRepaint(_SliderPainter old) => old.f != f || old.t != t;
}

class PxSegmented extends StatelessWidget {
  const PxSegmented({
    super.key,
    required this.labels,
    required this.index,
    required this.onChanged,
    this.icons,
  });

  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;
  final List<IconData>? icons;

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: t.panel,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: t.panelBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < labels.length; i++)
            GestureDetector(
              onTap: () => onChanged(i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(
                    horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: i == index ? t.accent : Colors.transparent,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icons != null) ...[
                      Icon(icons![i],
                          size: 14,
                          color: i == index ? t.pill : t.muted),
                      const SizedBox(width: 6),
                    ],
                    Text(
                      labels[i],
                      style: Px.body(context, 12,
                          weight: FontWeight.w600,
                          color: i == index ? t.pill : t.muted),
                    ),
                  ],
                ),
              ),
            ),
        ],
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
        fillColor: t.panel,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(999),
          borderSide: BorderSide(color: t.panelBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(999),
          borderSide: BorderSide(color: t.panelBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(999),
          borderSide: BorderSide(color: t.accent),
        ),
      ),
    );
  }
}