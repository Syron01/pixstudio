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
  (ToolType.lassoFill, Icons.gesture, tr(context, 'Lasso fill')),
  (ToolType.lassoEraser, Icons.cleaning_services_outlined,
      tr(context, 'Lasso eraser')),
  (ToolType.liquify, Icons.water_drop_outlined, tr(context, 'Liquify pen')),
];

/// Keyboard shortcut label for each drawing tool, matching EditorScreen bindings.
String? toolShortcut(ToolType tool) => switch (tool) {
  ToolType.brush => 'B',
  ToolType.smudge => 'S',
  ToolType.eraser => 'E',
  ToolType.fill => 'G',
  ToolType.picker => 'I',
  ToolType.select => 'M',
  ToolType.transform => 'Ctrl+T',
  ToolType.move => 'V',
  ToolType.shape => 'R',
  ToolType.text => 'T',
  ToolType.hand => 'H',
  ToolType.lassoFill => 'F',
  ToolType.lassoEraser => null,
  ToolType.liquify => 'L',
};

String _toolTooltip(ToolType tool, String label) {
  final key = toolShortcut(tool);
  return key == null ? label : '$label ($key)';
}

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
    return LayoutBuilder(
      builder: (context, constraints) {
        final screenMax =
            (MediaQuery.sizeOf(context).height - 32).clamp(120.0, double.infinity);
        final maxH =
            constraints.hasBoundedHeight ? constraints.maxHeight : screenMax;
        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxH),
          child: GlassPanel(
            radius: 999,
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 10),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final (tool, icon, label) in toolSpecs(context)) ...[
                    MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GlassCircle(
                        icon: icon,
                        tooltip: _toolTooltip(tool, label),
                        size: size,
                        iconSize: 20,
                        selected: c.tool == tool,
                        onTap: () => c.setTool(tool),
                      ),
                    ),
                    const SizedBox(height: 6),
                  ],
                  Container(width: size * 0.6, height: 1, color: t.panelBorder),
                  const SizedBox(height: 6),
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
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
                  ),
                  const SizedBox(height: 6),
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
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
                  ),
                ],
              ),
            ),
          ),
        );
      },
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
        Row(
          children: [
            Expanded(
              child: Text(tr(context, 'Tools'), style: Px.display(context, 20)),
            ),
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: Tooltip(
                message: tr(context, 'Close'),
                child: Semantics(
                  button: true,
                  label: tr(context, 'Close'),
                  child: Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => Navigator.pop(context),
                      child: SizedBox(
                        width: 44,
                        height: 44,
                        child: Icon(Icons.close_rounded, size: 20, color: t.text),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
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
              Tooltip(
                message: _toolTooltip(tool, label),
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: () {
                      c.setTool(tool);
                      Navigator.pop(context);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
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
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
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
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: onColor,
              child: Tooltip(
                message: tr(context, 'Color'),
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: c.color,
                    border: Border.all(color: t.panelBorder, width: 2),
                  ),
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
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: filled ? t.accent : t.panel,
              border: Border.all(color: filled ? t.accent : t.panelBorder),
            ),
            child: Icon(icon, size: 20, color: filled ? t.pill : t.text),
          ),
        ),
      ),
    );
  }
}
