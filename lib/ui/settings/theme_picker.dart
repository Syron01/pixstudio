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

  static const double _minTileWidth = 100;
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
      label: tr(context, def.name),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            // Selection is a tone step behind the tile, not an outline.
            color: selected ? t.well : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 1.6,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: CustomPaint(
                    painter: _SwatchPainter(def),
                    child: selected
                        ? Align(
                            alignment: Alignment.topRight,
                            child: Padding(
                              padding: const EdgeInsets.all(6),
                              child: Container(
                                width: 20,
                                height: 20,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: def.text,
                                ),
                                child: Icon(Icons.check,
                                    size: 14, color: def.surface),
                              ),
                            ),
                          )
                        : null,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                tr(context, def.name),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Px.body(
                  context,
                  13,
                  weight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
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

    // Panel.
    final panel = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.12, h * 0.22, w * 0.76, h * 0.56),
      Radius.circular(h * 0.14),
    );
    canvas.drawRRect(panel, Paint()..color = def.surface);

    // Ink pill: the tonal "accent" is the text ink, not a hue.
    final pill = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.22, h * 0.34, w * 0.34, h * 0.14),
      Radius.circular(h * 0.07),
    );
    canvas.drawRRect(pill, Paint()..color = def.text);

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
