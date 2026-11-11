import 'package:flutter/material.dart';

import '../l10n.dart';
import '../theme.dart';

/// Grid of theme cards. Each card paints its own palette directly, so the
/// swatches show every theme's colors regardless of the currently active one.
class ThemePickerGrid extends StatelessWidget {
  const ThemePickerGrid({
    super.key,
    required this.selectedId,
    required this.onSelected,
  });

  final String selectedId;
  final ValueChanged<String> onSelected;

  static const double _minTileWidth = 132;
  static const double _gap = 10;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final cols = ((c.maxWidth + _gap) / (_minTileWidth + _gap))
            .floor()
            .clamp(2, 5);
        final tileWidth = (c.maxWidth - _gap * (cols - 1)) / cols;
        return Wrap(
          spacing: _gap,
          runSpacing: _gap,
          children: [
            for (final def in PxThemes.all)
              SizedBox(
                width: tileWidth,
                child: _ThemeTile(
                  def: def,
                  selected: def.id == selectedId,
                  onTap: () => onSelected(def.id),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _ThemeTile extends StatelessWidget {
  const _ThemeTile({
    required this.def,
    required this.selected,
    required this.onTap,
  });

  final PxThemeDef def;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    return Semantics(
      button: true,
      selected: selected,
      label: def.name,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 1.45,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  color: selected ? t.accent : t.panelBorder,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: CustomPaint(
                    painter: _SwatchPainter(def),
                    child: selected
                        ? Align(
                            alignment: Alignment.topRight,
                            child: Padding(
                              padding: const EdgeInsets.all(6),
                              child: Icon(
                                Icons.check_circle,
                                size: 16,
                                color: def.accent,
                              ),
                            ),
                          )
                        : null,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              def.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Px.body(
                context,
                12,
                weight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Paints a miniature app: background, a panel, an accent pill and text bars.
class _SwatchPainter extends CustomPainter {
  _SwatchPainter(this.def);

  final PxThemeDef def;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    canvas.drawRect(Offset.zero & size, Paint()..color = def.bg);

    // Glow in the top-right corner, in the accent color.
    canvas.drawCircle(
      Offset(w * 0.95, h * 0.05),
      h * 0.7,
      Paint()
        ..color = def.accent.withValues(alpha: 0.22)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
    );

    // Panel.
    final panel = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.12, h * 0.22, w * 0.76, h * 0.56),
      Radius.circular(h * 0.14),
    );
    canvas.drawRRect(panel, Paint()..color = def.surface);

    // Accent pill.
    final pill = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.22, h * 0.34, w * 0.34, h * 0.14),
      Radius.circular(h * 0.07),
    );
    canvas.drawRRect(pill, Paint()..color = def.accent);

    // Text bars.
    final bar = Paint()..color = def.text;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.22, h * 0.56, w * 0.56, h * 0.07),
        Radius.circular(h * 0.035),
      ),
      bar..color = def.text.withValues(alpha: 0.85),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.22, h * 0.67, w * 0.36, h * 0.06),
        Radius.circular(h * 0.03),
      ),
      bar..color = def.text.withValues(alpha: 0.5),
    );
  }

  @override
  bool shouldRepaint(covariant _SwatchPainter old) => old.def != def;
}

/// Row of accent choices. A null value means "use the theme's accent".
class AccentPicker extends StatelessWidget {
  const AccentPicker({
    super.key,
    required this.value,
    required this.themeAccent,
    required this.onChanged,
  });

  final Color? value;
  final Color themeAccent;
  final ValueChanged<Color?> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _Dot(
          color: themeAccent,
          selected: value == null,
          tooltip: tr(context, 'Theme default'),
          onTap: () => onChanged(null),
          child: Icon(Icons.auto_awesome, size: 14, color: t.pill),
        ),
        for (final c in pxAccentPresets)
          _Dot(
            color: c,
            selected: value != null && value!.toARGB32() == c.toARGB32(),
            onTap: () => onChanged(c),
          ),
      ],
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({
    required this.color,
    required this.selected,
    required this.onTap,
    this.tooltip,
    this.child,
  });

  final Color color;
  final bool selected;
  final VoidCallback onTap;
  final String? tooltip;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    final dot = InkWell(
      onTap: onTap,
      customBorder: const CircleBorder(),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color,
          border: Border.all(
            color: selected ? t.text : t.panelBorder,
            width: selected ? 2.5 : 1,
          ),
        ),
        child: child,
      ),
    );
    return tooltip != null ? Tooltip(message: tooltip!, child: dot) : dot;
  }
}
