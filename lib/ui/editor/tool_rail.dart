import 'package:flutter/material.dart';

import '../../state/editor_controller.dart';
import '../glass.dart';
import '../l10n.dart';
import '../theme.dart';

typedef ToolSpec = (ToolType, IconData, String);

/// Every drawing tool with its icon and (localized) label. Tooltips double as
/// the labels the harness finds buttons by, so keep them stable.
List<ToolSpec> toolSpecs(BuildContext context) => [
  (ToolType.brush, Icons.brush_rounded, tr(context, 'Brush')),
  (ToolType.smudge, Icons.pan_tool_alt_rounded, tr(context, 'Smudge')),
  (ToolType.eraser, Icons.auto_fix_normal_rounded, tr(context, 'Eraser')),
  (ToolType.fill, Icons.format_color_fill_rounded, tr(context, 'Fill')),
  (ToolType.picker, Icons.colorize_rounded, tr(context, 'Eyedropper')),
  (ToolType.select, Icons.select_all_rounded, tr(context, 'Selection')),
  (ToolType.transform, Icons.transform_rounded, tr(context, 'Transform')),
  (ToolType.move, Icons.open_with_rounded, tr(context, 'Move')),
  (ToolType.shape, Icons.category_rounded, tr(context, 'Shapes')),
  (ToolType.text, Icons.text_fields_rounded, tr(context, 'Text')),
  (ToolType.hand, Icons.pan_tool_rounded, tr(context, 'Hand')),
];

/// Desktop vertical tool rail on the left edge.
class ToolRail extends StatelessWidget {
  const ToolRail({
    super.key,
    required this.c,
    required this.onColor,
    required this.onBrush,
  });

  final EditorController c;
  final VoidCallback onColor;
  final VoidCallback onBrush;

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    const size = 46.0;
    return GlassPanel(
      radius: 999,
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (tool, icon, label) in toolSpecs(context)) ...[
            GlassCircle(
              icon: icon,
              tooltip: label,
              size: size,
              iconSize: 20,
              selected: c.tool == tool,
              onTap: () => c.setTool(tool),
            ),
            const SizedBox(height: 6),
          ],
          Container(width: size * 0.6, height: 1, color: t.panelBorder),
          const SizedBox(height: 6),
          GestureDetector(
            onTap: onBrush,
            child: Tooltip(
              message: tr(context, 'Brushes'),
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: t.panel,
                  border: Border.all(color: t.panelBorder),
                ),
                child: Icon(Icons.gesture_rounded, size: 20, color: t.text),
              ),
            ),
          ),
          const SizedBox(height: 6),
          GestureDetector(
            onTap: onColor,
            child: Tooltip(
              message: tr(context, 'Color'),
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: c.color,
                  border: Border.all(color: t.panelBorder, width: 2),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Phone tool picker, shown in a bottom sheet from the toolbar's tool button.
class ToolPicker extends StatelessWidget {
  const ToolPicker({super.key, required this.c});

  final EditorController c;

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(tr(context, 'Tools'), style: Px.display(context, 20)),
        const SizedBox(height: 12),
        GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: 4,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 0.95,
          children: [
            for (final (tool, icon, label) in toolSpecs(context))
              GestureDetector(
                onTap: () {
                  c.setTool(tool);
                  Navigator.pop(context);
                },
                child: Container(
                  decoration: BoxDecoration(
                    color: c.tool == tool ? t.accent : t.panel,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: c.tool == tool ? t.accent : t.panelBorder,
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        icon,
                        size: 22,
                        color: c.tool == tool ? t.pill : t.text,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        label,
                        style: Px.body(
                          context,
                          11,
                          color: c.tool == tool ? t.pill : t.text,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// Phone bottom toolbar: current tool (opens the picker), colour swatch,
/// layers and filters.
class PhoneToolbar extends StatelessWidget {
  const PhoneToolbar({
    super.key,
    required this.c,
    required this.onTool,
    required this.onColor,
    required this.onLayers,
    required this.onFilters,
  });

  final EditorController c;
  final VoidCallback onTool;
  final VoidCallback onColor;
  final VoidCallback onLayers;
  final VoidCallback onFilters;

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    final cur = toolSpecs(context).firstWhere((s) => s.$1 == c.tool);
    return GlassPanel(
      radius: 999,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _FlatButton(
            icon: cur.$2,
            tooltip: cur.$3,
            onTap: onTool,
            filled: true,
          ),
          GestureDetector(
            onTap: onColor,
            child: Tooltip(
              message: tr(context, 'Color'),
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: c.color,
                  border: Border.all(color: t.panelBorder, width: 2),
                ),
              ),
            ),
          ),
          _FlatButton(
            icon: Icons.layers_rounded,
            tooltip: tr(context, 'Layers'),
            onTap: onLayers,
          ),
          _FlatButton(
            icon: Icons.auto_awesome_rounded,
            tooltip: tr(context, 'Filters'),
            onTap: onFilters,
          ),
        ],
      ),
    );
  }
}

/// Flat (no glow) round icon button used by the phone toolbar.
class _FlatButton extends StatelessWidget {
  const _FlatButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.filled = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          width: 42,
          height: 42,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: filled ? t.accent : t.panel,
            border: Border.all(color: filled ? t.accent : t.panelBorder),
          ),
          child: Icon(icon, size: 20, color: filled ? t.pill : t.text),
        ),
      ),
    );
  }
}
